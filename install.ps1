<#
.SYNOPSIS
    mpv-pure-anime-bilibili Windows installer with hardware & language auto-detection.
    Windows 硬件与语言自适应一键安装脚本（支持完整版 / 仅本地视频 / 仅 B站套件）。

.PARAMETER Mode
    Full     (default): Local Video Reference Config + On-Demand Danmaku + Bilibili Suite
    Local             : Local Video Reference Config + Shaders + On-Demand Danmaku (no yt-dlp / mpv-handler / registry)
    Bilibili          : Bilibili Suite + On-Demand Danmaku add-on (preserves your existing mpv rendering config)
    Danmaku           : Update uosc_danmaku and add the source picker to the existing uosc controls

.PARAMETER MpvDir
    Path to mpv directory containing mpv.exe. Auto-detected if omitted.

.PARAMETER Tier
    GPU shader tier for Local / Full mode: Auto (default), High, Balanced, Lite.

.PARAMETER Lang
    UI & subtitle language preference: Auto (default, detects Windows system language), zh, en.

.PARAMETER NoDanmaku
    Skip installing uosc & uosc_danmaku (keeps native mpv UI and borders; ideal for minimalist / English-only setups).

.PARAMETER Proxy
    Optional HTTP proxy override for downloads and browser playback. Without it, browser playback follows Windows proxy settings at launch.

.PARAMETER DryRun
    Detect hardware & language and preview planned actions without modifying any files or registry.

.EXAMPLE
    .\install.ps1
    .\install.ps1 -Mode Local
    .\install.ps1 -Mode Local -NoDanmaku
    .\install.ps1 -Mode Bilibili
    .\install.ps1 -Mode Danmaku
    .\install.ps1 -Mode Full -Lang en -Tier High
    .\install.ps1 -DryRun
#>

[CmdletBinding()]
param(
    [ValidateSet("Full", "Local", "Bilibili", "Danmaku")]
    [string]$Mode = "Full",
    [string]$MpvDir = "",
    [ValidateSet("Auto", "High", "Balanced", "Lite")]
    [string]$Tier = "Auto",
    [ValidateSet("Auto", "zh", "en")]
    [string]$Lang = "Auto",
    [switch]$NoDanmaku,
    [string]$Proxy = "",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

function Write-Step($msg) {
    Write-Host "`n==> $msg" -ForegroundColor Cyan
}

function Write-Ok($msg) {
    Write-Host "  [OK] $msg" -ForegroundColor Green
}

function Write-Warn($msg) {
    Write-Host "  [WARN] $msg" -ForegroundColor Yellow
}

function Invoke-Download($Url, $OutFile) {
    $curlArgs = @("-fLsS", "--retry", "3", "-o", $OutFile)
    if ($Proxy -ne "") {
        $curlArgs += @("-x", $Proxy)
    }
    $curlArgs += $Url
    & curl.exe @curlArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed / 下载失败: $Url (exit=$LASTEXITCODE)"
    }
}

function Resolve-Language([string]$ExplicitLang) {
    if ($ExplicitLang -ne "Auto") {
        return $ExplicitLang
    }
    $uiCulture = (Get-UICulture).Name
    $sysCulture = (Get-Culture).Name
    if ($uiCulture -match "^zh" -or $sysCulture -match "^zh") {
        return "zh"
    }
    return "en"
}

function Get-HardwareInfo {
    $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
    $gpuNames = @()
    $displays = @()

    foreach ($g in $gpus) {
        if ($g.Name) { $gpuNames += $g.Name }
        if ($g.CurrentHorizontalResolution -and $g.CurrentVerticalResolution) {
            $hz = if ($g.CurrentRefreshRate) { "$($g.CurrentRefreshRate)Hz" } else { "Unknown Hz" }
            $displays += "$($g.CurrentHorizontalResolution)x$($g.CurrentVerticalResolution) @ $hz ($($g.Name))"
        }
    }

    $detectedTier = "Balanced"
    $realGpus = $gpuNames | Where-Object { $_ -notmatch "Virtual|Parsec|Remote|Basic Display|Mirage|Citrix" }
    $joined = ($realGpus -join " | ")

    if ($joined -match "RTX\s*\d|GTX\s*(10[6-9]0|16\d0)|Tesla|Quadro|NVIDIA\s*A\d|RX\s*[5-9]\d{3}|Radeon\s*VII|Arc\s*[AB]\d{3}") {
        $detectedTier = "High"
    }
    elseif ($joined -match "GTX\s*[7-9]\d0|GTX\s*1050|RX\s*[45]\d0|Radeon\s*(680M|780M|880M|890M)|Iris\s*Xe|Arc\s*Graphics") {
        $detectedTier = "Balanced"
    }
    elseif ($realGpus.Count -gt 0 -and $joined -match "UHD|HD\s*Graphics|Vega|R5\s*2\d0|GT\s*\d{3}") {
        $detectedTier = "Lite"
    }

    return [PSCustomObject]@{
        Gpus     = $gpuNames
        Displays = $displays
        AutoTier = $detectedTier
    }
}

function Find-MpvDirectory([string]$ExplicitDir) {
    if ($ExplicitDir -ne "") {
        if (Test-Path (Join-Path $ExplicitDir "mpv.exe")) {
            return (Resolve-Path $ExplicitDir).Path
        }
        throw "mpv.exe not found in / 指定目录未找到 mpv.exe: $ExplicitDir"
    }

    $cmd = Get-Command mpv.exe -ErrorAction SilentlyContinue
    if ($cmd) {
        return Split-Path -Parent $cmd.Source
    }

    $candidates = @(
        "C:\mpv",
        "$env:USERPROFILE\scoop\apps\mpv\current",
        "$env:LOCALAPPDATA\mpv",
        "C:\Program Files\mpv"
    )
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "mpv.exe")) {
            return (Resolve-Path $c).Path
        }
    }

    return $null
}

function Resolve-MpvConfigDir([string]$ResolvedMpvDir) {
    $portable = Join-Path $ResolvedMpvDir "portable_config"
    if (Test-Path $portable) {
        return $portable
    }
    if (Test-Path (Join-Path $ResolvedMpvDir "mpv.conf")) {
        return $ResolvedMpvDir
    }
    return (Join-Path $env:APPDATA "mpv")
}

function Set-ManagedBlock([string]$FilePath, [string]$StartMarker, [string]$EndMarker, [string]$BlockContent) {
    $existing = if (Test-Path $FilePath) { Get-Content $FilePath -Raw -Encoding UTF8 } else { "" }
    $pattern = "(?s)" + [regex]::Escape($StartMarker) + ".*?" + [regex]::Escape($EndMarker)
    $fullBlock = "$StartMarker`n$BlockContent`n$EndMarker"
    if ($existing -match $pattern) {
        $updated = [regex]::Replace($existing, $pattern, $fullBlock)
    }
    else {
        $updated = ($existing.TrimEnd() + "`n`n" + $fullBlock + "`n").TrimStart("`r", "`n")
    }
    Set-Content -Path $FilePath -Value $updated -Encoding UTF8
}

function Add-DanmakuSourceButton([string]$Text) {
    # Keep custom controls (including commas in <video,audio>) and their order intact.
    $lines = [regex]::Matches($Text, '(?m)^\uFEFF?controls=([^\r\n]*)')
    if (!$lines.Count) {
        $uosc = Get-Content -LiteralPath (Join-Path $configDir 'scripts\uosc\main.lua') -Raw -Encoding UTF8
        if ($uosc -notmatch '(?m)^\s*controls\s*=\s*[''"]([^''"]+)[''"]') {
            Write-Warn 'Add button:danmaku_sources to controls in uosc.conf. / 请在 uosc.conf 的 controls 中加入 button:danmaku_sources。'
            return $Text
        }
        $eol = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
        $Text += $eol + 'controls=' + $Matches[1] + $eol
        $lines = [regex]::Matches($Text, '(?m)^controls=([^\r\n]*)')
    }
    $controls = $lines[$lines.Count - 1].Groups[1]
    $value = $controls.Value
    if ($value -in @('', 'never') -or $value -match '(^|,|>)button:danmaku_sources(,|$)') { return $Text }
    $anchor = [regex]::Match($value, '(^|,)button:danmaku_menu(,|$)')
    if ($anchor.Success) {
        return $Text.Insert($controls.Index + $anchor.Index + $anchor.Groups[1].Length, 'button:danmaku_sources,')
    }
    $anchor = [regex]::Match($value, '(^|,)cycle:[^,]*show_danmaku@uosc_danmaku[^,]*')
    if (!$anchor.Success) { $anchor = [regex]::Match($value, '(^|,)(button:danmaku|<stream>stream-quality)(?=,|$)') }
    if ($anchor.Success) {
        return $Text.Insert($controls.Index + $anchor.Index + $anchor.Length, ',button:danmaku_sources')
    }
    return $Text.Insert($controls.Index, 'button:danmaku_sources,')
}

function Update-DanmakuControls([string]$Stage) {
    $path = Join-Path $configDir 'script-opts\uosc.conf'
    $utf8 = New-Object System.Text.UTF8Encoding($false, $true)
    $exists = Test-Path -LiteralPath $path
    $original = if ($exists) { $utf8.GetString([IO.File]::ReadAllBytes($path)) } else { '' }
    $updated = Add-DanmakuSourceButton $original
    if ($updated -ceq $original) { return }
    $newFile = Join-Path $Stage 'uosc.conf'
    [IO.File]::WriteAllText($newFile, $updated, $utf8)
    if ($exists) {
        $previous = $path + '.bak.' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
        [IO.File]::Replace($newFile, $path, $previous)
        Write-Ok "Previous controls / 旧控制栏配置备份: $previous"
    }
    else {
        [IO.Directory]::CreateDirectory((Split-Path -Parent $path)) | Out-Null
        [IO.File]::Move($newFile, $path)
    }
}

function Install-DanmakuPlugin {
    # Keep the plugin and its patch in sync. Stage everything outside mpv's script discovery path.
    $revision = 'b1d98d3de600c9e1ecbad5c50d9b4aaa82afa203'
    $archive = Join-Path $tmpDir 'uosc_danmaku.zip'
    $scriptsDir = Join-Path $configDir 'scripts'
    $target = Join-Path $scriptsDir 'uosc_danmaku'
    $stage = Join-Path $configDir ('.danmaku-' + [Guid]::NewGuid().ToString('N'))
    $backup = $null
    Write-Step "[Danmaku] Installing uosc_danmaku with source and quota fixes / 安装弹幕插件及修复补丁"
    Invoke-Download "https://github.com/Tony15246/uosc_danmaku/archive/$revision.zip" $archive
    try {
        Expand-Archive -LiteralPath $archive -DestinationPath $stage
        $plugin = Join-Path $stage "uosc_danmaku-$revision"
        & (Join-Path $RepoRoot 'bilibili\apply-danmaku-patch.ps1') -PluginDir $plugin
        New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null
        if (Test-Path -LiteralPath $target) {
            $backup = Join-Path $configDir ('uosc_danmaku.bak.' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
            [IO.Directory]::Move($target, $backup)
        }
        try {
            [IO.Directory]::Move($plugin, $target)
            if ($Mode -eq 'Danmaku') { Update-DanmakuControls $stage }
        }
        catch {
            if (!(Test-Path -LiteralPath $plugin) -and (Test-Path -LiteralPath $target)) {
                [IO.Directory]::Move($target, $plugin)
            }
            if ($backup) { [IO.Directory]::Move($backup, $target) }
            throw
        }
        if ($backup) { Write-Ok "Previous plugin / 旧插件备份: $backup" }
        Write-Ok "Patched plugin / 弹幕插件: $target"
    }
    finally {
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }
}

if ($Mode -eq 'Danmaku' -and $NoDanmaku) {
    throw 'Choose either -Mode Danmaku or -NoDanmaku. / 仅更新弹幕时请去掉 -NoDanmaku。'
}

$InstallLocal = ($Mode -eq "Full" -or $Mode -eq "Local")
$InstallBilibili = ($Mode -eq "Full" -or $Mode -eq "Bilibili")
$InstallDanmaku = (-not $NoDanmaku)
$finalLang = Resolve-Language $Lang

# ==============================================================================
# 1. Hardware & language detection / 硬件与语言检测
# ==============================================================================
Write-Step "Hardware, Language & Mode Detection / 硬件、语言与安装模式检测"
$hw = Get-HardwareInfo
Write-Host "  Mode     / 模式 : $Mode (Local=$InstallLocal, Danmaku=$InstallDanmaku, Bilibili=$InstallBilibili)"
Write-Host "  Language / 语言 : $finalLang (Auto-detected UI: $((Get-UICulture).Name))"
Write-Host "  GPU      / 显卡 : $($hw.Gpus -join ', ')"
if ($hw.Displays.Count -gt 0) {
    foreach ($d in $hw.Displays) {
        Write-Host "  Display         : $d"
    }
}

$finalTier = if ($Tier -eq "Auto") { $hw.AutoTier } else { $Tier }
if ($InstallLocal) {
    Write-Ok "Shader Tier / 渲染档位: $finalTier (Auto: $($hw.AutoTier))"
    Write-Host "  * Resolution auto-scaling : autofit=65%x65% + FSRCNNX(>1.3x) + dscale=mitchell" -ForegroundColor DarkGray
    Write-Host "  * Refresh rate sync       : display-resample + max-video-change=1 (60-240Hz pitch-safe)" -ForegroundColor DarkGray
}

# ==============================================================================
# 2. Locate mpv / 定位 mpv 目录
# ==============================================================================
Write-Step "Locating mpv / 定位 mpv 安装目录"
$resolvedMpvDir = Find-MpvDirectory $MpvDir
if (-not $resolvedMpvDir) {
    Write-Warn "mpv.exe not found! / 未自动检测到 mpv.exe！"
    Write-Host "  Please install mpv for Windows (recommended: shinchiro 64-bit build):"
    Write-Host "  https://sourceforge.net/projects/mpv-player-windows/files/64bit/"
    Write-Host "  Then re-run: .\install.ps1 -Mode $Mode -MpvDir `"C:\mpv`""
    exit 1
}

$configDir = Resolve-MpvConfigDir $resolvedMpvDir
$mpvExe = Join-Path $resolvedMpvDir "mpv.exe"
$launcher = Join-Path $resolvedMpvDir "mpv-proxy-launcher.exe"
$ytdlpExe = Join-Path $resolvedMpvDir "yt-dlp.exe"
$mhDir = Join-Path $resolvedMpvDir "mpv-handler"

Write-Ok "mpv Dir    : $resolvedMpvDir"
Write-Ok "Config Dir : $configDir"
if ($Mode -eq 'Danmaku') {
    foreach ($script in 'uosc', 'uosc_danmaku') {
        if (!(Test-Path -LiteralPath (Join-Path $configDir "scripts\$script\main.lua") -PathType Leaf)) {
            throw "Missing $script. Use Local, Bilibili or Full for a first install. / 首次安装请选择 Local、Bilibili 或 Full。"
        }
    }
    Write-Ok 'Update uosc_danmaku and add the source picker / 更新弹幕插件并添加弹幕源选择按钮'
}
if ($InstallBilibili) {
    Write-Ok "Handler Dir: $mhDir"
}

if ($DryRun) {
    Write-Step "[DryRun] Preview complete. No files or registry keys were modified."
    exit 0
}

# ==============================================================================
# 3. Execute selected module(s) / 按所选模块执行安装
# ==============================================================================
$tmpDir = Join-Path $env:TEMP ("mpv_pure_anime_bili_" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
New-Item -ItemType Directory -Force -Path $configDir | Out-Null

try {
    if ($Mode -eq 'Danmaku') {
        Install-DanmakuPlugin
        Write-Ok 'Restart mpv to use the update. / 重新打开 mpv 即可使用。'
        return
    }
    if ($InstallBilibili) {
        $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe'
        if (!(Test-Path -LiteralPath $csc -PathType Leaf)) { throw 'The Windows .NET Framework C# compiler is required for the Bilibili launcher.' }
        if ($Proxy) {
            $proxyUri = $null
            if (![Uri]::TryCreate($Proxy, [UriKind]::Absolute, [ref]$proxyUri) -or $proxyUri.Scheme -notin @('http','https') -or !$proxyUri.Host) {
                throw '-Proxy requires an HTTP or HTTPS proxy URL.'
            }
        }
        $launcherBuild = Join-Path $tmpDir 'mpv-proxy-launcher.exe'
        $launcherSource = Join-Path $RepoRoot 'bilibili\mpv-handler\mpv-proxy-launcher.cs'
        & $csc /nologo /target:exe "/out:$launcherBuild" $launcherSource
        if ($LASTEXITCODE -ne 0) { throw 'Failed to build the mpv proxy launcher.' }
    }
    $mpvConfDst = Join-Path $configDir "mpv.conf"
    if (Test-Path $mpvConfDst) {
        $bak = "$mpvConfDst.bak." + (Get-Date -Format "yyyyMMdd-HHmmss")
        Copy-Item $mpvConfDst $bak -Force
        Write-Ok "Backed up existing mpv.conf -> $bak"
    }

    # --- Module 1: Local Video Reference Quality (local/) ---
    if ($InstallLocal) {
        if ($finalTier -ne "Lite") {
            Write-Step "[Local] Downloading source-faithful GLSL shaders (Tier: $finalTier)"
            $shadersDir = Join-Path $configDir "shaders"
            New-Item -ItemType Directory -Force -Path $shadersDir | Out-Null

            Write-Host "  -> KrigBilateral.glsl (faithful 4:2:0 chroma reconstruction) ..."
            Invoke-Download "https://gist.githubusercontent.com/igv/a015fc885d5c22e6891820ad89555637/raw/KrigBilateral.glsl" (Join-Path $shadersDir "KrigBilateral.glsl")

            $fsrcnnFile = if ($finalTier -eq "High") { "FSRCNNX_x2_16-0-4-1.glsl" } else { "FSRCNNX_x2_8-0-4-1.glsl" }
            Write-Host "  -> $fsrcnnFile (upscaling > 1.3x only) ..."
            Invoke-Download "https://github.com/igv/FSRCNN-TensorFlow/releases/download/1.1/$fsrcnnFile" (Join-Path $shadersDir $fsrcnnFile)
            Write-Ok "Shaders installed to: $shadersDir"
        }

        Write-Step "[Local] Writing hardware- & language-adaptive local/mpv.conf"
        $mpvConfText = Get-Content (Join-Path $RepoRoot "local\mpv.conf") -Raw -Encoding UTF8
        if ($finalTier -eq "High") {
            $tierBlock = @"
# [TIER_SHADERS_START] (High tier: mid/high-end discrete GPU)
glsl-shaders-append="~~/shaders/KrigBilateral.glsl"
glsl-shaders-append="~~/shaders/FSRCNNX_x2_16-0-4-1.glsl"
# [TIER_SHADERS_END]
"@
        }
        elseif ($finalTier -eq "Balanced") {
            $tierBlock = @"
# [TIER_SHADERS_START] (Balanced tier: mainstream dGPU / strong iGPU)
glsl-shaders-append="~~/shaders/KrigBilateral.glsl"
glsl-shaders-append="~~/shaders/FSRCNNX_x2_8-0-4-1.glsl"
# [TIER_SHADERS_END]
"@
        }
        else {
            $tierBlock = @"
# [TIER_SHADERS_START] (Lite tier: ultrabook / low-power iGPU)
scale=spline36
cscale=spline36
deband-iterations=1
# [TIER_SHADERS_END]
"@
        }
        $mpvConfText = [regex]::Replace($mpvConfText, '(?s)# \[TIER_SHADERS_START\].*?# \[TIER_SHADERS_END\]', $tierBlock)

        # Auto-adapt subtitle priority based on detected/selected language
        if ($finalLang -eq "en") {
            $mpvConfText = $mpvConfText -replace '(?m)^slang=.*$', 'slang=eng,en,chs,sc,zh-Hans,zh-CN,zh'
        }
        Set-Content -Path $mpvConfDst -Value $mpvConfText -Encoding UTF8
        Write-Ok "Local video mpv.conf written (slang adapted for: $finalLang)"
    }

    # --- Shared On-Demand Danmaku UI (uosc + uosc_danmaku, OFF by default) ---
    if ($InstallDanmaku) {
        Write-Step "[Danmaku] Installing uosc + uosc_danmaku (default OFF, toggle on demand)"

        Write-Host "  -> uosc UI framework ..."
        $uoscZip = Join-Path $tmpDir "uosc.zip"
        $uoscConfTmp = Join-Path $tmpDir "uosc.conf"
        Invoke-Download "https://github.com/tomasklaen/uosc/releases/latest/download/uosc.zip" $uoscZip
        Invoke-Download "https://github.com/tomasklaen/uosc/releases/latest/download/uosc.conf" $uoscConfTmp
        Expand-Archive -Path $uoscZip -DestinationPath $configDir -Force

        $roamingFonts = Join-Path $env:APPDATA "mpv\fonts"
        New-Item -ItemType Directory -Force -Path $roamingFonts | Out-Null
        $configFonts = Join-Path $configDir 'fonts'
        if ($configFonts -ne $roamingFonts -and (Test-Path -LiteralPath $configFonts)) {
            Copy-Item -Path (Join-Path $configDir "fonts\*") -Destination $roamingFonts -Force
        }

        Install-DanmakuPlugin

        $scriptOptsDir = Join-Path $configDir "script-opts"
        New-Item -ItemType Directory -Force -Path $scriptOptsDir | Out-Null

        $danmakuTooltip = if ($finalLang -eq "zh") { "弹幕开关" } else { "Toggle Danmaku" }
        $ontopTooltip = if ($finalLang -eq "zh") { "窗口置顶" } else { "Always on top" }
        $uoscLangLine = if ($finalLang -eq "zh") { "languages=zh-hans,slang,en" } else { "languages=en,slang" }
        $danmakuFont = if ($finalLang -eq "zh") { "Microsoft YaHei" } else { "sans-serif" }

        $uoscConfText = Get-Content $uoscConfTmp -Raw -Encoding UTF8
        $uoscConfText = $uoscConfText -replace '(<stream>stream-quality),', "`$1,button:danmaku,cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?$danmakuTooltip,button:danmaku_menu,"
        $uoscConfText = $uoscConfText -replace ',fullscreen(\r?\n)', ",toggle:push_pin:ontop?$ontopTooltip,fullscreen`$1"
        $uoscConfText = $uoscConfText -replace '(?m)^languages=.*$', $uoscLangLine
        $uoscConfText = Add-DanmakuSourceButton $uoscConfText
        Set-Content -Path (Join-Path $scriptOptsDir "uosc.conf") -Value $uoscConfText -Encoding UTF8

        $danmakuConfText = Get-Content (Join-Path $RepoRoot "bilibili\script-opts\uosc_danmaku.conf") -Raw -Encoding UTF8
        $cookieForward = (Join-Path $mhDir "cookies\www.bilibili.com.txt") -replace '\\', '/'
        $danmakuConfText = $danmakuConfText -replace '(?m)^cookie_file=.*$', "cookie_file=$cookieForward"
        $danmakuConfText = $danmakuConfText -replace '(?m)^fontname=.*$', "fontname=$danmakuFont"
        Set-Content -Path (Join-Path $scriptOptsDir "uosc_danmaku.conf") -Value $danmakuConfText -Encoding UTF8

        $uoscBlock = @"
# uosc modern UI (required for on-demand danmaku toggle & playlist menu)
osc=no
osd-bar=no
border=no
"@
        Set-ManagedBlock -FilePath $mpvConfDst -StartMarker "# [MPV_UOSC_START]" -EndMarker "# [MPV_UOSC_END]" -BlockContent $uoscBlock
        Write-Ok "Installed uosc + uosc_danmaku (UI=$finalLang, font=$danmakuFont, default OFF)"
    }

    # --- Module 2: Bilibili Suite (bilibili/) ---
    if ($InstallBilibili) {
        Write-Step "[Bilibili] Downloading yt-dlp & mpv-handler"

        Write-Host "  -> yt-dlp.exe ..."
        Invoke-Download "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" $ytdlpExe
        Write-Ok "yt-dlp installed: $ytdlpExe"

        Write-Host "  -> mpv-handler ..."
        $mhZip = Join-Path $tmpDir "mpv-handler.zip"
        Invoke-Download "https://github.com/akiirui/mpv-handler/releases/latest/download/mpv-handler-windows-amd64.zip" $mhZip
        New-Item -ItemType Directory -Force -Path $mhDir | Out-Null
        Expand-Archive -Path $mhZip -DestinationPath $mhDir -Force
        New-Item -ItemType Directory -Force -Path (Join-Path $mhDir "cookies") | Out-Null
        Write-Ok "mpv-handler installed: $mhDir"

        Write-Step "[Bilibili] Installing playlist script & configuring mpv-handler"
        New-Item -ItemType Directory -Force -Path (Join-Path $configDir "scripts") | Out-Null
        Copy-Item -Path (Join-Path $RepoRoot "bilibili\scripts\bilibili_playlist.lua") -Destination (Join-Path $configDir "scripts\bilibili_playlist.lua") -Force
        Write-Ok "Installed bilibili_playlist.lua"

        $ytdlpForward = $ytdlpExe -replace '\\', '/'
        $biliSnippet = (Get-Content (Join-Path $RepoRoot "bilibili\bilibili.conf") -Raw -Encoding UTF8).TrimEnd()
        $biliBlock = "$biliSnippet`nscript-opts-append=ytdl_hook-ytdl_path=$ytdlpForward"
        Set-ManagedBlock -FilePath $mpvConfDst -StartMarker "# [MPV_PURE_ANIME_BILI_START]" -EndMarker "# [MPV_PURE_ANIME_BILI_END]" -BlockContent $biliBlock
        Write-Ok "Merged Bilibili add-on block into mpv.conf"

        Copy-Item -LiteralPath $launcherBuild -Destination $launcher -Force
        $launcherForward = $launcher -replace '\\', '/'
        $tomlLines = @(
            "mpv = `"$launcherForward`"",
            "ytdl = `"$ytdlpForward`""
        )
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [IO.File]::WriteAllText((Join-Path $mhDir 'config.toml'), ($tomlLines -join "`n"), $utf8NoBom)
        [IO.File]::WriteAllText((Join-Path $mhDir 'playback-proxy.conf'), $Proxy, $utf8NoBom)

        Write-Step "[Bilibili] Registering mpv-handler:// URL protocol (HKCU, no Admin needed)"
        $mhExe = Join-Path $mhDir "mpv-handler.exe"
        $mhDbg = Join-Path $mhDir "mpv-handler-debug.exe"
        $protocols = @(
            @{ Key = "mpv-handler"; Name = "URL:MPV Handler"; Type = "application/x-mpv-handler"; Exe = $mhExe },
            @{ Key = "mpv-handler-debug"; Name = "URL:MPV Handler Debug"; Type = "application/x-mpv-handler-debug"; Exe = $mhDbg }
        )
        foreach ($proto in $protocols) {
            $base = "HKCU:\Software\Classes\$($proto.Key)"
            New-Item -Path "$base\DefaultIcon" -Force | Out-Null
            New-Item -Path "$base\shell\open\command" -Force | Out-Null
            Set-ItemProperty -Path $base -Name "(Default)" -Value $proto.Name
            Set-ItemProperty -Path $base -Name "Content Type" -Value $proto.Type
            Set-ItemProperty -Path $base -Name "URL Protocol" -Value ""
            Set-ItemProperty -Path "$base\DefaultIcon" -Name "(Default)" -Value "`"$mpvExe`",0"
            Set-ItemProperty -Path "$base\shell\open\command" -Name "(Default)" -Value "`"$($proto.Exe)`" `"%1`""
        }
        Write-Ok "Registered mpv-handler:// & mpv-handler-debug://"
    }

    Write-Host "`n============================================================" -ForegroundColor Green
    Write-Host " Installation complete (Mode: $Mode | Lang: $finalLang) / 安装完成！" -ForegroundColor Green
    if ($InstallBilibili) {
        Write-Host " Next step (Chrome): see docs\chrome-setup.md or docs\chrome-setup.zh-CN.md"
        Write-Host " Cookie path: $(Join-Path $mhDir 'cookies\www.bilibili.com.txt')"
    }
    Write-Host "============================================================`n" -ForegroundColor Green
}
finally {
    if (Test-Path $tmpDir) {
        Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
    }
}

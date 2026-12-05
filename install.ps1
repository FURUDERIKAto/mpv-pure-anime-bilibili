<#
.SYNOPSIS
    mpv-bilibili-kit Windows 一键安装与硬件自适应配置脚本

.DESCRIPTION
    自动检测本机显卡、显示器分辨率与刷新率，下载最新上游组件（yt-dlp、mpv-handler、uosc、
    uosc_danmaku、保真 GLSL 着色器），部署保真画质配置与 B站选集脚本，并免管理员权限注册
    mpv-handler:// 协议。

.PARAMETER MpvDir
    mpv 所在目录（含 mpv.exe）。不传时自动检测 C:\mpv、PATH、Scoop 等常见位置。

.PARAMETER Tier
    画质性能档位：Auto（默认，按显卡自动选择）、High（中高端独显）、Balanced（主流独显/强核显）、Lite（轻薄本/低功耗核显）。

.PARAMETER Proxy
    可选 HTTP 代理地址，例如 http://127.0.0.1:7890（将同步用于下载及写入 mpv-handler/config.toml）。

.PARAMETER DryRun
    仅检测硬件并预览将执行的路径与配置方案，不实际下载或修改任何文件/注册表。

.EXAMPLE
    .\install.ps1
    .\install.ps1 -MpvDir "D:\Tools\mpv" -Tier High
    .\install.ps1 -Proxy "http://127.0.0.1:7890"
    .\install.ps1 -DryRun
#>

[CmdletBinding()]
param(
    [string]$MpvDir = "",
    [ValidateSet("Auto", "High", "Balanced", "Lite")]
    [string]$Tier = "Auto",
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
        throw "下载失败: $Url (exit=$LASTEXITCODE)"
    }
}

function Get-HardwareInfo {
    $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
    $gpuNames = @()
    $displays = @()

    foreach ($g in $gpus) {
        if ($g.Name) { $gpuNames += $g.Name }
        if ($g.CurrentHorizontalResolution -and $g.CurrentVerticalResolution) {
            $hz = if ($g.CurrentRefreshRate) { "$($g.CurrentRefreshRate)Hz" } else { "未知刷新率" }
            $displays += "$($g.CurrentHorizontalResolution)x$($g.CurrentVerticalResolution) @ $hz ($($g.Name))"
        }
    }

    # 按显卡能力自动推荐档位（忽略虚拟显示器驱动）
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
        Gpus        = $gpuNames
        Displays    = $displays
        AutoTier    = $detectedTier
    }
}

function Find-MpvDirectory([string]$ExplicitDir) {
    if ($ExplicitDir -ne "") {
        if (Test-Path (Join-Path $ExplicitDir "mpv.exe")) {
            return (Resolve-Path $ExplicitDir).Path
        }
        throw "指定目录中未找到 mpv.exe: $ExplicitDir"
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
    # 遵循 Windows 版 mpv 配置优先级：portable_config > exe同目录已有mpv.conf > %APPDATA%\mpv
    $portable = Join-Path $ResolvedMpvDir "portable_config"
    if (Test-Path $portable) {
        return $portable
    }
    if (Test-Path (Join-Path $ResolvedMpvDir "mpv.conf")) {
        return $ResolvedMpvDir
    }
    return (Join-Path $env:APPDATA "mpv")
}

# ==============================================================================
# 1. 硬件检测
# ==============================================================================
Write-Step "检测本机显卡与显示器信息"
$hw = Get-HardwareInfo
Write-Host "  显卡: $($hw.Gpus -join ', ')"
if ($hw.Displays.Count -gt 0) {
    foreach ($d in $hw.Displays) {
        Write-Host "  显示: $d"
    }
}

$finalTier = if ($Tier -eq "Auto") { $hw.AutoTier } else { $Tier }
Write-Ok "渲染档位: $finalTier (自动推荐: $($hw.AutoTier))"
Write-Host "  * 分辨率自适应: autofit=65%x65% + FSRCNNX(>1.3倍放大触发) + dscale=mitchell" -ForegroundColor DarkGray
Write-Host "  * 刷新率自适应: video-sync=display-resample + max-video-change=1 (60~240Hz 零降调)" -ForegroundColor DarkGray

# ==============================================================================
# 2. 定位 mpv 与配置目录
# ==============================================================================
Write-Step "定位 mpv 安装目录"
$resolvedMpvDir = Find-MpvDirectory $MpvDir
if (-not $resolvedMpvDir) {
    Write-Warn "未自动检测到 mpv.exe！"
    Write-Host "  请先安装 mpv Windows 版（推荐 shinchiro 构建: https://sourceforge.net/projects/mpv-player-windows/files/64bit/ ），"
    Write-Host "  解压到如 C:\mpv 后重新运行: .\install.ps1 -MpvDir `"C:\mpv`""
    exit 1
}

$configDir = Resolve-MpvConfigDir $resolvedMpvDir
$mpvExe = Join-Path $resolvedMpvDir "mpv.exe"
$mpvCom = if (Test-Path (Join-Path $resolvedMpvDir "mpv.com")) { Join-Path $resolvedMpvDir "mpv.com" } else { $mpvExe }
$ytdlpExe = Join-Path $resolvedMpvDir "yt-dlp.exe"
$mhDir = Join-Path $resolvedMpvDir "mpv-handler"

Write-Ok "mpv 目录 : $resolvedMpvDir"
Write-Ok "配置目录 : $configDir"
Write-Ok "协议目录 : $mhDir"

if ($DryRun) {
    Write-Step "[DryRun] 预览完成，未对系统做任何修改。"
    exit 0
}

# ==============================================================================
# 3. 下载最新上游组件
# ==============================================================================
$tmpDir = Join-Path $env:TEMP ("mpv_bilibili_kit_" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

try {
    Write-Step "下载最新上游组件 (yt-dlp / mpv-handler / uosc / uosc_danmaku)"

    Write-Host "  -> yt-dlp.exe ..."
    Invoke-Download "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" $ytdlpExe
    Write-Ok "yt-dlp 已安装: $ytdlpExe"

    Write-Host "  -> mpv-handler ..."
    $mhZip = Join-Path $tmpDir "mpv-handler.zip"
    Invoke-Download "https://github.com/akiirui/mpv-handler/releases/latest/download/mpv-handler-windows-amd64.zip" $mhZip
    New-Item -ItemType Directory -Force -Path $mhDir | Out-Null
    Expand-Archive -Path $mhZip -DestinationPath $mhDir -Force
    New-Item -ItemType Directory -Force -Path (Join-Path $mhDir "cookies") | Out-Null
    Write-Ok "mpv-handler 已安装: $mhDir"

    Write-Host "  -> uosc 界面框架 ..."
    $uoscZip = Join-Path $tmpDir "uosc.zip"
    $uoscConfTmp = Join-Path $tmpDir "uosc.conf"
    Invoke-Download "https://github.com/tomasklaen/uosc/releases/latest/download/uosc.zip" $uoscZip
    Invoke-Download "https://github.com/tomasklaen/uosc/releases/latest/download/uosc.conf" $uoscConfTmp
    New-Item -ItemType Directory -Force -Path $configDir | Out-Null
    Expand-Archive -Path $uoscZip -DestinationPath $configDir -Force
    Write-Ok "uosc 已安装"

    # 确保 libass 在任何配置路径下都能找到 uosc 图标字体
    $roamingFonts = Join-Path $env:APPDATA "mpv\fonts"
    New-Item -ItemType Directory -Force -Path $roamingFonts | Out-Null
    if (Test-Path (Join-Path $configDir "fonts")) {
        Copy-Item -Path (Join-Path $configDir "fonts\*") -Destination $roamingFonts -Force
    }

    Write-Host "  -> uosc_danmaku (主分支，含原生 B站弹幕解析) ..."
    $udZip = Join-Path $tmpDir "uosc_danmaku.zip"
    $udExtract = Join-Path $tmpDir "ud_extract"
    Invoke-Download "https://github.com/Tony15246/uosc_danmaku/archive/refs/heads/main.zip" $udZip
    Expand-Archive -Path $udZip -DestinationPath $udExtract -Force
    $udTarget = Join-Path $configDir "scripts\uosc_danmaku"
    if (Test-Path $udTarget) { Remove-Item -Recurse -Force $udTarget }
    New-Item -ItemType Directory -Force -Path (Join-Path $configDir "scripts") | Out-Null
    Move-Item -Path (Join-Path $udExtract "uosc_danmaku-main") -Destination $udTarget
    Write-Ok "uosc_danmaku 已安装"

    # 按显卡档位下载保真着色器
    if ($finalTier -ne "Lite") {
        Write-Step "下载保真 GLSL 着色器 (档位: $finalTier)"
        $shadersDir = Join-Path $configDir "shaders"
        New-Item -ItemType Directory -Force -Path $shadersDir | Out-Null

        Write-Host "  -> KrigBilateral.glsl (4:2:0 色度保真还原) ..."
        Invoke-Download "https://gist.githubusercontent.com/igv/a015fc885d5c22e6891820ad89555637/raw/KrigBilateral.glsl" (Join-Path $shadersDir "KrigBilateral.glsl")

        $fsrcnnFile = if ($finalTier -eq "High") { "FSRCNNX_x2_16-0-4-1.glsl" } else { "FSRCNNX_x2_8-0-4-1.glsl" }
        Write-Host "  -> $fsrcnnFile (低分辨率保真超分) ..."
        Invoke-Download "https://github.com/igv/FSRCNN-TensorFlow/releases/download/1.1/$fsrcnnFile" (Join-Path $shadersDir $fsrcnnFile)
        Write-Ok "着色器已安装至: $shadersDir"
    }

    # ==========================================================================
    # 4. 写入自适应配置文件与脚本
    # ==========================================================================
    Write-Step "部署配置文件与 B站选集脚本"

    # 4.1 备份并写入 mpv.conf
    $mpvConfDst = Join-Path $configDir "mpv.conf"
    if (Test-Path $mpvConfDst) {
        $bak = "$mpvConfDst.bak." + (Get-Date -Format "yyyyMMdd-HHmmss")
        Copy-Item $mpvConfDst $bak -Force
        Write-Ok "已备份原有 mpv.conf -> $bak"
    }

    $mpvConfText = Get-Content (Join-Path $RepoRoot "config\mpv.conf") -Raw -Encoding UTF8
    if ($finalTier -eq "High") {
        $tierBlock = @"
# [TIER_SHADERS_START] (High 档位: 中高端独显)
glsl-shaders-append="~~/shaders/KrigBilateral.glsl"
glsl-shaders-append="~~/shaders/FSRCNNX_x2_16-0-4-1.glsl"
# [TIER_SHADERS_END]
"@
    }
    elseif ($finalTier -eq "Balanced") {
        $tierBlock = @"
# [TIER_SHADERS_START] (Balanced 档位: 主流独显 / 强核显)
glsl-shaders-append="~~/shaders/KrigBilateral.glsl"
glsl-shaders-append="~~/shaders/FSRCNNX_x2_8-0-4-1.glsl"
# [TIER_SHADERS_END]
"@
    }
    else {
        $tierBlock = @"
# [TIER_SHADERS_START] (Lite 档位: 轻薄本 / 低功耗核显)
scale=spline36
cscale=spline36
deband-iterations=1
# [TIER_SHADERS_END]
"@
    }
    $mpvConfText = [regex]::Replace($mpvConfText, '(?s)# \[TIER_SHADERS_START\].*?# \[TIER_SHADERS_END\]', $tierBlock)

    $ytdlpForward = $ytdlpExe -replace '\\', '/'
    $mpvConfText = $mpvConfText.TrimEnd() + "`n`n# 由 install.ps1 自动写入的本机 yt-dlp 路径`nscript-opts-append=ytdl_hook-ytdl_path=$ytdlpForward`n"
    Set-Content -Path $mpvConfDst -Value $mpvConfText -Encoding UTF8
    Write-Ok "已生成自适应 mpv.conf"

    # 4.2 配置 script-opts/uosc.conf 与 uosc_danmaku.conf
    $scriptOptsDir = Join-Path $configDir "script-opts"
    New-Item -ItemType Directory -Force -Path $scriptOptsDir | Out-Null

    $uoscConfText = Get-Content $uoscConfTmp -Raw -Encoding UTF8
    $uoscConfText = $uoscConfText -replace '(<stream>stream-quality),', '$1,button:danmaku,cycle:toggle_on:show_danmaku@uosc_danmaku:on=toggle_on/off=toggle_off?弹幕开关,button:danmaku_menu,'
    $uoscConfText = $uoscConfText -replace '(?m)^languages=.*$', 'languages=zh-hans,slang,en'
    Set-Content -Path (Join-Path $scriptOptsDir "uosc.conf") -Value $uoscConfText -Encoding UTF8

    $danmakuConfText = Get-Content (Join-Path $RepoRoot "config\script-opts\uosc_danmaku.conf") -Raw -Encoding UTF8
    $cookieForward = (Join-Path $mhDir "cookies\www.bilibili.com.txt") -replace '\\', '/'
    $danmakuConfText = $danmakuConfText -replace '(?m)^cookie_file=.*$', "cookie_file=$cookieForward"
    Set-Content -Path (Join-Path $scriptOptsDir "uosc_danmaku.conf") -Value $danmakuConfText -Encoding UTF8
    Write-Ok "已配置 uosc.conf 与 uosc_danmaku.conf（弹幕默认关闭，点击按钮/按 j 开启）"

    # 4.3 安装 bilibili_playlist.lua
    Copy-Item -Path (Join-Path $RepoRoot "config\scripts\bilibili_playlist.lua") -Destination (Join-Path $configDir "scripts\bilibili_playlist.lua") -Force
    Write-Ok "已安装 B站全类型选集脚本 bilibili_playlist.lua"

    # 4.4 配置 mpv-handler/config.toml
    $mpvComForward = $mpvCom -replace '\\', '/'
    $tomlLines = @(
        "mpv = `"$mpvComForward`"",
        "ytdl = `"$ytdlpForward`""
    )
    if ($Proxy -ne "") {
        $tomlLines += "proxy = `"$Proxy`""
    }
    else {
        $tomlLines += '# proxy = "http://127.0.0.1:7890"'
    }
    Set-Content -Path (Join-Path $mhDir "config.toml") -Value ($tomlLines -join "`n") -Encoding UTF8
    Write-Ok "已写入 mpv-handler/config.toml"

    # ==========================================================================
    # 5. 注册浏览器协议 mpv-handler:// 与 mpv-handler-debug:// (HKCU 免管理员)
    # ==========================================================================
    Write-Step "注册浏览器 URL 协议 (mpv-handler://)"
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
    Write-Ok "协议注册完成（无需管理员权限）"

    Write-Host "`n============================================================" -ForegroundColor Green
    Write-Host " 安装完成！接下来只需在 Chrome 中完成 2 步：" -ForegroundColor Green
    Write-Host " 1. 安装 Tampermonkey + Play with MPV 脚本 (GreasyFork #416271)"
    Write-Host " 2. (推荐) 导出 B站 Cookie 至: $(Join-Path $mhDir 'cookies\www.bilibili.com.txt')"
    Write-Host "    详细图文说明见 docs\chrome-setup.md"
    Write-Host "============================================================`n" -ForegroundColor Green
}
finally {
    if (Test-Path $tmpDir) {
        Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
    }
}

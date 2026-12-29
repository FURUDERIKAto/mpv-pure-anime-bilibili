# Apply the bundled unified diff to a fresh copy of the pinned plugin, including on
# computers where the kit was downloaded as a ZIP and git.exe is unavailable.
param([Parameter(Mandatory)][string]$PluginDir)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false, $true)
$patch = [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'uosc_danmaku.patch'), $utf8)
$expected = @('apis/dandanplay.lua', 'apis/extra.lua', 'main.lua', 'modules/menu.lua', 'modules/parse.lua', 'modules/utils.lua', 'sites/bahamut.lua')
$i = 0
while ($i -lt $patch.Length) {
    if ($patch[$i] -cnotmatch '^--- a/((?:(?:apis|modules|sites)/)?[a-z_]+\.lua)$') {
        throw "Unexpected patch header at line $($i + 1)"
    }
    $name = $Matches[1]
    if ($name -cnotin $expected) { throw "Unexpected patch target: $name" }
    $expected = @($expected | Where-Object { $_ -cne $name })
    if ($patch[$i + 1] -cne "+++ b/$name") { throw "Mismatched patch paths for $name" }
    $i += 2
    $path = Join-Path $PluginDir $name
    $source = [IO.File]::ReadAllLines($path, $utf8)
    $output = New-Object 'System.Collections.Generic.List[string]'
    $cursor = 0
    if ($patch[$i] -notlike '@@ *') { throw "Missing patch for $name" }
    while ($i -lt $patch.Length -and $patch[$i] -notlike '--- a/*') {
        if ($patch[$i] -notmatch '^@@ -(\d+),(\d+) \+(\d+),(\d+) @@$') {
            throw "Invalid patch hunk at line $($i + 1)"
        }
        $start = [int]$Matches[1] - 1
        $oldEnd = $start + [int]$Matches[2]
        $newEnd = [int]$Matches[3] - 1 + [int]$Matches[4]
        if ($start -lt $cursor -or $oldEnd -gt $source.Length) { throw "Invalid range in $name" }
        while ($cursor -lt $start) { $output.Add($source[$cursor++]) }
        $i++
        while ($cursor -lt $oldEnd -or $output.Count -lt $newEnd) {
            if ($i -ge $patch.Length) { throw "Truncated patch for $name" }
            $line = $patch[$i++]
            if ($line -eq '') { $line = ' ' }
            $kind = $line[0]
            $text = $line.Substring(1)
            if ($kind -notin ' ', '+', '-') { throw "Invalid patch line $i" }
            if ($kind -ne '+') {
                if ($source[$cursor] -cne $text) { throw "Patch mismatch in $name at line $($cursor + 1)" }
                $cursor++
            }
            if ($kind -ne '-') { $output.Add($text) }
        }
        if ($cursor -ne $oldEnd -or $output.Count -ne $newEnd) { throw "Incorrect hunk size in $name" }
    }
    while ($cursor -lt $source.Length) { $output.Add($source[$cursor++]) }
    [IO.File]::WriteAllLines($path, $output, $utf8)
}
if ($expected.Count) { throw "Incomplete danmaku patch. Missing: $($expected -join ', ')" }
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'danmaku_sources.lua') -Destination (Join-Path $PluginDir 'modules/danmaku_sources.lua')

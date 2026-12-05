<#
.SYNOPSIS
    卸载由 install.ps1 注册的 mpv-handler:// 与 mpv-handler-debug:// 协议。
#>

$ErrorActionPreference = "Stop"

foreach ($key in @("mpv-handler", "mpv-handler-debug")) {
    $path = "HKCU:\Software\Classes\$key"
    if (Test-Path $path) {
        Remove-Item -Path $path -Recurse -Force
        Write-Host "[OK] 已移除协议注册项: $path" -ForegroundColor Green
    }
    else {
        Write-Host "[SKIP] 未找到注册项: $path" -ForegroundColor DarkGray
    }
}

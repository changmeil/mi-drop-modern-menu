# 卸载小米互传新版右键菜单稀疏包，并清掉对应偏好设置。
# 用法：在 PowerShell 里运行  .\scripts\Uninstall.ps1
param([switch]$NoRestart)

if ($PSVersionTable.PSEdition -eq 'Core') {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoRestart) { $a += '-NoRestart' }
    & powershell.exe @a
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'

Write-Host '[1/2] 移除包注册...'
Get-AppxPackage MiDropModernMenu -ErrorAction SilentlyContinue | Remove-AppxPackage

$pref = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\Preferences\extensions\MiDropModernMenu_vc9dtx877dx8y'
if (Test-Path $pref) { Remove-Item $pref -Recurse -Force }

if (-not $NoRestart) {
    Write-Host '[2/2] 重启 explorer...'
    Get-Process -Name explorer -ErrorAction SilentlyContinue |
        Where-Object SessionId -eq $PID.SessionId | Stop-Process -Force
    Start-Sleep -Seconds 2
}

Write-Host '已卸载。经典菜单（Shift+右键 → 显示更多选项）里的“使用小米互传发送”不受影响。'
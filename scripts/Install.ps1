# 注册（或重装）小米互传新版右键菜单稀疏包，并把它设为显示在“主菜单”而不是“应用扩展”子菜单里。
# 用法：在 PowerShell 里运行  .\scripts\Install.ps1
# 说明：Appx 命令只有 Windows PowerShell 5.1 才有，脚本如果在 pwsh 7 里启动会自动转交给 powershell.exe。
param([switch]$NoRestart)

if ($PSVersionTable.PSEdition -eq 'Core') {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoRestart) { $a += '-NoRestart' }
    & powershell.exe @a
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pkg  = Join-Path $root 'pkg\AppxManifest.xml'
$ext  = Join-Path $root 'ext'

Write-Host '[1/3] 注册稀疏 MSIX 包（开发者模式，免签名）...'
Get-AppxPackage MiDropModernMenu -ErrorAction SilentlyContinue | Remove-AppxPackage
Add-AppxPackage -Register $pkg -ExternalLocation $ext
Get-AppxPackage MiDropModernMenu | Format-List PackageFullName, Status, IsDevelopmentMode

Write-Host '[2/3] 设置“显示在主上下文菜单中”（Enabled=1）...'
$pref = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\Preferences\extensions\MiDropModernMenu_vc9dtx877dx8y'
New-Item -Force -Path $pref | Out-Null
New-ItemProperty -Force -Path $pref -Name Enabled -PropertyType DWord -Value 1 | Out-Null

if (-not $NoRestart) {
    Write-Host '[3/3] 重启 explorer 让新注册生效...'
    Get-Process -Name explorer -ErrorAction SilentlyContinue |
        Where-Object SessionId -eq $PID.SessionId | Stop-Process -Force
    Start-Sleep -Seconds 2
}

Write-Host '完成。右键任意文件/文件夹 → 新版菜单里应直接看到“使用小米互传发送”。'
<#
.SYNOPSIS
  小米互传 · Windows 11 新版右键菜单 —— 一键安装脚本。

.DESCRIPTION
  在本机完成全部安装步骤（无需管理员权限，除非需要替你把“开发人员模式”打开）：
    1) 检查 Windows 版本、开发人员模式、小米电脑管家
    2) ext\ 缺失时（例如刚从 GitHub clone 下来）自动调用 Build-Ext.ps1 从本机小米电脑管家生成
    3) 注册稀疏 MSIX 包（开发人员模式免签名）
    4) 打开“显示在新版右键主菜单里”的偏好开关
    5) 重启资源管理器让菜单立即生效

.PARAMETER SourceRoot
  小米电脑管家安装目录，默认 C:\Program Files\MI\XiaomiPCManager

.PARAMETER NoRestart
  不重启 explorer（稍后自己重启或重新登录）

.PARAMETER Force
  强制重新生成 ext\ 并重新注册

.EXAMPLE
  .\scripts\Install.ps1
  .\scripts\Install.ps1 -NoRestart
  .\scripts\Install.ps1 -SourceRoot 'D:\MI\XiaomiPCManager'
#>
param(
    [string]$SourceRoot = 'C:\Program Files\MI\XiaomiPCManager',
    [switch]$NoRestart,
    [switch]$Force
)

# Appx 命令只有 Windows PowerShell 5.1 才有；如果是在 pwsh 7 里启动的，转交 powershell.exe 重跑一遍
if ($PSVersionTable.PSEdition -eq 'Core') {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-SourceRoot', "`"$SourceRoot`"")
    if ($NoRestart) { $a += '-NoRestart' }
    if ($Force) { $a += '-Force' }
    & powershell.exe @a
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'
$root     = Split-Path -Parent $PSScriptRoot
$pkg      = Join-Path $root 'pkg\AppxManifest.xml'
$ext      = Join-Path $root 'ext'
$dll      = Join-Path $ext '6.0.2.47\MiSmartShare\MiDropShellExt.dll'
$launcher = Join-Path $ext 'Launch.exe'
$icon     = Join-Path $ext '6.0.2.47\MiSmartShare\Assets\midrop_logo.ico'
$pref     = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\Preferences\extensions\MiDropModernMenu_vc9dtx877dx8y'

function Write-Step([string]$n, [string]$msg) { Write-Host "[$n/5] $msg" -ForegroundColor Cyan }
function Fail([string]$msg) { Write-Host "错误：$msg" -ForegroundColor Red; exit 1 }

# ---------- 1. 系统环境 ----------
Write-Step '1' '检查系统环境...'
$build = [Environment]::OSVersion.Version.Build
if ($build -lt 22000) { Fail "需要 Windows 11（当前系统 build $build）。" }
if ($build -lt 26300) {
    Write-Host "  提示：当前系统 build $build，低于 26H2（26300）。条目可能只会出现在“显示更多选项 / 应用扩展”里，不一定能进新版右键主菜单。" -ForegroundColor Yellow
}

$unlockKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
$dev = (Get-ItemProperty -Path $unlockKey -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense
if ($dev -ne 1) {
    Write-Host '  开发人员模式未开启，将弹出管理员授权窗口，确认后自动开启...' -ForegroundColor Yellow
    $cmd = "Set-ItemProperty -Path '$unlockKey' -Name AllowDevelopmentWithoutDevLicense -Type DWord -Value 1 -Force"
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $cmd | Out-Null
    } catch { }
    $dev = (Get-ItemProperty -Path $unlockKey -Name AllowDevelopmentWithoutDevLicense -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense
    if ($dev -ne 1) {
        Fail '开发人员模式没有开启。请手动打开：设置 → 系统 → 开发者选项（或 隐私和安全性 → 开发者选项）→ 开发人员模式，然后重新运行本脚本。'
    }
}
Write-Host "  Windows build $build，开发人员模式  OK"

# ---------- 2. 小米电脑管家 ----------
Write-Step '2' '检查小米电脑管家...'
$verDir = $null
if (Test-Path $SourceRoot) {
    $verDir = Get-ChildItem $SourceRoot -Directory |
        Where-Object { Test-Path (Join-Path $_.FullName 'MiSmartShare\MiDropShellExt.dll') } |
        Sort-Object Name -Descending | Select-Object -First 1
}
$officialLaunch = Join-Path $SourceRoot 'Launch.exe'
if (-not $verDir -or -not (Test-Path $officialLaunch)) {
    Fail "没有在 $SourceRoot 找到小米电脑管家（需要 Launch.exe 和 <版本>\MiSmartShare\MiDropShellExt.dll）。请先安装小米电脑管家；装在别的目录的话用 -SourceRoot 指定。"
}
Write-Host "  已检测到：$SourceRoot（$($verDir.Name)）"

# ---------- 3. ext\ 扩展文件 ----------
Write-Step '3' '准备扩展文件（ext\）...'
$needBuild = $Force -or -not (Test-Path $dll) -or -not (Test-Path $launcher) -or -not (Test-Path $icon)
if ($needBuild) {
    Write-Host '  正在从本机小米电脑管家生成 ext\ ...'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Build-Ext.ps1') -SourceRoot $SourceRoot
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $dll) -or -not (Test-Path $launcher)) { Fail 'Build-Ext.ps1 执行失败。' }
} else {
    Write-Host '  ext\ 已存在，跳过生成（需要重建请加 -Force）。'
}

# ---------- 4. 注册稀疏包 ----------
Write-Step '4' '注册稀疏 MSIX 包（开发人员模式，免签名）...'
Get-AppxPackage MiDropModernMenu -ErrorAction SilentlyContinue | Remove-AppxPackage
Add-AppxPackage -Register $pkg -ExternalLocation $ext -ErrorAction Stop
$p = Get-AppxPackage MiDropModernMenu -ErrorAction SilentlyContinue
if (-not $p -or $p.Status -ne 'Ok') { Fail 'MSIX 包注册失败。' }
Write-Host "  已注册：$($p.PackageFullName)"

# ---------- 5. 主菜单偏好 + 刷新 ----------
Write-Step '5' '设置新版右键主菜单显示开关...'
New-Item -Force -Path $pref | Out-Null
New-ItemProperty -Force -Path $pref -Name Enabled -PropertyType DWord -Value 1 | Out-Null

if (-not $NoRestart) {
    Write-Host '  重启资源管理器 explorer ...'
    Get-Process -Name explorer -ErrorAction SilentlyContinue |
        Where-Object SessionId -eq $PID.SessionId | Stop-Process -Force
    Start-Sleep -Seconds 2
} else {
    Write-Host '  已跳过重启 explorer（-NoRestart）。重新登录或重启资源管理器后生效。' -ForegroundColor Yellow
}

Write-Host ''
Write-Host '安装完成！右键任意文件，或文件夹图标 → 新版右键菜单顶层的“使用小米互传发送”。' -ForegroundColor Green
Write-Host '不喜欢了可运行 卸载.cmd（或 scripts\Uninstall.ps1）恢复原状。'
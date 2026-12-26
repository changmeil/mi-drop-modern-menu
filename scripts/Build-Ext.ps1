<#
.SYNOPSIS
  从本机已安装的小米电脑管家里生成 ext\ 目录（Install.ps1 会在 ext\ 缺失时自动调用）。

.DESCRIPTION
  生成内容：
    ext\6.0.2.47\MiSmartShare\MiDropShellExt.dll       官方 DLL 副本 + 内嵌 msix 身份（RT_MANIFEST id=2, lang=0x0409）
    ext\6.0.2.47\MiSmartShare\Assets\midrop_logo.ico   菜单图标
    ext\Launch.exe                                       转发壳（LaunchShim.cs 编译）

.PARAMETER SourceRoot
  小米电脑管家安装目录，默认 C:\Program Files\MI\XiaomiPCManager
#>
param(
    [string]$SourceRoot = 'C:\Program Files\MI\XiaomiPCManager'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sourceRoot = $SourceRoot
$verName = '6.0.2.47'   # 目录名只是占位，DLL 只认“往上 3 层”这个层级

# 1) 找到官方 MiSmartShare 目录（取版本号最大的那个）
$verDir = Get-ChildItem $sourceRoot -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'MiSmartShare\MiDropShellExt.dll') } |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $verDir) { throw "没找到 MiSmartShare\MiDropShellExt.dll（$sourceRoot）" }
$srcDll = Join-Path $verDir.FullName 'MiSmartShare\MiDropShellExt.dll'
$srcIco = Join-Path $verDir.FullName 'MiSmartShare\Assets\midrop_logo.ico'
if (-not (Test-Path $srcIco)) {
    $srcIco = Get-ChildItem (Join-Path $verDir.FullName 'MiSmartShare') -Recurse -Filter 'midrop_logo.ico' | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $srcIco) { throw "没找到 midrop_logo.ico（$($verDir.FullName)）" }

$shareDir = Join-Path $root "ext\$verName\MiSmartShare"
$assetsDir = Join-Path $shareDir 'Assets'
New-Item -ItemType Directory -Force -Path $assetsDir | Out-Null

# 2) 复制 DLL 并把 RT_MANIFEST 资源替换成带 msix 身份的版本（否则 PackagedCOM 不认包身份）
Copy-Item $srcDll (Join-Path $shareDir 'MiDropShellExt.dll') -Force
$manifestPath = Join-Path $PSScriptRoot 'MiDropShellExt.manifest'
$manifestBytes = [IO.File]::ReadAllBytes($manifestPath)

Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class ResUpd {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr BeginUpdateResourceW(string p, bool del);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool UpdateResourceW(IntPtr h, IntPtr type, IntPtr name, ushort lang, byte[] data, uint size);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool EndUpdateResourceW(IntPtr h, bool discard);
  public static bool Replace(string file, int type, int name, ushort lang, byte[] data) {
    IntPtr h = BeginUpdateResourceW(file, false);
    if (h == IntPtr.Zero) return false;
    bool ok = UpdateResourceW(h, (IntPtr)type, (IntPtr)name, lang, data, (uint)data.Length);
    if (!ok) { EndUpdateResourceW(h, true); return false; }
    return EndUpdateResourceW(h, false);
  }
}
'@

$dllPath = Join-Path $shareDir 'MiDropShellExt.dll'
if (-not [ResUpd]::Replace($dllPath, 24, 2, 0x0409, $manifestBytes)) {
    throw "替换 RT_MANIFEST 失败：$dllPath"
}

# 3) 图标
Copy-Item $srcIco (Join-Path $assetsDir 'midrop_logo.ico') -Force

# 4) 编译 Launch.exe 转发壳（应用里没有运行时，用系统自带的 .NET Framework 4 csc 编译）
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = 'C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw '找不到 .NET Framework 4 的 csc.exe，无法编译 Launch.exe' }
& $csc /nologo /optimize+ /codepage:65001 /target:winexe "/out:$root\ext\Launch.exe" "$PSScriptRoot\LaunchShim.cs"
if ($LASTEXITCODE -ne 0) { throw "csc 编译 Launch.exe 失败" }

Write-Host "ext\ 已生成："
Get-ChildItem (Join-Path $root 'ext') -Recurse -File | ForEach-Object { Write-Host ("  " + $_.FullName.Substring($root.Length + 1) + "  " + $_.Length + "B") }
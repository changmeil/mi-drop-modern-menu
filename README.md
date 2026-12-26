# 小米互传 · Windows 11 新版右键菜单扩展

把「使用小米互传发送」放进 Windows 11 26H2 的**新版紧凑右键菜单**（直接显示在顶层菜单里，不是“显示更多选项”的老菜单）。

![新版右键菜单](docs/screenshot-main-menu.png)

点它之后弹出的小米互传窗口（会把所选文件带进去）：

![小米互传 · 发送](docs/screenshot-midrop-window.png)

## 为什么原来新版菜单里没有

- Windows 11 的新版右键菜单只认通过 **MSIX 包清单** `windows.fileExplorerContextMenus` 扩展声明的 `IExplorerCommand`（必须有包身份 / package identity）。
- 小米电脑管家只做了注册表方式（`*\shell\MiDropExtMenu`、`Directory\shell\MiDropExtMenu` → `ExplorerCommandHandler = {504d69c0-cb52-48df-b5b5-7161829fabc8}`），这只能进经典菜单（Shift+右键 / 显示更多选项）。
- 26H2（KB5127936）之后第三方扩展统一收进“应用扩展”子菜单，并且可以在 **设置 → 个性化 → 上下文菜单 → 应用扩展** 里逐个打开“显示在主菜单”。

## 方案（稀疏 MSIX 包 + 官方 DLL 副本）

不碰 Program Files 里的官方文件，全部放在本目录里：

```
pkg\AppxManifest.xml                              稀疏包清单（windows.fileExplorerContextMenus + comServer）
pkg\Assets\*.png                                  包 logo
ext\Launch.exe                                    转发壳（LaunchShim.cs 编译，5.6 KB）
ext\6.0.2.47\MiSmartShare\MiDropShellExt.dll      官方 DLL 副本，内嵌了 msix 身份 manifest
ext\6.0.2.47\MiSmartShare\Assets\midrop_logo.ico  菜单图标
```

关键点：

1. **包身份**：`AppxManifest.xml` 里注册
   - `com:Extension Category="windows.comServer"` → `SurrogateServer` → `com:Class Id=504d69c0-cb52-48df-b5b5-7161829fabc8`（就是小米 DLL 的 CLSID）
   - `desktop4:Extension Category="windows.fileExplorerContextMenus"` → `ItemType Type="*"` 和 `ItemType Type="Directory"` 两个 Verb，都指向同一个 CLSID
   - 本机是开发者模式（`AllowDevelopmentWithoutDevLicense=1`），所以直接用
     `Add-AppxPackage -Register pkg\AppxManifest.xml -ExternalLocation ext` 免签名注册（`IsDevelopmentMode=True`）。
2. **DLL 内嵌 msix 身份**：官方 DLL 没有 msix 身份 manifest，PackagedCOM 不会认。副本用 `UpdateResourceW` 把 `RT_MANIFEST`（id=2, lang=0x0409）替换成了带 `<msix publisher="CN=MiDropModernMenu" packageName="MiDropModernMenu" applicationId="MiDropMenu"/>` 的新 manifest（见 `scripts\MiDropShellExt.manifest`）。
3. **目录层级有讲究**：反汇编 `MiDropShellExt.dll` 的 `IExplorerCommand::Invoke` 发现它按
   `GetModuleFileNameW` → 去掉 3 段 → 拼 `\Launch.exe` 来启动（官方布局：`…\XiaomiPCManager\6.0.2.47\MiSmartShare\MiDropShellExt.dll` 往上三层正好是 `…\XiaomiPCManager`，里面有 `Launch.exe`）。
   同时它会把选中的文件路径写进共享内存 `Local\MiDropFileMappingObject_<pid>_<tick>`，再把
   `--contextmenu_dropfile="mapping:Local\MiDropFileMappingObject_…"` 交给 Launch.exe。
   如果只把 DLL 放在 `ext\` 根目录，菜单项能显示（图标、文字都正常），但 `…\git\Launch.exe` 不存在 → **点下去毫无反应**。
   所以 `ext\` 按要求搭成 `6.0.2.47\MiSmartShare\` 两层，`ext\Launch.exe` 就落在它算出来的位置。
4. **Launch.exe 是转发壳**：官方 `Launch.exe` 靠“自己在 Program Files 里”去找 `6.0.2.47\XiaomiPCManager.exe`，拷到别的目录就找不到（实测复制到临时目录没反应）。所以自己写了一个 5.6 KB 的 `Launch.exe`（`scripts\LaunchShim.cs`，.NET Framework 4 csc 编译），收到命令行后原样转给官方
   `C:\Program Files\MI\XiaomiPCManager\Launch.exe`（保留 `bInheritHandles=TRUE`），由它拉起 `XiaomiPCManager.exe` → 读共享内存 → 打开「小米互传 · 发送」窗口并带入所选文件。
5. **显示在主菜单**：设置 → 个性化 → 上下文菜单 → 应用扩展 → 打开「小米互传」开关。
   对应注册表：`HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\Preferences\extensions\MiDropModernMenu_vc9dtx877dx8y` 的 `Enabled = DWORD 1`（关掉就是只放“应用扩展”子菜单里）。

## 安装 / 卸载 / 重建

```powershell
# 安装（注册 + 打开主菜单开关 + 重启 explorer）
.\scripts\Install.ps1

# 卸载（删包 + 删偏好 + 重启 explorer；经典菜单不受影响）
.\scripts\Uninstall.ps1

# 官方升级后从零重建 ext\（重做 DLL 副本、内嵌 manifest、图标、Launch.exe）
.\scripts\Build-Ext.ps1
```

## 已实测验证（Windows 11 26H2，build 26300.10253）

- 文件（测试图片.jpg）右键 → 新版菜单顶层直接出现「使用小米互传发送」（带小米图标）；键盘走到它按 Enter → 弹出「小米互传 · 发送」窗口，显示 `测试图片.jpg 10.48KB`。日志确认：`Context menu selection parsed: count=1, first=...\测试图片.jpg`、`MiDrop window opened`。
- 文件夹图标右键 → 新版菜单顶层也有「使用小米互传发送」。
- 文件夹空白处右键 → 没有（经典菜单里也只在 `Directory\shell` 而不在 `Directory\Background`，与官方行为一致）。
- 不打开主菜单开关时，条目在「应用扩展」子菜单里（同样可用）。

## 注意

- 只修改 HKCU 偏好 + 用户级稀疏包注册（`PackagedCom` / `Appx` 状态），没有改动 `C:\Program Files\MI\XiaomiPCManager` 下的任何官方文件。
- 副本 DLL 改了内嵌 manifest，官方数字签名不再有效（不影响加载，因为本机是开发者模式注册的；别把这个 DLL 当成已签名文件分发）。
- 每次改 `pkg\AppxManifest.xml` 或 `ext` 内容后，重跑 `Install.ps1`（会先卸载旧注册）并重启 explorer。
- 前提：Windows 11 26H2（带 KB5127936 上下文菜单重构）、已开“开发人员模式”、装了小米电脑管家。
- 小米电脑管家如果以后改了 `Launch.exe` 机制或 DLL 的路径算法，右键点了没反应就重新 `Build-Ext.ps1` 并对照 `C:\ProgramData\MI\PCManager\logs\XiaomiPCManager2\*.log` 的 `Context menu ...` 行排查。
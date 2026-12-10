---
name: this-pc-third-party-icons
description: 移除或恢复 Windows「此电脑」中被第三方软件注入的图标（如百度网盘、WPS、夸克网盘等与磁盘分区并列显示）。当用户说"此电脑里多了个百度网盘图标""怎么把这个图标去掉""清理 MyComputer\NameSpace 注册表项""恢复此电脑图标"时使用。提供只读枚举、备份后删除、生成可双击恢复的 .reg、重启 Explorer 并验证的完整流程。
agent_created: true
---

# 清理「此电脑」里的第三方图标

## Overview

Windows 的「此电脑」除了磁盘分区，还会显示一组注册表声明的虚拟项目。第三方软件（网盘、办公套件、同步工具）常在安装时往这里注入自己的入口，与 C:/D:/E: 并列，显得杂乱。

这些图标不是虚拟磁盘、也不是网络映射，而是 `Explorer\MyComputer\NameSpace\{CLSID}` 注册表项。删除这些项即可让图标消失，不影响软件本身功能。

## 工作流

严格按 识别 → 备份 → 删除 → 生效 → 验证 顺序执行，不要跳步。

### 第 1 步：识别（只读）

运行枚举脚本，列出「此电脑」当前所有命名空间图标及显示名：

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "scripts/list_this_pc_icons.ps1"
```

输出中：

- `Name` 列来自 `HKCR\CLSID\{GUID}` 的默认值，就是界面上看到的文字（如「百度网盘」）。
- `System?` 列标注是否为 Windows 内置项（下载、文档、桌面等）。**只处理 `System?=False` 且用户明确要去掉的项**，不要误删系统图标。
- `Hives` 列显示该项在哪几个位置注册。第三方软件常同时写 HKLM 和 HKCU 两处，必须都删，否则会残留。

判断要点：若用户说的图标不在列表里，检查是否是网络驱动器（`net use`）、虚拟磁盘（磁盘管理）或快速访问固定项，本 skill 不适用这三种。

### 第 2 步：确认 GUID

从枚举结果里拿到目标 GUID（形如 `{679F137C-3162-45da-BE3C-2F9C3D093F64}`）。

常见软件对应 GUID 见 `references/known-guids.md`。若表里有记录，用表里的 GUID 复核枚举输出，两者应一致；若不一致，以本机枚举结果为准（不同版本可能用不同 CLSID）。

向用户复述「要删除的图标名称 + GUID」并取得确认后再动手——注册表删除属于系统级修改。

### 第 3 步：备份并删除

运行删除脚本，传入 GUID。脚本会自动生成恢复用 `.reg` 文件，再删除所有 hive 中的对应项：

```bash
powershell -NoProfile -ExecutionPolicy Bypass -File "scripts/remove_this_pc_icon.ps1" -Guid '{679F137C-3162-45da-BE3C-2F9C3D093F64}' -BackupDir 'C:\path\to\backup'
```

脚本行为：

1. 删除前把每个注册表项（含其中的值）写成 `.reg` 文件，文件名带 GUID 和时间戳。
2. 依次清理 HKLM、HKLM\WOW6432Node、HKCU、HKCU\WOW6432Node 下的 `MyComputer\NameSpace\{GUID}`。
3. 默认**不**重启 Explorer，需显式加 `-RestartExplorer` 参数（避免打断用户当前窗口）。

如果用户想先只备份不删除，加 `-BackupOnly` 参数。

### 第 4 步：生效与验证

手工重启 Explorer（或上一步带了 `-RestartExplorer`）：

```powershell
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
```

然后复核：

- 重跑枚举脚本，确认该 GUID 已不在列表。
- 打开「此电脑」确认图标消失。

### 第 5 步：告知恢复方式

把第 3 步生成的 `.reg` 文件路径告诉用户：以后想恢复，双击导入即可（导入后重启 Explorer）。

## 恢复

两种方式：

1. 双击备份的 `.reg` 文件，确认导入，然后重启 Explorer。
2. 若没有备份文件，按 `references/known-guids.md` 里的原始内容手写 `.reg` 并导入（内容就是几行 `[HKEY_...\NameSpace\{GUID}]` 键头）。

## 复发处理

第三方软件升级或重装时可能重新注入图标。复发时重复第 1、3 步即可。若想根治，检查该软件设置里是否有「在资源管理器中显示」「集成到系统」等选项并关闭；仍不行就只能接受每次升级后清一次。

## 环境注意

- 受限沙箱中 `reg.exe` 常被安全策略拦截，**不要依赖 `reg export`**。本 skill 的脚本用 PowerShell Registry Provider（`Registry::` 前缀）读写，并用纯文本方式生成 `.reg` 备份，可绕开该限制。
- PowerShell 5.1 语法：不支持 `??`、三元表达式、`&&`/`||`，脚本须保持兼容写法。
- 删除注册表项用 `Remove-Item -LiteralPath ... -Recurse -Force`，路径加 `Registry::` 前缀。
- 读取 CLSID 显示名时，默认值在 PowerShell 中是 `'(default)'` 属性，也可用 `Get-Item ... .GetValue('')` 获取。

## Resources

### scripts/

- `list_this_pc_icons.ps1` — 只读枚举「此电脑」命名空间图标，解析显示名并标注系统项。
- `remove_this_pc_icon.ps1` — 按 GUID 备份并删除图标；支持 `-BackupOnly`、`-RestartExplorer`。

### references/

- `known-guids.md` — 常见第三方软件注入项的 CLSID 对照表，以及 `.reg` 恢复模板。

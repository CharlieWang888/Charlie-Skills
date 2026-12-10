# 常见第三方图标 CLSID 对照表

本表记录常见软件往「此电脑」注入的 CLSID。**不同版本 / 不同语言系统可能使用不同 CLSID，实际操作前必须先用 `list_this_pc_icons.ps1` 在本机枚举确认，不要只照表删。**

## 已确认（本机实测）

| 软件 | CLSID | 显示名 | 常见注册位置 |
| --- | --- | --- | --- |
| 百度网盘 | `{679F137C-3162-45da-BE3C-2F9C3D093F64}` | 百度网盘 | HKLM + HKCU 的 `MyComputer\NameSpace` |

## 其他常见软件（需本机枚举确认）

不少同类软件使用相似机制，但 CLSID 因版本而异，本表不预填具体值。遇到时按以下方式识别：

- WPS Office、夸克网盘、阿里云盘、115、OneDrive（企业版集成）、Adobe Creative Cloud 等，都可能在 `NameSpace` 下注入入口。
- 识别方法：运行枚举脚本，看 `System?=no` 的项，其 `Name` 就是显示名，直接对应软件。
- 若枚举结果里找不到用户说的图标，大概率不是 NameSpace 机制，改用：
  - `net use` — 网络映射驱动器
  - 磁盘管理 — 虚拟磁盘 / 挂载的 VHD
  - 资源管理器「快速访问」的固定项

## Windows 内置项（勿删）

以下 GUID 是 Windows 自带的「下载 / 文档 / 图片 / 音乐 / 视频 / 桌面」等入口，不要删除：

```
{088e3905-0323-4b02-9826-5d99428e115f}
{1CF1260C-4DD0-4ebb-811F-33C572699FDE}
{24ad3ad4-a569-4530-98e1-ab02f9417aa8}
{374DE290-123F-4565-9164-39C4925E467B}
{3ADD1653-EB32-4cb0-BBD7-DFA0ABB5ACCA}
{3dfdf296-dbec-4fb4-81d1-6a3438bcf4de}
{A0953C92-50DC-43bf-BE83-3742FED03C9C}
{A8CDFF1C-4878-43be-B5FD-F8091C1C60D0}
{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}
{d3162b92-9365-467a-956b-92703aca08af}
{f86fa3ab-70d2-4fc7-9c99-fcbf05467f3a}
```

## 恢复 .reg 模板

删除脚本会自动生成带键值的备份。若无备份，可手工写如下内容并双击导入：

```reg
Windows Registry Editor Version 5.00

[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\{679F137C-3162-45da-BE3C-2F9C3D093F64}]

[HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\{679F137C-3162-45da-BE3C-2F9C3D093F64}]
```

导入后重启 Explorer 生效。前提：HKCR 下的 CLSID 定义仍在（本 skill 只删 NameSpace 引用，不动 CLSID 定义，因此该前提通常成立）。

## 机制说明

「此电脑」窗口本质上是一个 Shell 命名空间视图，它把注册表 `HKLM/HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\` 下的每个子项当作一个 GUID，去 `HKCR\CLSID\{GUID}` 查显示名和图标处理逻辑。

因此：

- 图标文本来自 CLSID 项的默认值（如「百度网盘」），不是 NameSpace 子项本身。
- 同一个 GUID 可能同时写在 HKLM 和 HKCU，只删一处会残留。
- 删除 NameSpace 子项只是取消「在窗口里显示」，不会卸载软件、也不会删除 CLSID 定义，属于低风险操作。
- 软件升级 / 重装时安装程序常会重新写入这些项，导致图标复发。

# 快捷方式图标左下角黑块

## 症状识别

- 桌面快捷方式（应用图标）左下角出现纯黑方块，位置正好是 Windows 快捷方式小箭头所在处。
- 非快捷方式图标（回收站、普通文件夹、系统图标）完全正常。
- 切换主题、清除图标缓存、重启电脑均无效，问题反复出现。

**关键判断：只有快捷方式中招 → 直接查 `Shell Icons` 的 29 号值，不要先折腾缓存。**

## 根因

注册表 `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons` 下的字符串值 `29`，控制快捷方式左下角的箭头覆盖图标。

部分主题或美化工具为了「去掉难看的小箭头」，把 `29` 改成一个空白图标路径（常见为 `%systemroot%\Blank.ico`）。该文件不存在、被删除或渲染失败时，Windows 不会回退到默认箭头，而是在该位置画出纯黑方块。

错误配置常驻注册表，缓存重建时会按它重新渲染，因此清缓存、换主题、重启都不能根治。

## 诊断

只读检查：

```powershell
Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons' -ErrorAction SilentlyContinue | Format-List *
```

判定要点：

- 存在 `29` 且值指向某个 `.ico` / `.dll` 资源，尤其是 `Blank.ico` 或已被删除的路径 → 命中本问题。
- 确认快捷方式机制仍启用：`Get-ItemProperty 'Registry::HKEY_CLASSES_ROOT\lnkfile'` 的 `IsShortcut` 存在。
- 检查 `%WINDIR%\Blank.ico` 是否存在，进一步佐证。

## 修复

1. 备份原值：能执行 `reg export` 就导出整个 `Shell Icons` 项；被拦截时，把原值（如 `29 = %systemroot%\Blank.ico`）记录到对话或文档，确保可回退。

2. 删除 29 号值，恢复系统默认箭头机制：

```powershell
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons' -Name '29' -Force
```

3. 清除图标与缩略图缓存，强制重建：

```powershell
Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800
$dir = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.Name -like 'iconcache_*.db' -or $_.Name -like 'thumbcache_*.db' } | ForEach-Object { [System.IO.File]::Delete($_.FullName) }
$root = "$env:LOCALAPPDATA\IconCache.db"
if (Test-Path -LiteralPath $root) { [System.IO.File]::Delete($root) }
```

4. 重启 Explorer：

```powershell
Start-Process explorer.exe
```

5. 验证：`29` 已不存在、`IsShortcut` 仍在、`iconcache_*.db` 重新生成；桌面按 F5 刷新后黑块消失，箭头恢复。

## 备注

- 空图标文件（如 `C:\Windows\Blank.ico`）可以保留，失去注册表引用后不再有影响。
- 若删除 `29` 后仍有黑块，检查 `Shell Icons` 下是否还有其他数字键被主题写入，逐个备份后删除测试。
- 想彻底避免复发，卸载写入该值的主题或美化工具，并确认其卸载后没有残留注册表覆盖。
- 经验口诀：**只有快捷方式黑块 = 查 29 号值；全部图标异常 = 查缓存。**

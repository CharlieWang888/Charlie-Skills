# 电源状态与 SetSuspendState 参考

## SetSuspendState 签名

```c
BOOL SetSuspendState(
  BOOL hibernate,         // TRUE=休眠(S4), FALSE=睡眠(S3)
  BOOL forceCritical,     // TRUE=强制挂起，不给程序拒绝的机会
  BOOL disableWakeEvent   // TRUE=禁用唤醒事件；FALSE=允许(如鼠标/网络唤醒)
);
```

位于 `powrprof.dll`，返回非 0 表示成功发起挂起。该调用是**阻塞**的：机器进入睡眠后，直到被唤醒才会返回；所以日志/脚本里"调用返回"的时刻往往是唤醒之后，而非刚睡下。

本 skill 的两个脚本都用 `forceCritical=true, disableWakeEvent=false`：确保一定睡得下去，同时保留正常唤醒方式。

## S3 睡眠 vs S4 休眠

| 维度 | 睡眠 S3 (Sleep) | 休眠 S4 (Hibernate) |
|---|---|---|
| 内存 | 保持供电 | 内容写入硬盘后断电 |
| 耗电 | 少量 | 零 |
| 唤醒速度 | 快（数秒） | 慢（需从硬盘恢复镜像） |
| 断电风险 | 未保存数据丢失 | 数据已落盘，不丢 |
| 前提 | 固件支持 S3 | 需 `powercfg /h on` 启用休眠文件 |
| 适用 | 短暂离开 | 长时间离开 / 笔记本防耗尽 |

Windows 还有 **混合睡眠 (Hybrid Sleep)**：先写入硬盘再进入 S3，兼顾快速唤醒和断电保护；部分固件或虚拟化环境不支持，用 `powercfg /a` 查看本机可用状态。

## powercfg /a 输出解读

```
此系统上有以下睡眠状态:
    待机 (S3)
    休眠
    快速启动
此系统上没有以下睡眠状态:
    待机 (S1)  系统固件不支持...
```

- 列出即代表可用；"没有"的项目后面会注明原因（固件不支持、虚拟机监控程序不支持等）。
- 只有"休眠"但未列出 S3 时，只能用休眠。
- 显示"混合睡眠...虚拟机监控程序不支持"属正常，不影响 S3/S4。

## 常见失败原因

1. **休眠未启用**：`powercfg /a` 无"休眠"项。管理员运行 `powercfg /h on`，会创建 hiberfil.sys。
2. **固件禁用 S3**：只能改用休眠或现代待机。
3. **Add-Type 被拦**：受限沙箱里 .NET 类型编译可能被安全策略拦。改用 Python：
   ```python
   import ctypes
   ctypes.windll.powrprof.SetSuspendState(False, True, False)  # 睡眠
   # 或 True 表示休眠
   ```
4. **rundll32 方式不可靠**：`rundll32.exe powrprof.dll,SetSuspendState 0,1,0` 在休眠启用时可能实际执行休眠，且 LOLBin 常被安全软件拦截，不推荐。
5. **schtasks 被拦**：受限环境里计划任务命令常被拦；定时需求改用进程内倒计时（Python `time.sleep` + 直接调用睡眠 API）。

## 桌面快捷方式要点

- `.ps1` 双击默认用记事本打开，不会执行。快捷方式的 Target 应指向 `powershell.exe`，参数用 `-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<脚本路径>"`。
- `-WindowStyle Hidden` 让执行窗口隐藏；调试阶段可去掉以便看到错误提示。
- 图标可用 `.ico` 文件或 `dll,索引` 形式；自定义图标走 `IShellLinkW::SetIconLocation`。
- 创建后立刻用 `IShellLinkW::GetPath/GetArguments/GetIconLocation` 读回核对，避免参数丢失（尤其动态下拉类参数在 UI 工作流里易丢，命令行传参则稳定）。

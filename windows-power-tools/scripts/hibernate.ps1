# 休眠 (S4) - 内存写入硬盘后完全断电，最省电；唤醒较慢但不丢数据
$sig = @"
using System;
using System.Runtime.InteropServices;
public static class PowerCtl {
    [DllImport("powrprof.dll", SetLastError = true)]
    public static extern bool SetSuspendState(bool hibernate, bool forceCritical, bool disableWakeEvent);
}
"@
Add-Type -TypeDefinition $sig
Write-Host "正在进入休眠 (S4)..." -ForegroundColor Cyan
$ok = [PowerCtl]::SetSuspendState($true, $true, $false)
if (-not $ok) {
    Write-Host "调用失败：请确认已启用休眠（管理员运行 powercfg /h on）。" -ForegroundColor Red
    Start-Sleep -Seconds 5
}

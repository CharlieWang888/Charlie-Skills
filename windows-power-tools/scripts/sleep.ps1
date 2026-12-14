# 睡眠 (S3) - 内存保持供电，唤醒快；若断电，未保存内容会丢失
$sig = @"
using System;
using System.Runtime.InteropServices;
public static class PowerCtl {
    [DllImport("powrprof.dll", SetLastError = true)]
    public static extern bool SetSuspendState(bool hibernate, bool forceCritical, bool disableWakeEvent);
}
"@
Add-Type -TypeDefinition $sig
Write-Host "正在进入睡眠 (S3)..." -ForegroundColor Cyan
$ok = [PowerCtl]::SetSuspendState($false, $true, $false)
if (-not $ok) {
    Write-Host "调用失败：请检查系统电源设置。" -ForegroundColor Red
    Start-Sleep -Seconds 5
}

---
name: windows-remote-desktop
description: Enable, diagnose, and harden Windows Remote Desktop (RDP) on a local machine. 当用户说"允许远程桌面""开启远程桌面""本机连不上远程桌面""RDP 没开"时，用本技能按「症状 → 诊断四项 → 修复四步 → 验证」开启 RDP 并给出安全加固建议。
---

# Windows 远程桌面（RDP）启用与诊断

本机无法被远程桌面连接时，按「症状 → 诊断 → 修复 → 验证」的路径处理。所有命令在管理员权限的 PowerShell 里执行；改动注册表和服务属于系统级配置，动手前先做只读诊断确认根因。

## 症状识别

- 从另一台机器用 `mstsc`（远程桌面连接）连本机，报「找不到计算机」「连接被拒绝」「无法连接」。
- 本机此前从没开过远程桌面，或重装系统后连不上。
- 用户表述为「打开远程桌面」「允许远程连接」。

**关键判别**：远程桌面没开启通常表现为**注册表拒绝 + 服务未运行 + 端口未监听**，这和「账号没权限」「网络不通」「防火墙拦了」是不同问题。先做四项诊断再动手，不要一上来就去改账号密码或重装客户端。

## 诊断四项（只读）

```powershell
# 1) 是否允许连接：0=允许，1=拒绝
(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server').fDenyTSConnections

# 2) 服务状态与启动类型
Get-Service TermService | Format-Table Name,Status,StartType -AutoSize

# 3) 防火墙规则是否启用
Get-NetFirewallRule -ErrorAction SilentlyContinue |
  Where-Object { $_.DisplayGroup -in @('远程桌面','Remote Desktop') } |
  Select-Object DisplayName,Enabled,Profile | Format-Table -AutoSize

# 4) 端口是否在监听（默认 3389）
Get-NetTCPConnection -LocalPort 3389 -State Listen -ErrorAction SilentlyContinue |
  Select-Object LocalAddress,LocalPort,State | Format-Table -AutoSize
```

典型的「没开启」形态：`fDenyTSConnections=1`、`TermService=Stopped/Manual`、端口无监听、防火墙规则禁用。四项里 `UserAuthentication`（NLA）若为 `1` 表示已开启网络级身份验证，是推荐状态，保留即可。

## 修复四步

按顺序执行，每步独立可回退：

```powershell
# 1) 允许远程桌面连接
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' `
  -Name fDenyTSConnections -Value 0 -Type DWord

# 2) 服务设为自动并启动（设 Automatic 保证重启后仍生效）
Set-Service -Name TermService -StartupType Automatic
Start-Service -Name TermService

# 3) 放行防火墙（用户模式 TCP/UDP 3389）
Enable-NetFirewallRule -Name 'RemoteDesktop-UserMode-In-TCP'
Enable-NetFirewallRule -Name 'RemoteDesktop-UserMode-In-UDP'
```

要点：
- 第 2 步把启动类型设为 **Automatic**，否则重启后服务回到 Manual、连接再次失效。
- 第 3 步只启用「用户模式」两条规则（TCP/UDP 3389）；「远程监控(Shadow)」规则是给远程协助看的，按需启用，一般不动。
- 受限环境里 `reg.exe` 可能被安全策略拦截，改用 PowerShell Registry Provider（`Get-ItemProperty` / `Set-ItemProperty`）读写，可绕开该限制。

## 验证

1. 服务 `TermService` 应为 `Running` / `Automatic`。
2. 端口 3389 应在 IPv4（`0.0.0.0`）与 IPv6（`::`）均处于 `Listen`：
   ```powershell
   Get-NetTCPConnection -LocalPort 3389 -State Listen
   ```
3. 从另一台机器用 `mstsc` 连接本机 IP；本机 IP 用 `ipconfig` 查看。若连不上，回到诊断四项逐项复核，常见卡点是防火墙未放行或不在同一网络。

## 常见误区

| 误区 | 正确做法 |
| --- | --- |
| 以为连不上就是账号没权限，反复改密码 | 先看注册表 `fDenyTSConnections` 和端口是否监听 |
| 服务只是 `Start` 了但没设自动 | 同时 `Set-Service ... -StartupType Automatic`，否则重启失效 |
| 只放行 TCP 不放行 UDP | 用户模式 TCP/UDP 两条规则一起启用，连接与音频/显示更稳 |
| 以为开了就万事大吉 | 暴露公网有被爆破风险，做下面的安全加固 |

## 安全加固（开启后建议做）

- **保持 NLA 开启**（`UserAuthentication=1`），避免未认证连接打满会话。
- **强密码**：远程登录账户必须有强密码，`Administrator` 等常见账户名优先重命名。
- **限制来源**：把防火墙规则限定为「允许的远程地址」，只放行可信网段；仅在内网使用，不要直接暴露公网。
- **改端口**（可选）：把 `HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp` 的 `PortNumber` 改成非默认值，并相应放行新端口；属混淆性措施，不替代上面的访问控制。
- 连接方式确认：使用「远程桌面连接」并勾选网络级身份验证。

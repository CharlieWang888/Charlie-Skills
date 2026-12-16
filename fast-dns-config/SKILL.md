---
name: fast-dns-config
description: Windows 公共 DNS 自动测速与配置工具库。当用户说"网速慢/解析慢/换 DNS/测一下 DNS/一键优化 DNS/配置最快的 DNS"，或需要批量 ping 测速公共 DNS 并写入网卡、排查 DNS 劫持或解析慢时使用。提供自包含 .cmd 脚本（全区域候选池混排测速取最快前 6、写入前后 flushdns、VPN 检测、网卡自动检测），并说明 VPN 对测速与 DNS 生效的影响。
agent_created: true
---

# 公共 DNS 自动测速与配置

## Overview

一个开箱即用的 Windows 批处理脚本：ping 测速一大批公共 DNS（中国大陆 / 港澳台 / 亚洲 / 美国 / 欧洲），按延迟排序取最快的前 6 个写入指定网卡，并在写入前后各执行一次 `ipconfig /flushdns`。脚本自包含、零第三方依赖、不含任何机器相关的绝对路径。

> **来源声明**：本工具的部分公共 DNS 与运营商 DNS 地址参考自开源项目 [Kukaina/DnsTools](https://github.com/Kukaina/DnsTools/)（一款内置 122 个常用 DNS 的测速与污染检测工具），在此致谢。候选清单的运营方、可靠性分级与更多来源见 `references/public-dns-list.md`。

两个核心知识点：

1. **DNS 客户端缓存会掩盖切换效果**。写入新 DNS 后，缓存里仍是通过旧 DNS 解析出的域名记录，不 flush 就可能"看起来解析正常"却根本没走新服务器。所以写入前后各 flush 一次。
2. **VPN 会让这套流程失真**。开 VPN 时 ping 走隧道、DNS 被接管，测速结果和写入配置都不可信。跑脚本前必须先关 VPN。详见 `references/vpn-impact.md`。

## 何时使用

- 感觉网速慢、网页打开慢、怀疑 DNS 解析慢或被劫持，想一键换成当前最快的公共 DNS。
- 想批量对比一批公共 DNS 的 ICMP 延迟（测试模式不改动配置）。
- 排查"改了 DNS 不生效""DNS 切换后解析还是老样子"这类缓存问题。

## 工作流

### 第 1 步：确认前提

1. **关闭 VPN / 代理的全局或 TUN 模式**（纯系统代理对 ICMP 无影响，可不管）。脚本会检测已连接的 VPN 虚拟网卡并提示，但仍以用户实际关闭为准。
2. 确认目标网卡。默认自动检测第一个"已连接"的非虚拟网卡；也可显式指定：

```bat
set IFACE=WLAN
```

脚本检测到 VPN 虚拟网卡时会打印警告并要求确认；直接回车退出，输入 `y` 才继续。

### 第 2 步：先测速（可选，不改配置）

```bat
Set-FastDNS.cmd /test
```

只测速、排序、显示最快前 6，不修改任何 DNS。适合先看看结果再决定。

### 第 3 步：完整配置（需管理员）

双击脚本或命令行运行：

```bat
Set-FastDNS.cmd
```

非管理员运行时脚本会自动请求提权。流程：`权限/VPN 检查 → 写入前 flushdns → 断网检测 → 全区域测速 → 排序取前 6 → 写入网卡 → 写入后 flushdns → 验证解析 → 显示当前 DNS`。

回退到路由器自动分配：

```bat
netsh interface ipv4 set dns name="<网卡名>" source=dhcp
```

### 第 4 步：部署到桌面（推荐）

把脚本放到一个稳定目录（如"文档"下的 scripts 目录），再建一个桌面快捷方式指向它，双击即可执行"测速 + 修改"一体化流程。可用 `windows-power-tools` 的 `make_shortcut.py` 生成 `.lnk`：

```bash
python make_shortcut.py \
  --name "一键优化DNS" \
  --target "<cmd.exe 绝对路径>" \
  --args '/c "<脚本绝对路径>"' \
  --workdir "<脚本所在目录>" \
  --desc "测速并配置最快公共DNS（请先关闭VPN）" \
  --verify
```

快捷方式指向 `cmd.exe /c 脚本路径`，而不是直接指向 `.cmd`（确保以正确的代码页和控制台环境运行）。

## 关键机制

- **测速**：`ping -n 3 -w 1000` 每个候选，取统计行最后一个 token 作为平均延迟；不同语言系统（中/英）的统计行格式都能解析。超时记为 9999，排序时排除。
- **排序取前 6**：全区域混排。国内节点延迟天然低，前 6 名通常是国内 DNS，国外节点很难入选——这是"混排"策略的预期表现，不是故障。若想给国外节点保留名额，可改为分组选取（国内前 4 + 国外前 2）。
- **写入前后 flushdns**：写入前清缓存让断网检测基于真实解析；写入后清缓存让新 DNS 立即生效、验证结果可信。
- **VPN 检测**：解析 `netsh interface show interface`，只认"已连接"且名称含 TAP/TUN/WireGuard/Clash/Tailscale 等关键词的网卡，忽略已断开的 TAP 残留和普通虚拟网卡。
- **编码**：脚本为 GBK/ANSI 编码（Windows 中文 cmd 默认代码页 936）。编辑后须保持 GBK 保存，否则中文输出乱码。

## 环境注意

- 脚本依赖 `netsh`、`ping`、`ipconfig`、`findstr`、`sort`，均为 Windows 自带。
- 修改 DNS 需要管理员权限；测试模式（`/test`）不需要。
- 部分组件的 DNS Client 服务被禁用时 `flushdns` 会失败，可忽略（不影响写入）。
- 运营商"全国通用"DNS 地址多来自第三方汇编、跨省可能绕路，脚本靠实测延迟自然淘汰；有官方来源的云厂商 DNS 更可靠。候选清单与来源见 `references/public-dns-list.md`。

## Resources

### scripts/

- `Set-FastDNS.cmd` — 自包含主脚本：网卡自动检测、VPN 检测、全区域混排测速取前 6、写入前后 flushdns、验证与回退提示。

### references/

- `vpn-impact.md` — VPN 对 DNS 测速与配置的影响：全局 / 分流 / 纯系统代理三种模式的差异，以及为什么必须先关 VPN。
- `public-dns-list.md` — 五大区域公共 DNS 候选清单、运营方、来源与可靠性说明，以及选取策略的取舍。

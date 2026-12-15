# Charlie-Skills

Charlie Skills List

CodeBuddy Skills 集合 · A collection of CodeBuddy skills.

## Skills

| Skill | 语言 / Language | 说明 / Description |
|---|---|---|
| [dotnet-desktop-delivery](dotnet-desktop-delivery/) | 中文 / English | .NET 桌面应用交付实践：双脚本、Inno Setup + MSIX 打包、测试分层与本地化；[中文](dotnet-desktop-delivery/references/workflow.zh-CN.md) / [English](dotnet-desktop-delivery/references/workflow.en.md) |
| [git-proxy](git-proxy/) | 简体中文 | git 网络操作前的连通性探测：先测直连，不通则依次尝试 v2rayN / Clash 本地代理，用真正能通的代理（附带只读探测脚本，不改动 git 配置） |
| [git-safe-directory](git-safe-directory/) | 简体中文 | 修复 `detected dubious ownership in repository`：区分本地目录所有权问题与账号/网络问题，用 `safe.directory` 信任仓库并验证，附撤销与安全边界说明 |
| [windows-remote-desktop](windows-remote-desktop/) | 简体中文 | 启用 Windows 远程桌面（RDP）：按「诊断四项 → 修复四步 → 验证」打通连接；防火墙按内部英文名 `RemoteDesktop-*` 通配放行（兼容中英文系统）、主动启用 NLA，并给出强密码、限制来源等加固建议 |
| [multi-agent-development](multi-agent-development/) | 中文 / English | AI 多 Agent 自主开发：Lead 统筹、动态 0–5 名工程师、独立审查、任务持久化与安全合并；[中文](multi-agent-development/references/workflow.zh-CN.md) / [English](multi-agent-development/references/workflow.en.md) |
| [windows-troubleshooting](windows-troubleshooting/) | 简体中文 | Windows 系统问题知识库：按「症状 → 机制 → 配置 → 修复」排查 Explorer 外壳问题；已收录[快捷方式图标左下角黑块](windows-troubleshooting/references/shortcut-icon-black-square.md)（主题软件改写 Shell Icons\29 导致） |
| [this-pc-third-party-icons](this-pc-third-party-icons/) | 简体中文 | 移除/恢复「此电脑」里被第三方软件注入的图标（百度网盘等），含只读枚举、备份后删除、生成恢复 .reg；实测 GUID 见 [known-guids.md](this-pc-third-party-icons/references/known-guids.md) |
| [windows-power-tools](windows-power-tools/) | 简体中文 | Windows 电源小工具库：睡眠(S3)/休眠(S4)脚本、通用 COM 桌面快捷方式生成器、纯标准库电源图标生成器；状态差异与常见坑见 [power-states.md](windows-power-tools/references/power-states.md) |
| [fast-dns-config](fast-dns-config/) | 简体中文 | 公共 DNS 自动测速与配置：全区域候选池混排测速取最快前 6、写入前后 flushdns、VPN 检测与网卡自动检测；VPN 影响见 [vpn-impact.md](fast-dns-config/references/vpn-impact.md)，候选清单与来源见 [public-dns-list.md](fast-dns-config/references/public-dns-list.md) |

## 安装 / Install

将任一 skill 目录复制到 `~/.codebuddy/skills/`（或项目 `.codebuddy/skills/`）即可使用。

Copy any skill folder into `~/.codebuddy/skills/` (or your project's `.codebuddy/skills/`) to use it.

---
name: git-safe-directory
description: Diagnose and fix Git's "detected dubious ownership in repository" / "fatal: dubious ownership" error by trusting a repository directory with safe.directory. 当用户说 git 提示没权限、git status/pull/push 报 dubious ownership 或 detected dubious ownership 时，用本技能区分本地所有权问题与账号/网络问题并修复。
---

# Git 仓库所有权不受信任 / Git Dubious Ownership

任何 git 命令（连 `git status` 都算）报下面这种错误时，用本技能：

```
fatal: detected dubious ownership in repository at '<repo-path>'
'<repo-path>' is owned by:
	(some-owner) (S-1-5-21-...)
but the current user is:
	MACHINE\User (S-1-5-21-...)
To add an exception for this directory, call:
	git config --global --add safe.directory <repo-path>
```

## 先看懂：这是本地所有权问题，不是账号没权限

用户常描述成「git 没权限」「要我登录账号」，但这段报错说的是**目录归属与当前用户不一致**：仓库目录的所有者 SID 和当前进程用户的 SID 不同，Git 为了防御恶意仓库而拒绝操作。常见成因：

- 仓库从另一台机器 / 另一个 Windows 用户复制或恢复过来
- 用管理员身份运行终端，仓库却是标准用户创建的（或相反）
- 目录来自共享盘、备份、外接盘，ACL 归属未重置
- Git for Windows 2.35.2+ 启用了 `safe.directory` 校验，旧版不拦

**关键判别**：如果连本地 `git status`、`git log` 都被拦，问题一定在本地所有权，先解决它，再去查网络或凭据；不要去改账号密码、不要重新 clone。

## 诊断步骤

1. 确认报错文本里 `is owned by` 与 `the current user` 两行的 SID 确实不同。若相同，则不是本问题，转去查其他原因。
2. 查看当前受信任列表，避免重复添加：

```sh
git config --global --get-all safe.directory
```

3. 判断这个仓库是不是自己的、可信任的。**只给自己拥有且信任的仓库加白名单**；对来历不明的仓库加信任等于放弃 Git 的这道防护。

## 修复

把仓库根目录加入全局受信任列表。`<repo-path>` 用仓库根目录（含 `.git` 的那一层），不是随便某个子目录：

```sh
git config --global --add safe.directory <repo-path>
```

Windows 上的写法要点：

- 路径用**正斜杠**（如 `C:/src/MyProject`）或转义反斜杠，正斜杠最省事
- 路径含空格时必须整体加引号
- 该配置写在用户级 `.gitconfig`（`git config --global`），对该用户所有仓库生效；若只想影响当前仓库，把 `--global` 去掉在该仓库内执行（写入 `.git/config`，注意此文件不会被提交）

```sh
# 含空格路径示例
git config --global --add safe.directory "C:/work/My Project"
```

## 验证

1. `git status`、`git log --oneline -3` 能正常输出，说明所有权拦截已解除。
2. 若还要确认远端可达（这不是本问题的必要条件），再跑 `git ls-remote --heads <remote>`。若这一步才失败，属于**网络/代理问题**，转 `git-proxy` skill 处理，不要回头折腾 safe.directory。

## 撤销

不再信任某个路径时移除，支持多次添加的同路径全部清掉：

```sh
git config --global --unset safe.directory <repo-path>       # 只删一条
git config --global --unset-all safe.directory <repo-path>   # 删该路径的全部条目
```

查看最终结果：`git config --global --get-all safe.directory`。

## 常见误区

| 误区 | 正确做法 |
| --- | --- |
| 以为是账号没权限，反复登录 / 重置密码 | 先看报错是否 `dubious ownership`；是则改 `safe.directory` |
| 重新 clone 一份到别处 | 不需要；clone 到新路径可能再次触发同样校验 |
| 直接删掉 `.git` 重建 | 会丢失历史和未推送提交，绝对不要 |
| 用 `safe.directory '*'` 一把梭 | 只加具体路径；`*` 会信任所有仓库，抵消这道安全防御 |
| 加完白名单后 `ls-remote` 仍失败就继续加路径 | 那是网络问题，转 `git-proxy`，与所有权无关 |

## 与安全边界的关系

- 只对自己创建或明确信任的目录执行 `--add`。仓库里的脚本、hooks 在克隆/ checkout 时可能被执行，`safe.directory` 的存在就是为了防止不受信任目录被当作自己的仓库操作。
- 若某个仓库来路不明，正确做法是把它移到受控目录并核实内容，而不是直接加信任。

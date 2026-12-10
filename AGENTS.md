# 仓库协作规则（硬性要求）

## 提交与推送 —— 硬性要求，无例外

**对本仓库的任何一次修改，都必须在同一轮工作中完成 commit 并 push 到 origin。禁止把"待提交/待推送"留给用户提醒或留到下一轮。**

流程（修改完成后立即执行）：

```bash
git add -A
git commit -m "<具体说明本次改动>"
git push origin <当前分支>
```

要求：

1. 提交信息必须具体说明改了什么，禁止 `update` / `fix` 之类的空泛描述。
2. push 失败（网络、代理、冲突）必须当场排查并重试直到成功，不允许以"稍后推送"结束工作。
3. 网络不通时按 `git-proxy` skill 的探测顺序处理：先测直连，不通再依次尝试 v2rayN（127.0.0.1:10808）/ Clash 本地代理，用真正能通的那个。
4. 不要跳过 hooks（禁止 `--no-verify`），不要在未经用户明确要求时 `amend` / `reset` / `force push`。
5. 提交范围包含本仓库根目录下的规则文件、README、各 skill 目录及其脚本/参考文档。

## Skill 改动约定

- 新增 skill 时，必须同步在根目录 `README.md` 的 Skills 表中登记。
- 脚本类资源实测可运行后再提交；若受执行策略限制，用进程级放行，不改系统设置。
- Windows 上的 PowerShell 脚本必须保存为 **UTF-8 with BOM**，否则 PowerShell 5.1 会把中文按 GBK 解码导致语法错误。
- 改动现有 skill 时保留其文档结构与语言风格；新增问题按该 skill 的约定写入 `references/` 并在入口文件登记路由。

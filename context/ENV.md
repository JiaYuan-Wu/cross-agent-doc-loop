# ENV — 环境配置与高频命令速查

> 供所有 Agent 直接复用，禁止猜路径或重复试探环境。

## 1. 基本环境信息
- **仓库根目录**：`<本仓库根目录>`（克隆到任意目录后，以下命令均在仓库根目录执行）
- **默认主分支**：`main`（`core.hooksPath = .ai/hooks`）
- **PowerShell 约束**：本机策略禁止直接运行 `.ps1`，统一使用 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...`

## 2. 调度引擎常用命令（在仓库根目录执行）
```powershell
# 查看帮助
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 help

# 一键环境体检（9 项：钩子/换行/BOM/忽略规则/上下文/入口/调研区/技能库/版本号与主干一致）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor

# 刷新全局看板 docs/STATE.md
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync

# 派发所有 READY 任务到独立 Worktree 沙盒
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 dispatch

# 硬校验并合并归档指定任务（如 T01）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 collect T01

# 主会话直接提交到 main 后收尾：自动补写 CURRENT.md 版本号并打新 tag
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 tag

# 卸载映射并销毁指定任务沙盒与分支
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 drop T01

# 垃圾回收预览（只列清单，不删任何文件）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 gc

# 立即回收超期日志/旧备份/孤儿沙盒/已合并分支/构建缓存
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 gc -Apply
```

## 2.1 调研证据采集（写 `docs/03_RESEARCH.md` 前先跑）
```powershell
# 一次拉全候选仓库的 Star / License / 最近提交 / 归档状态，输出可粘贴的横排对比表
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 owner/repo owner/repo2 owner/repo3
```

采集策略：先绕过系统代理直连，失败再回退系统代理。本机若配置了 `HTTP_PROXY`，脚本也能正常取数。

流程入口：`.ai/skills/INDEX.md`（S1 grillme → S2 research-open-source → S3 freezing-spec → S4 writing-task-cards → S5 verification-before-done，S0 diagnosing-flow 横切）。

## 3. Worktree 自动环境配置（`orchestrate.ps1` 顶部可调）
- **零拷贝映射依赖目录（`$SharedDepDirs`）**：`node_modules`、`.venv`、`venv`
- **自动复制测试环境文件（`$CopyEnvFiles`）**：`.env.test`、`.env.example`（严禁加入生产密钥 `.env`）
- **合并前主干冒烟命令（`$SmokeTestCmd`）**：按项目技术栈填写（如 `pytest` / `npm test`）
- **无头子会话命令（`$HeadlessAgentCmd`）**：留空表示只建沙盒并打印一键口令
- **停滞告警阈值（`$StallMinutes`）**：`10` 分钟

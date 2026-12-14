# ENV — 环境配置与高频命令速查

> 供所有 Agent 直接复用，禁止猜路径或重复试探环境。

## 1. 基本环境信息
- **仓库根目录**：`F:\codex-workspace\project-demo`
- **默认主分支**：`main`（`core.hooksPath = .ai/hooks`）
- **PowerShell 约束**：本机策略禁止直接运行 `.ps1`，统一使用 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...`

## 2. 调度引擎常用命令（在仓库根目录执行）
```powershell
# 查看帮助
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 help

# 一键环境体检（钩子/换行/BOM/忽略规则/上下文/入口）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor

# 刷新全局看板 docs/STATE.md
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync

# 派发所有 READY 任务到独立 Worktree 沙盒
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 dispatch

# 硬校验并合并归档指定任务（如 T01）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 collect T01

# 卸载映射并销毁指定任务沙盒与分支
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 drop T01

# 垃圾回收预览（只列清单，不删任何文件）
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 gc

# 立即回收超期日志/旧备份/孤儿沙盒/已合并分支/构建缓存
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 gc -Apply
```

## 3. Worktree 自动环境配置（`orchestrate.ps1` 顶部可调）
- **零拷贝映射依赖目录（`$SharedDepDirs`）**：`node_modules`、`.venv`、`venv`
- **自动复制测试环境文件（`$CopyEnvFiles`）**：`.env.test`、`.env.example`（严禁加入生产密钥 `.env`）
- **合并前主干冒烟命令（`$SmokeTestCmd`）**：当前为空（引入业务测试框架后配置）
- **无头子会话命令（`$HeadlessAgentCmd`）**：当前为空（人工/手动将打印的一键口令发给子会话）
- **停滞告警阈值（`$StallMinutes`）**：`10` 分钟

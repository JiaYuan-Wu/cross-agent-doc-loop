# 项目说明

本仓库采用 `cross-agent-doc-loop` 研发骨架：跨 Agent 文档总线（`docs/`）、实时交接上下文（`context/`）、流程技能库（`.ai/skills/`）与调度引擎 `.ai/scripts/orchestrate.ps1`。请在本文件补充项目定位、3 步快速上手与已知限制。

## 3 步快速上手

**第 1 步：运行 9 项体检**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor
```

**第 2 步：刷新本地看板**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync
```

**第 3 步：按流程接入需求**

阅读 `AGENTS.md` 与 `docs/小白操作手册.md`，再按 `.ai/skills/INDEX.md` 的 S1 到 S5 流程开始首个需求。

## 已实现的功能

> 以下内容由 `collect` 从 `docs/user-docs/*.md` 自动汇总，请勿手改标记区块内的文字。用户可见改动由任务写各自的功能分片，任务卡 `user_doc` 字段填分片路径。

<!-- AUTO-USER-DOCS-README-START -->
（暂无用户功能）
<!-- AUTO-USER-DOCS-README-END -->

## 已知限制

- 业务功能尚待首个需求接入。

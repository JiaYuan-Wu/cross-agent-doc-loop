# CURRENT — 项目实时交接与热状态（跨 Agent 唯一入口）

> 本文件纳入 Git 版本控制，**严格控制在 100 行以内**。任何 Agent 开始开发前必须先读本文件，结束主会话或归档任务时必须同步更新。

- **最后更新**：2026-11-27
- **当前分支**：`main`
- **所处阶段**：阶段 0 完成（V3 文档总线 + 跨 Agent 上下文闭环 + 全面精修加固已就绪）

## 1. 当前结论与已实现状态
- 已建成精简版 `AGENTS.md`（按需拆出 `docs/WORKFLOW_REF.md`，远离 24 KB 规则截断线）与国内外主流多端入口指针（Codex、`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`opencode.json`、`.cursor/rules/`、`.trae/rules/`、`.lingma/rules/`、`.comate/rules/`、`.dsh/rules/`）。
- 已建成跨 Agent 上下文 `context/`、`pre-commit` 防直推/软提醒门禁，以及含 `doctor` 体检、`MAP-TABLE` 锚点插表和归档防篡改保护的 `orchestrate.ps1`。
- 已配置全局可复用 Skill `cross-agent-doc-loop`。

## 2. 当前存在的问题与待办
- **业务需求尚未启动**：`docs/01_INTENT.md` 与 `docs/02_SPEC.md` 仍为待填写骨架，`docs/tasks/` 当前无活跃任务。
- **历史待确认小项**：早期记录提到「4 处细节疏漏」但仅列出 3 处，若后续有第 4 处补充需再跟进。

## 3. 需要用户提供 / 决策什么
- 请提出你希望开发的**第一个业务需求或功能目标**，主会话将通过 3～4 个选择题（GrillMe）帮你敲定需求边界。

## 4. 下一步要做什么
1. **主会话启动例行**：运行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync`（新环境可加跑 `doctor`）。
2. **需求启动（阶段 1）**：主会话对用户发起 `GrillMe` 深度拷问，确认后写入 `docs/01_INTENT.md`。
3. **契约与派发（阶段 2）**：完成开源调研并冻结 `docs/02_SPEC.md` → 拆解 `docs/tasks/T01-*.md` → 提交 `main` 后执行 `dispatch`。

## 5. 当前进度总览
- **研发框架、跨 Agent 闭环与 Skill 打包**：`100%`（已完成并通过隔离验证）
- **业务功能开发**：`0%`（等待首个需求启动；全流程总进度以正式拆解后的任务卡归档比例为准）

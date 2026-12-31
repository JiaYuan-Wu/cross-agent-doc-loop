# CURRENT — 项目实时交接与热状态（跨 Agent 唯一入口）

> 本文件纳入 Git 版本控制，**严格控制在 100 行以内**。任何 Agent 开始开发前必须先读本文件，结束主会话或归档任务时必须同步更新。
> **上下文压缩或重启后的恢复入口**：本文件 + `context/SESSION_LOG.md` 最近 2 条 + 当前任务卡 `HANDOVER`；规则有分歧查 `context/DECISIONS.md`，命中阶段重读对应 `.ai/skills/*/SKILL.md` 全文。磁盘文档是唯一事实来源，禁止仅凭摘要动手。

- **最后更新**：{{DATE}}
- **当前分支**：`main`
- **当前版本 tag**：`v1.0.0`（首次 `tag` 后由脚本自动改写；版本号只认 main 主干，每次改动落 main 都必须递增）
- **所处阶段**：阶段 0 完成（研发基础设施 + 跨 Agent 上下文闭环 + 流程技能库已就绪，等待首个业务需求）

## 1. 当前结论与已实现状态
- 已完成 **V3 文档状态总线 + 多 Worktree 并发隔离 + 六道硬门禁** 骨架初始化（`AGENTS.md`、`.ai/scripts/orchestrate.ps1`、`.ai/hooks/pre-commit`）。
- 已建立 **跨 Agent 上下文体系 (`context/`)** 与多工具入口指针（`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`.cursor/rules/00-context.mdc`），以及 **5 段式大白话输出规范**。
- 已建立 **流程技能库 `.ai/skills/`**：6 个技能按 S1 到 S5 接力（`grillme` → `research-open-source` → `freezing-spec` → `writing-task-cards` → `verification-before-done`），`diagnosing-flow` 作 S0 横切诊断。
- 已建立 **开源调研冻结区 `docs/03_RESEARCH.md`**：`RC-00` 记录工程脚本运行基线；非业务能力必须先落 `RC-xx` 才能拆卡。
- 已建立 **用户文档分片与自动汇总**：用户可见改动写 `docs/user-docs/<slug>.md` 分片并在任务卡 `user_doc` 填该路径，`collect` 合并时自动汇总到 `README.md` 与 `docs/小白操作手册.md` 的自动标记区块；两份共享文档禁止写进任务白名单，避免并行任务白名单重叠。
- `doctor` 9 项体检已就绪（含调研冻结区、技能库一致性与 `CURRENT.md` 版本号同主干 tag 一致校验）。
- **并行校验与分支清理**已就绪：`dispatch` 派发前输出 `[PARALLEL]`/`[SERIAL]` 并行校验与重叠原因；`collect`、`drop` 合并或销毁后清理沙盒、本地分支、远端同名分支并刷新 worktree 元数据；`init-project.ps1` 自动做老项目偏离自检并输出 loop 闭环指引。
- **本地垃圾自动回收**已就绪：`sync` 每次巡检结束按 7 天保留期清理超期日志、旧备份、孤儿沙盒、已合并分支、被忽略的构建缓存/临时文件，以及根目录旧测试产物、旧构建产物（`dist-*`、`build-*`）、旧安装包目录（`release-v*`）与配置后的系统临时区旧目录；当前构建与最新安装包始终保留；`gc` 可随时预览，`gc -Apply` 立即执行。

## 2. 当前存在的问题与待办
- **业务需求尚未启动**：`docs/01_INTENT.md` 与 `docs/02_SPEC.md` 仍为待填写骨架，`docs/tasks/` 当前无活跃任务。
- **真实业务全流程未跑**：`dispatch` 到 `collect` 的门禁链路已用临时任务卡验证，尚未用真实业务任务端到端跑通。

## 3. 需要用户提供 / 决策什么
- 请提出你希望开发的**第一个业务需求或功能目标**，主会话将通过 3～4 个选择题（GrillMe）帮你敲定需求边界。

## 4. 下一步要做什么
1. **主会话启动例行**：运行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync`。
2. **读技能再动手**：按 `.ai/skills/INDEX.md` 的 S1 到 S5 顺序执行，前一步产物写入文档后才进下一步。
3. **需求启动**：`grillme` 敲定 `docs/01_INTENT.md` → `research-open-source` 冻结 `docs/03_RESEARCH.md` 的 `RC-xx` → `freezing-spec` 冻结 `docs/02_SPEC.md` → `writing-task-cards` 拆 `docs/tasks/T01-*.md`（带 `research_id`）→ 提交 `main` 后执行 `dispatch`。

## 5. 当前进度总览
- **研发框架与跨 Agent 闭环**：`100%`（已就绪）
- **流程技能库与调研门禁**：`100%`（6 技能接力 + 9 项体检 + 调研与契约结构校验）
- **垃圾回收与磁盘治理**：`100%`（`gc` 预览/执行 + `sync` 自动回收 + 活跃资源保护 + 旧构建/旧安装包/旧临时目录/根目录测试产物回收，当前构建与最新安装包始终保留）
- **业务功能开发**：`0%`（等待首个需求启动；全流程总进度以正式拆解后的任务卡归档比例为准）

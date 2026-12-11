# CURRENT — 项目实时交接与热状态（跨 Agent 唯一入口）

> 本文件纳入 Git 版本控制，**严格控制在 100 行以内**。任何 Agent 开始开发前必须先读本文件，结束主会话或归档任务时必须同步更新。

- **最后更新**：2026-12-11
- **当前分支**：`main`
- **当前版本 tag**：`v1.0.3`（版本号只认 main 主干，每次修复递增）
- **所处阶段**：阶段 0 完成；流程体系第三轮加固完毕，业务开发尚未启动

## 1. 当前结论与已实现状态
- 已建成精简版 `AGENTS.md`（按需拆出 `docs/WORKFLOW_REF.md`）与国内外主流多端入口指针。
- 已建成跨 Agent 上下文 `context/`、防直推 `pre-commit` 门禁，以及含 `doctor` 体检的 `orchestrate.ps1`。
- **新增流程技能库**：`.ai/skills/` 借鉴 `obra/superpowers` 的结构，用「目录 + `SKILL.md` + YAML `description` 触发条件 + `INDEX.md` 索引」实现按需加载，首批 4 个技能为 `research-open-source`、`grillme`、`writing-task-cards`、`verification-before-done`。
- **新增开源调研冻结区**：`docs/03_RESEARCH.md`，M / L 级需求必须先落 `RC-xx`（2 到 3 个候选的 8 维对比 + 取舍结论 + Plan B），已落 `RC-01` 框架选型。
- **宪法升级**：`AGENTS.md` 新增红线 7（非业务能力必须复用，禁止手搓）、第五节编码行为底线（先想再写 / 简洁第一 / 手术式改动 / 目标驱动）、第六节流程技能库；新需求启动流改为四步串行。
- **引擎硬门禁**：`dispatch` 校验任务卡 `research_id` 能在 `03_RESEARCH.md` 命中，否则整批 `BLOCKED` 并打印修复方式；`doctor` 扩为 7 项，新增调研冻结区体检。

## 2. 当前存在的问题与待办
- **并行拉起仍靠新建任务对话**：脚本负责建沙盒、分波、打印会话名，实际并行执行由主会话在当前智能体项目下为每个任务新建任务对话完成，未接无头 CLI 自动拉起。
- **未做真实任务端到端验证**：已用临时任务卡实测 `dispatch` 调研门禁的拦截与放行两条分支（拦截退出码 1、放行退出码 0，沙盒与分支已清理），尚未跑通真实业务的 dispatch→自动合并→collect 全流程。
- **两份使用文档尚未创建**：`README.md` 与 `docs/小白操作手册.md` 约定随开发同步产出，当前未建。
- **业务需求尚未启动**：`docs/01_INTENT.md`、`docs/02_SPEC.md` 仍为骨架，`docs/tasks/` 无活跃任务。

## 3. 需要用户提供 / 决策什么
- 暂无待决策项。下一个业务需求提出时，按四步启动流走：GrillMe 拷问 → 开源调研 → 契约冻结 → 拆卡派发。

## 4. 下一步要做什么
1. 开工例行：`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync`（新环境加跑 `doctor`）。
2. 新需求先读 `.ai/skills/INDEX.md`，按触发条件加载 `grillme` 与 `research-open-source`，动手前用大白话复述确认。
3. 调研结论写入 `docs/03_RESEARCH.md` → 冻结 `docs/02_SPEC.md` → 拆无重叠任务卡（带 `research_id`）→ 并行 `dispatch` → 验证后自动 `collect` 合并并递增版本 tag。

## 5. 当前进度总览
- **研发框架与跨 Agent 闭环**：`100%`（已就绪并通过隔离验证）
- **多会话并行规范**：`100%`（AGENTS.md 第四节 + 脚本三项机制）
- **流程技能库与按需加载层**：`100%`（4 个技能 + 索引 + 加载规则）
- **开源调研阶段与硬门禁**：`100%`（模板、RC-01、dispatch 门禁、doctor 第 7 项）
- **业务功能开发**：`0%`（等待首个需求启动）

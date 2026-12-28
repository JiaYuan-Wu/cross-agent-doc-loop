# PROJECT_MAP — 项目模块与接口地图

> 本文件由 `orchestrate.ps1 collect` 在每次任务归档时自动局部刷新，主控与子会话无需翻阅历史聊天即可掌握全项目模块与接口。
> 只记录稳定的模块路径、对外接口与关键约定，禁止粘贴大段实现代码。模块登记表的任务号列会自动链接到 `docs/archive/<YYYY-MM>/` 下的归档任务卡。

## 一、目录总览

| 路径 | 职责 | 状态 |
| --- | --- | --- |
| `AGENTS.md` / 多端入口指针 | 全局工程宪法与多 Agent 统一入口（国际+国内主流：`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`opencode.json`、`.cursor/rules/`、`.trae/rules/`、`.lingma/rules/`、`.comate/rules/`、`.dsh/rules/`） | 已建立 |
| `context/` | 跨 Agent 实时上下文（`CURRENT.md`、`DECISIONS.md`、`SESSION_LOG.md`、`ENV.md`） | 已建立 |
| `.ai/scripts/orchestrate.ps1` | 调度、巡检、硬校验、归档、体检一体化引擎 | 已建立 |
| `.ai/skills/` | 流程技能库（按需加载层）：`INDEX.md` 索引 + 6 个 `SKILL.md`（`grillme`、`research-open-source`、`freezing-spec`、`writing-task-cards`、`verification-before-done`、`diagnosing-flow`），按 S1 到 S5 接力，S0 为横切诊断 | 已建立 |
| `.ai/scripts/research-probe.ps1` | 调研证据采集器，一次拉全候选仓库的 Star、License、最近提交与归档状态，输出可粘贴的横排对比表 | 已建立 |
| `.ai/hooks/pre-commit` | 防止向 `main` 直接提交业务代码与密钥文件 | 已建立 |
| `.ai/logs/` | 并发子会话运行日志与技能缺口记录，已加入 `.gitignore`；`sync` 自动回收超过 7 天的日志与备份，`skill-gap.log` 永久保留 | 自动维护 |
| `docs/03_RESEARCH.md` | 开源调研冻结区，M / L 级需求必须先落 `RC-xx` 课题（2 到 3 个候选对比 + 取舍结论）才能拆卡 | 已建立 |
| `docs/user-docs/` | 用户可见功能的任务专属文档分片，`collect` 自动汇总到 `README.md` 与 `docs/小白操作手册.md` 的自动标记区块 | 已建立 |
| `docs/` | 项目需求、契约、按需参考与任务流转总线（Docs BlackBoard） | 自动维护 |

## 二、模块与接口登记表

<!-- MAP-TABLE-START -->
| 归档日期 | 任务号 | 核心模块与交付文件 | 对外暴露接口 / 能力摘要 |
| :--- | :--- | :--- | :--- |
| - | - | （暂无业务模块，等待首个任务合并后自动追加） | - |
<!-- MAP-TABLE-END -->

## 三、关键约定

- 主分支 `main` 只存 `docs/`、`context/`、`.ai/`、`AGENTS.md`、`README.md` 与入口指针，业务代码必须走隔离 Worktree 分支经 `collect` 合并。
- `README.md` 与 `docs/小白操作手册.md` 是共享汇总文档，禁止写进任务白名单；用户可见改动写 `docs/user-docs/<slug>.md` 分片（任务卡 `user_doc` 填该路径），由 `collect` 自动汇总到两份文档的自动标记区块。
- 任务的白名单、校验命令以 `main` 上冻结的 `docs/tasks/Txx-*.md` 中 `TASK-CONFIG` JSON 为准。
- 非业务核心能力（工具类、协议、算法、集成）必须先调研并冻结 `RC-xx`，`dispatch` 会校验任务卡 `research_id` 能否在 `docs/03_RESEARCH.md` 命中。
- 交接状态以 `HANDOVER` JSON 为准，脚本直接反序列化，禁止破坏其 JSON 语法。
- 任务归档后，`collect` 在模块登记表追加一行并把任务号写成指向归档任务卡的相对链接；查历史回执可直接点击任务号，归档文件仍在 `docs/archive/<YYYY-MM>/`。

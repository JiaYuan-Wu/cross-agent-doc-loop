# PROJECT_MAP — 项目模块与接口地图

> 本文件由 `orchestrate.ps1 collect` 在每次任务归档时自动局部刷新，主控与子会话无需翻阅历史聊天即可掌握全项目模块与接口。
> 只记录稳定的模块路径、对外接口与关键约定，禁止粘贴大段实现代码。模块登记表的任务号列会自动链接到 `docs/archive/<YYYY-MM>/` 下的归档任务卡。

## 一、目录总览

| 路径 | 职责 | 状态 |
| --- | --- | --- |
| `README.md` | 仓库门面：项目定位、能力清单、3 步快速上手与已知限制 | 已建立 |
| `AGENTS.md` / 多端入口指针 | 全局工程宪法与多 Agent 统一入口（国际+国内主流：`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`opencode.json`、`.cursor/rules/`、`.trae/rules/`、`.lingma/rules/`、`.comate/rules/`、`.dsh/rules/`） | 已建立 |
| `context/` | 跨 Agent 实时上下文（`CURRENT.md`、`DECISIONS.md`、`SESSION_LOG.md`、`ENV.md`） | 已建立 |
| `.ai/scripts/orchestrate.ps1` | 调度、巡检、硬校验、归档、体检与过期开发测试文件清理一体化引擎；派发前做并行校验（`[PARALLEL]`/`[SERIAL]`），合并与销毁后清理沙盒、本地分支与远端同名分支并刷新 worktree 元数据；对修复任务校验复现命令与根因并写入项目地图，对文档/脚本超预算和单任务改动过大打印提醒 | 已建立 |
| `.ai/skills/` | 流程技能库（按需加载层）：`INDEX.md` 索引 + 6 个 `SKILL.md`（`grillme`、`research-open-source`、`freezing-spec`、`writing-task-cards`、`verification-before-done`、`diagnosing-flow`），按 S1 到 S5 接力，S0 为横切诊断 | 已建立 |
| `.ai/scripts/research-probe.ps1` | 调研证据采集器，一次拉全候选仓库的 Star、License、最近提交与归档状态，输出可粘贴的横排对比表 | 已建立 |
| `.ai/hooks/pre-commit` | 防止向 `main` 直接提交业务代码与密钥文件 | 已建立 |
| `.ai/logs/` | 并发子会话运行日志与技能缺口记录，已加入 `.gitignore`；`sync` 自动回收超过 7 天的日志与备份，`skill-gap.log` 永久保留 | 自动维护 |
| `docs/03_RESEARCH.md` | 开源调研冻结区，M / L 级需求必须先落 `RC-xx` 课题（2 到 3 个候选对比 + 取舍结论）才能拆卡 | 已建立 |
| `docs/` | 项目需求、契约、按需参考与任务流转总线（Docs BlackBoard） | 自动维护 |
| `docs/references/` | 用户提供的 API 文档、字段说明、样例报文与外部链接等参考资料目录，`INDEX.md` 为唯一索引，主会话先落盘再进入需求流程，各阶段按需查阅 | 已建立 |
| `docs/user-docs/` | 用户文档分片目录：用户可见改动的任务各自写 `docs/user-docs/<slug>.md`，`collect` 合并时自动汇总进 `README.md` 与 `docs/小白操作手册.md` | 已建立 |
| `docs/小白操作手册.md` | 面向非编程用户的分步操作、整段可复制命令与常见报错处理（函数分步指南由自动汇总区块生成） | 已建立 |
| `docs/skills/cross-agent-doc-loop/` | `cross-agent-doc-loop` 技能包原件（`SKILL.md`、`references/`、`scripts/init-project.ps1`、`templates/`），可部署到任意新老项目 | 已建立 |

## 二、模块与接口登记表

<!-- MAP-TABLE-START -->
| 归档日期 | 任务号 | 核心模块与交付文件 | 对外暴露接口 / 能力摘要 |
| :--- | :--- | :--- | :--- |
| - | - | （暂无业务模块，等待首个任务合并后自动追加） | - |
<!-- MAP-TABLE-END -->

## 三、关键约定

- 主分支 `main` 只存 `docs/`、`context/`、`.ai/`、`AGENTS.md` 与入口指针，业务代码必须走隔离 Worktree 分支经 `collect` 合并。
- 任务的白名单、校验命令以 `main` 上冻结的 `docs/tasks/Txx-*.md` 中 `TASK-CONFIG` JSON 为准。
- 非业务核心能力（工具类、协议、算法、集成）必须先调研并冻结 `RC-xx`，`dispatch` 会校验任务卡 `research_id` 能否在 `docs/03_RESEARCH.md` 命中。
- 交接状态以 `HANDOVER` JSON 为准，脚本直接反序列化，禁止破坏其 JSON 语法。
- `README.md` 与 `docs/小白操作手册.md` 是共享汇总文档，禁止写进任何任务 `whitelist`，两张用户文档由 `collect` 依据分片自动汇总写入。
- 用户可见改动的任务必须写自己的功能分片 `docs/user-docs/<slug>.md`（文件名仅小写字母、数字、连字符），并在任务卡 `TASK-CONFIG` 填写 `"user_doc": "docs/user-docs/<slug>.md"`；纯内部改动填 `"N/A"`。
- 禁止手改两份共享文档中的 `AUTO-USER-DOCS-*` 标记区块；需要修改内容就改对应分片，再交由 `collect` 汇总。
- 用户给出的 API 文档、字段说明、样例报文与外部链接统一存 `docs/references/` 并在 `INDEX.md` 登记，禁止只留在聊天记录；涉及外部接口时先查索引再读对应资料原文，缺资料设 `BLOCKED`，禁止猜接口。
- 修 Bug 先按报错原文与栈顶行号查本文件定位文件，再在小范围搜索与复现；`fix/*` 任务必须在 `HANDOVER` 填写 `repro_cmd` 与 `root_cause`，归档后根因写入本文件摘要列与 `context/SESSION_LOG.md`。
- 轻量化约定：依赖按「原生能力 > 标准库 > 小型专用库 > 重型框架」选择，新依赖写明安装体积与传递依赖；修 Bug 默认不新增依赖；体量 `[WARN]` 与 `[BUDGET]` 只提醒不阻断。
- 任务归档后，`collect` 在模块登记表追加一行并把任务号写成指向归档任务卡的相对链接；查历史回执可直接点击任务号，归档文件仍在 `docs/archive/<YYYY-MM>/`，文件名含空格或括号时自动做 URL 编码。

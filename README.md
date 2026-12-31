# cross-agent-doc-loop

面向多 AI 编程助手的跨 Agent 文档总线与并行研发框架。核心思路：把项目状态、架构决策、任务契约和阶段技能全部落到受 Git 管理的磁盘文档，任何 Agent 接手时先读磁盘事实，不依赖聊天记录或某个工具的私有记忆。

本仓库同时包含两部分：

- 一套已就绪的项目骨架：根目录的 `AGENTS.md`、`context/`、`docs/`、`.ai/` 与各编辑器入口指针。
- 可复用的 `cross-agent-doc-loop` 技能包：完整副本位于 [`docs/skills/cross-agent-doc-loop/`](docs/skills/cross-agent-doc-loop/)，可用一个脚本把同一套骨架部署到任意新老项目。

当前版本：`v1.0.25`（项目骨架），技能包版本：`v1.15.1`。

## 已具备的能力

| 能力 | 入口 | 说明 |
| :--- | :--- | :--- |
| 项目宪法与多端入口 | `AGENTS.md`、`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`.cursor/rules/` 等 | 同一套规则可被不同 AI 编码工具读取 |
| 跨 Agent 热状态 | `context/CURRENT.md`、`context/DECISIONS.md`、`context/SESSION_LOG.md`、`context/ENV.md` | 上下文压缩或换会话后按固定顺序恢复事实 |
| 流程技能接力 | `.ai/skills/INDEX.md` 与 6 个 `SKILL.md` | S1 需求拷问 → S2 开源调研 → S3 契约冻结 → S4 拆任务卡 → S5 完成前核验（含 TDD 最小循环与两阶段审查），S0 为故障诊断与系统化调试；修 bug 先按报错与项目地图缩小到文件与函数，再复现与修复 |
| 调度引擎与硬门禁 | `.ai/scripts/orchestrate.ps1` | `sync`、`doctor`、`dispatch`、`collect`、`tag`、`drop`、`gc` 与 `help` 八个命令 |
| 合并后分支清理与派发并行校验 | `collect`、`drop`、`dispatch` | `collect` 合并后与 `drop` 销毁后统一清理沙盒目录、本地任务分支、已推送的远端同名分支并执行 `git worktree prune`，输出 `[CLEAN]`/`[WARN]`；`dispatch` 派发前输出 `[PARALLEL]` 可并行数量与波次，或 `[SERIAL]` 逐波列出重叠文件与拆分建议；分支存在但缺沙盒直接 `BLOCKED` 并提示先 `drop`；沙盒已存在提示复用 |
| 审查门禁与规模分级 | 任务卡 `review_required` 字段 | 跨文件接口、公共命令、数据结构、并发与删除逻辑填 `true`，`collect` 校验 `HANDOVER` 的 `review_spec`、`review_quality` 为 `PASS` 且 `review_notes` 按四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）书写，缺四要素标签打印 `[WARN]` 不阻断，被拒发现连理由传给下一轮审查；L/M、S、XS 三级分流，小改动走轻流程 |
| 定位提速与轻量化 | `fix/*` 的 `repro_cmd`、`root_cause` 与体量预算 | 修复任务必须填写复现命令与一句话根因，`collect` 门禁 2.6 硬校验，根因归档写入 `docs/PROJECT_MAP.md` 与 `context/SESSION_LOG.md` 供检索；依赖按「原生能力 > 标准库 > 小型库 > 重型框架」选择并登记体积与传递依赖；`doctor` 对 `AGENTS.md`、技能与脚本超预算打印 `[WARN]`，`collect` 对单任务改动超过 8 文件或约 400 行打印 `[BUDGET]`，均不阻断；多端入口指针未同时指向 `AGENTS.md` 与 `context/CURRENT.md` 时额外输出 `[WARN]`（不参与 9 项判定）；有意简化处在代码里写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释，收尾复盘用 `git grep -n "SHORTCUT:"` 登记到 `docs/04_REVIEW.md` 技术债台账 |
| 项目地图归档链接 | `docs/PROJECT_MAP.md` 任务号列 | `collect` 归档任务卡时在模块登记表追加一行，任务号自动生成指向 `docs/archive/<YYYY-MM>/` 归档任务卡的相对链接，点开即可查看 `HANDOVER` 回执与根因；路径分段自动 URL 编码，归档文件缺失时退回纯文本任务号 |
| 防直推钩子 | `.ai/hooks/pre-commit` | 拦截向 `main` 直接提交业务代码与密钥文件 |
| 开源调研采集 | `.ai/scripts/research-probe.ps1` | 一次拉取多个候选仓库的 Star、License、最近提交与归档状态，输出对比表 |
| 9 项环境体检 | `orchestrate.ps1 doctor` | 检查钩子、换行、脚本编码、忽略规则、上下文（含 `SESSION_LOG.md` 超长与文档/脚本超体量预算的 `[WARN]`）、入口与参考索引及用户文档汇总、调研区、技能库索引版本与 `next` 指向、`CURRENT.md` 与 `README.md` 版本号一致性；发现可回收残留时额外输出 `[WARN]` 与清理命令 |
| 冗余文件清理 | `orchestrate.ps1 gc` 与自动触发 | 回收超过 7 天的日志/备份、孤儿与废弃沙盒、已合并且已归档分支、被 `.gitignore` 忽略且超期的缓存/测试报告/临时目录与临时文件（`dist`、`build`、`coverage`、`htmlcov`、`test-results`、`playwright-report`、`.cache`、`tmp`、`temp`、`*.tmp`、`*.bak`、`*.orig`、`*.log` 等），以及旧构建产物（默认根目录 `dist-*`、`build-*`，可配 `$GcLegacyBuildPatterns` 与保留路径 `$GcKeepBuildPaths`）、旧安装包目录（默认 `release-v*`，始终保留最高版本与 `package.json` 的 `build.directories.output`）、仓库根目录被忽略的旧测试产物（`$GcRootTestFilePatterns`）、配置后的系统临时区旧目录与本仓库注册的干净旧 worktree（`$GcTempWorkspaceDir`，含 `.git` 的其他仓库目录与脏沙盒保留）；`sync`、`dispatch` 与 `collect` 收尾自动执行，`gc` 可先预览后 `-Apply`，删除目录前拒绝穿过目录联接与符号链接 |
| 外部参考资料落盘 | `docs/references/` 与 `docs/references/INDEX.md` | 用户给的 API 文档、字段说明、样例报文与外部链接统一存进 `docs/references/`，一份资料一个文件并在 `INDEX.md` 登记来源与日期；主会话先落盘再进入需求流程，各阶段按需查阅，子会话缺资料设 `BLOCKED`，禁止猜接口 |
| 用户文档分片与自动汇总 | `docs/user-docs/` 与两份共享文档的自动标记区块 | 用户可见改动写任务专属分片，任务卡 `user_doc` 填分片路径；`collect` 合并时自动汇总到 `README.md` 与 `docs/小白操作手册.md` 并同提交落 `main`，共享文档不写进白名单，并行任务不再互相冲突 |
| 技能模板与初始化脚本 | `docs/skills/cross-agent-doc-loop/` | 新项目运行 `init-project.ps1` 即得到同样的 41 个文件骨架（含 `README.md`、`docs/小白操作手册.md`、`docs/04_REVIEW.md`、`docs/references/INDEX.md` 与 `docs/user-docs/` 分片目录）；存量项目加 `-UpgradeRules` 可先备份旧规则到 `.ai/logs/backup-*` 再升级 `AGENTS.md`、入口指针、`.ai/` 与 `docs/WORKFLOW_REF.md` 等流程约束文件，业务文档与 `context/` 保持不动；初始化时还会做老项目 loop 规范偏离自检（旧 `AGENTS.md` 或入口指针未含本流程规则、`main` 历史直接提交业务文件、非规范分支与残留任务分支、`core.hooksPath` 被替换、旧规则文件残留、初始化前未提交改动）并打印按 loop 规范开发的 4 步固定闭环 |

## 3 步快速上手

在 Windows 的 PowerShell 窗口执行（需已安装 Git 与 PowerShell 5.1 及以上版本）。

**第 1 步：克隆仓库并进入项目目录**

```powershell
git clone https://github.com/JiaYuan-Wu/cross-agent-doc-loop.git
cd cross-agent-doc-loop
```

**第 2 步：运行 9 项体检并生成本地看板**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync
```

`doctor` 9 项全部 `[PASS]` 即环境完好；`sync` 会生成本地看板 `docs/STATE.md`，该文件已被 `.gitignore` 忽略，不会提交。

**第 3 步：用内置技能包给另一个项目部署同一套骨架**

新项目或空目录：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\docs\skills\cross-agent-doc-loop\scripts\init-project.ps1 -TargetDir "D:\my-project"
```

已有项目升级到最新流程规则：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\docs\skills\cross-agent-doc-loop\scripts\init-project.ps1 -TargetDir "D:\my-project" -UpgradeRules
```

把 `D:\my-project` 换成你的项目绝对路径。目录不存在会自动创建；默认模式只补齐缺失文件，已有规则文件不改动；`-UpgradeRules` 只覆盖 `AGENTS.md`、入口指针、`.ai/` 下脚本/钩子/技能库与 `docs/WORKFLOW_REF.md` 等流程约束文件，覆盖前先备份到 `.ai/logs/backup-*`，业务文档与 `context/` 保留；`-Force` 为全量重置，覆盖 `context/` 或 `docs/` 前自动备份。

## 已实现的功能

> 以下内容由 `collect` 从 `docs/user-docs/*.md` 自动汇总，请勿手改标记区块内的文字。用户可见改动由任务写各自的功能分片，任务卡 `user_doc` 字段填分片路径。

<!-- AUTO-USER-DOCS-README-START -->
（暂无用户功能）
<!-- AUTO-USER-DOCS-README-END -->

## 仓库结构

| 路径 | 作用 |
| :--- | :--- |
| `AGENTS.md` 与多端入口指针 | 项目宪法与各 AI 工具的统一入口 |
| `context/` | 热状态、决策账本、会话流水账与环境速查 |
| `docs/` | 需求、契约、调研冻结区、任务卡、归档与参考手册 |
| `docs/references/` | 用户提供的 API 文档、字段说明、样例报文与外部链接等参考资料；`INDEX.md` 为唯一索引，主会话收到资料先存这里再进入需求流程 |
| `docs/user-docs/` | 用户可见功能的任务专属文档分片，`collect` 自动汇总到 `README.md` 与 `docs/小白操作手册.md` 的自动标记区块 |
| `docs/skills/cross-agent-doc-loop/` | 技能包原件：`SKILL.md`、`references/`、`scripts/`、`templates/` |
| `.ai/scripts/` | 调度引擎与调研采集脚本 |
| `.ai/skills/` | 6 个流程技能与索引，按 S1 到 S5 接力 |
| `.ai/hooks/` | `pre-commit` 门禁钩子 |

## 开始一个需求时怎么走

1. 先读 [`AGENTS.md`](AGENTS.md) 与 [`context/CURRENT.md`](context/CURRENT.md)。
2. 用户给出 API 文档、字段说明、样例数据或外部链接时，先存进 `docs/references/` 并在 [`docs/references/INDEX.md`](docs/references/INDEX.md) 登记，再启动需求；需求、调研、契约、实现与审查涉及外部接口时按索引查阅对应资料原文。
3. 新需求按 `.ai/skills/INDEX.md` 的顺序执行 S1 到 S5，命中阶段先读对应 `SKILL.md` 全文。
4. 日常操作、命令复制与报错处理见 [`docs/小白操作手册.md`](docs/小白操作手册.md)；规则细节见 [`docs/WORKFLOW_REF.md`](docs/WORKFLOW_REF.md)。
5. 改动用户可见能力时，按 `docs/WORKFLOW_REF.md` 第一节的分片模板写功能分片 `docs/user-docs/<slug>.md`，把分片路径同时写入任务卡 `whitelist` 与 `user_doc`；`README.md` 与 `docs/小白操作手册.md` 禁止写进白名单，`collect` 合并时会自动汇总并同提交落 `main`。

## 已知限制

- 仅在 Windows PowerShell 5.1 与 Git for Windows 上实测，Linux 与 macOS 未验证。
- 当前业务功能为 0：仓库定位是研发流程框架与模板，`docs/01_INTENT.md` 与 `docs/02_SPEC.md` 为待填骨架，等待第一个真实需求。
- 流程规则的执行依赖 Agent 遵守 `AGENTS.md` 与技能说明；脚本门禁覆盖文件白名单、验收命令、依赖关系、调研结构、版本一致性与用户文档分片格式等可机械校验的部分。
- 用户文档分片需按固定格式编写（一级标题、`## README 摘要`、`## 小白操作手册` 三处齐全且非空），格式不合格时 `collect` 会拦截合并。
- 参考资料落盘依赖会话遵守；`doctor` 只校验 `docs/references/INDEX.md` 存在且带「文件 | 来源」表头，不校验每份资料是否完整、准确或已全部登记。
- 冗余清理只处理被 `.gitignore` 忽略、未被 Git 跟踪且早于保留期（默认 7 天）的本地文件；`node_modules`、`.venv` 等昂贵依赖、受保护目录（`.workbuddy/`、`docs/`、`context/` 等）、当前构建（`$GcKeepBuildPaths`）、旧安装包中最高版本与当前输出目录、有未提交改动或无法核验的外部沙盒与含 `.git` 的其他仓库临时目录永不回收；`$GcTempWorkspaceDir` 默认关闭，仅配置为本工作流专用临时区时才会回收其中超期旧目录；所有回收项与保留期可在 `.ai/scripts/orchestrate.ps1` 顶部 `$Gc*` 变量调整。
- 定位提速与轻量化中的体量提醒（`[WARN]` 与 `[BUDGET]`）只提示不阻断，阈值可在 `.ai/scripts/orchestrate.ps1` 顶部调整；根因内容是否准确无法由脚本判断，合并后由主会话收尾复盘抽查；`fix/*` 的 `repro_cmd` 与 `root_cause` 非空校验只针对修复任务。
- 项目地图归档链接只对之后新归档的任务生效，历史行保持纯文本任务号；归档文件被手工删除时链接会失效。
- 远端分支只在仓库配置了 `origin` 且远端确有同名分支时才由 `collect`/`drop` 删除，推送失败只打印 `[WARN]` 与手动命令；老项目偏离自检只提示不自动删除旧文件、旧分支或改写 Git 历史。
- 审查四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）与 `SHORTCUT` 简化注释靠子会话遵守与审查抽查，`collect` 只对 `review_notes` 缺四要素标签打印 `[WARN]` 不阻断合并。
- 仓库未附加开源许可证文件，默认保留所有权利；如需再分发或商用，请先联系仓库作者。

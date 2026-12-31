---
name: cross-agent-doc-loop
description: >-
  Initialize and run a cross-agent software engineering workflow: Docs-BlackBoard (docs/),
  versioned context (context/), a stage-relayed skill library (.ai/skills/: grillme,
  research-open-source, freezing-spec, writing-task-cards, verification-before-done, diagnosing-flow),
  a research freeze zone (docs/03_RESEARCH.md) for third-party selection, multi-agent entry
  pointers, Git Worktree isolation with six collect gates (orchestrate.ps1 + pre-commit),
  9-item doctor checks, and a mandatory 5-section plain-language report. Use when initializing
  a new or existing project with this architecture, resuming work in a repo with AGENTS.md and
  context/CURRENT.md, or orchestrating GrillMe, research, spec freeze, dispatch, sync, collect
  and doctor across AI agents.
---

# Cross-Agent Doc Loop (V3 + `context/` 跨端闭环 + 流程技能库)

让项目摆脱对单一 AI 聊天记录或私有记忆目录的依赖：通过受 Git 管理的 `context/`、`docs/`、按阶段接力的 `.ai/skills/` 与硬门禁脚本 `.ai/scripts/orchestrate.ps1`，确保在 Codex、Claude Code、Antigravity / Gemini、Cursor、OpenCode、DeepSeek Harness (`dsh`)、WorkBuddy、CodeBuddy、Trae、通义灵码 / Qoder、Qwen Code、文心快码 Comate 等国内外主流 Agent 中都能无缝接力开发，并始终按小白友好的 5 段式大白话汇报进展。

**当前版本：v1.15.1**（对应项目基线 v1.0.25）。变更记录见文末。

## 何时使用本 Skill

1. **初始化新项目或增量改造现有项目**：用户要求“用这套架构/约束初始化项目”、“加上 `context/` 跨 Agent 记忆”或“搭建工作流骨架”。
2. **接手已有该体系的项目**：仓库根目录存在 `AGENTS.md` 与 `context/CURRENT.md`。

## 快速初始化新项目 / 改造现有项目

运行打包在 [init-project.ps1](./scripts/init-project.ps1) 的初始化脚本，将 [templates/](./templates) 部署到目标目录。默认模式只补齐缺失文件，已有的规则文件不改动；`.gitignore` 与 `.gitattributes` 自动增量补齐必需条目，`README.md` 与 `docs/小白操作手册.md` 缺少自动汇总标记时无损追加。

新项目或空目录：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.agents\skills\cross-agent-doc-loop\scripts\init-project.ps1" -TargetDir "<目标项目绝对路径>"
```

存量项目升级到最新流程规则（覆盖前自动备份）：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.agents\skills\cross-agent-doc-loop\scripts\init-project.ps1" -TargetDir "<目标项目绝对路径>" -UpgradeRules
```

脚本会自动完成：
1. 若目标目录尚未初始化 Git，则执行 `git init -b main` 并配置 `core.hooksPath .ai/hooks`。
2. 部署或增量融合 `AGENTS.md`、多端入口指针（`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`opencode.json`、`.cursor/rules/`、`.trae/rules/`、`.lingma/rules/`、`.comate/rules/`、`.dsh/rules/`）、`README.md`、`docs/小白操作手册.md`、`context/`、`docs/`（含 `WORKFLOW_REF.md`、`03_RESEARCH.md`、`04_REVIEW.md`、`references/INDEX.md` 参考资料索引与空的 `docs/user-docs/` 分片目录）、`.ai/`（引擎 + 钩子 + 技能库 + 调研采集器）、`.gitignore` 与 `.gitattributes`。
3. 保证 `.ai/scripts/*.ps1` 为 **UTF-8 with BOM**，`.ai/hooks/pre-commit` 为 **纯 LF**，并校验技能库 6 个技能与索引齐全。
4. **老项目 loop 规范偏离自检**（`[3/6]`）：初始化前先快照目标仓库，识别已有 `AGENTS.md`/入口指针未含本流程规则（默认模式不覆盖旧文件，会提示加 `-UpgradeRules`）、`main` 历史直接提交业务文件、非 `feat/Txx-*` 或 `fix/Txx-*` 命名分支与残留任务分支、`core.hooksPath` 被替换、旧版规则文件（`.cursorrules`、`.windsurfrules`、`.clinerules` 等）残留、初始化前未提交改动；逐项给出可执行处理建议，只提示不自动删除或改写历史。
5. 自动填入目标项目路径与当天日期到 `context/` 与 `docs/03_RESEARCH.md`，运行 `doctor` 体检与 `sync` 看板刷新，结尾打印按 loop 规范开发的 4 步固定闭环（写文档 -> 拆卡 -> `dispatch` 并行 -> `collect` 合并清理）。
6. `-UpgradeRules` 升级模式：只处理已存在且与最新模板不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下的脚本/钩子/技能库、`docs/WORKFLOW_REF.md`），先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖；内容相同的文件打印 `[LATEST]` 跳过；`context/`、`docs/01_INTENT.md`、`docs/02_SPEC.md`、`docs/03_RESEARCH.md`、`docs/PROJECT_MAP.md`、`docs/04_REVIEW.md`、`docs/references/INDEX.md` 与已有用户文档不覆盖；同时传 `-Force` 时按 `-Force` 全量重置处理，优先级高于升级模式。

## 用户大白话指令 → AI 自动对应动作（小白速查）

| 用户常说的口语 | AI 应自动执行的动作 |
| :--- | :--- |
| “用这套架构初始化当前/某个项目” | 运行 `init-project.ps1 -TargetDir <路径>` 并协助首次提交 |
| “把已有项目升级到最新流程规则” | 运行 `init-project.ps1 -TargetDir <路径> -UpgradeRules`，先备份旧规则到 `.ai/logs/backup-*` 再覆盖关键规则文件，业务文档与 `context/` 保持不动 |
| “看看现在做到哪了 / 我刚换了个 AI 工具” | 运行 `orchestrate.ps1 sync`，先读 `context/CURRENT.md` 再读 `STATE.md`，按 5 段式汇报 |
| “检查一下配置/钩子/技能库有没有问题” | 运行 `orchestrate.ps1 doctor` 输出 9 项体检结果 |
| “我要做一个新功能……” | 先读 `.ai/skills/grillme/SKILL.md`，拷问后写 `docs/01_INTENT.md`；用户给出的 API 文档等参考资料先存到 `docs/references/` 并登记 `INDEX.md` |
| “这是接口文档 / 字段说明 / 参考资料” | 先把资料存进 `docs/references/`（一份资料一个文件）并在 `docs/references/INDEX.md` 登记来源与日期，再继续需求流程；禁止只留在聊天记录里 |
| “这块要接第三方库 / 有没有成熟方案” | 先读 `.ai/skills/research-open-source/SKILL.md`，用 `research-probe.ps1` 采证据，结论落 `docs/03_RESEARCH.md` 的 `RC-xx` |
| “开始派发开发 / 拆任务” | 按 `freezing-spec` 冻结 `docs/02_SPEC.md` → 按 `writing-task-cards` 拆 `docs/tasks/Txx-*.md`（带 `research_id`）→ 提交 `main` → 运行 `dispatch`；先看输出里的 `[PARALLEL]`/`[SERIAL]` 并行校验：出现 `[SERIAL]` 且有多个任务时先拆分重叠 `whitelist` 再派发，同波次同时开多个会话执行 |
| “把 T01 合并进来 / 验收” | 运行 `orchestrate.ps1 collect T01`，通过后自动更新 `CURRENT.md` 版本并打 tag，再清理沙盒、本地分支、远端同名分支并刷新 worktree 元数据，最后刷新 `context/CURRENT.md` 其余热状态 |
| “老项目初始化后怎么保证按这套流程开发” | 运行 `init-project.ps1 -TargetDir <路径>`，看 `[3/6]` 偏离自检逐项处理（旧规则文件残留时加 `-UpgradeRules` 升级）；强制保障来自 `pre-commit` 钩子拦截 main 直提业务代码、`dispatch` 四道门禁与并行校验、`collect` 六道门禁与合并后清理 |
| “我刚直接提交了文档/规范到 main” | 运行 `orchestrate.ps1 tag` 自动补写 `CURRENT.md` 版本号并打新 tag，禁止漏 tag 宣布完成 |
| “T01 写崩了，重来” | 运行 `orchestrate.ps1 drop T01` 清理沙盒与分支后重新 `dispatch` |
| “磁盘/临时文件占太多了 / 清一下垃圾 / 清掉旧构建和旧安装包” | 运行 `orchestrate.ps1 gc` 先看清单，确认后 `gc -Apply`；`sync`、`dispatch` 与 `collect` 收尾会自动回收 7 天前的日志、孤儿沙盒、缓存/测试报告、临时文件、根目录测试产物、旧构建产物、旧安装包目录，以及按项目配置的系统临时区旧目录与旧外部沙盒；`doctor` 发现可回收残留会打 `[WARN]` |
| “报错了 / 卡住了 / 门禁不让过” | 先读 `.ai/skills/diagnosing-flow/SKILL.md` 的拦截对照表，定位根因再动手 |
| “修 bug 定位太慢 / 这条报错从哪来” | 按 `diagnosing-flow` 第 0 步：读报错栈顶行号 → 查 `docs/PROJECT_MAP.md` 与根因关键词 → 只在命中文件搜索 → 查最近任务回执 → 写稳定复现测试；`fix/*` 交付填 `repro_cmd` 与 `root_cause` |
| “程序太重 / 依赖太大 / 文档太长” | 依赖按「原生能力 > 标准库 > 小型库 > 重型框架」选择并登记体积；`doctor` 看 `AGENTS.md`、技能与脚本超预算 `[WARN]`；`collect` 看单任务改动 `[BUDGET]` 提醒 |
| “写代码别过度设计 / 审查意见怎么写” | 只写最小实现并先读清调用链；有意简化在代码处写 `SHORTCUT: <简化内容> \| 代价: <风险或限制> \| 替换时机: <何时必须改>`；`review_required: true` 时 `review_notes` 按四要素「做什么 / 哪里错 / 怎么修 / 不修会怎样」写，被拒发现连理由传给下一轮审查；收尾复盘用 `git grep -n "SHORTCUT:"` 登记 `docs/04_REVIEW.md` 技术债台账 |

## 日常开发运行规程（详见 [protocol-details.md](./references/protocol-details.md)）

1. **开工第一步（主会话 / 任何 Agent）**：先跑 `orchestrate.ps1 sync`，优先读 [CURRENT.md](context/CURRENT.md)，再结合 `docs/STATE.md` 与 `docs/PROJECT_MAP.md`；涉及规则、脚本或环境时加读 `context/DECISIONS.md` 与 `context/ENV.md`。
2. **需求到交付闭环（五步串行，前一步未冻结禁止进入下一步）**：
   `参考资料落盘 (docs/references/ 与 INDEX.md)` → `GrillMe (01_INTENT.md)` → `开源调研与取舍 (03_RESEARCH.md 的 RC-xx)` → `契约冻结 (02_SPEC.md，freezing-spec)` → `拆卡与 dispatch` → `子会话在 feat/Txx-* 或 fix/Txx-* 隔离开发并填 HANDOVER (含 context_notes，严禁直接改 context/)` → `collect <Txx> 硬门禁合并归档 + 自动汇总用户文档分片 + 自动写入 CURRENT 版本并打 tag` → `主会话刷新 context/CURRENT.md 与 SESSION_LOG.md`。用户给出的 API 文档、字段说明、样例报文与外部链接，先存 `docs/references/` 并登记索引，再进入后续步骤。
3. **2 文件以内小 Bug**：可跳过 `01_INTENT` / `03_RESEARCH` / `02_SPEC`，直接建极简 `Txx` 任务卡（`branch: fix/Txx-slug`，`research_id` 留空自动豁免）走 `dispatch` → `collect`，禁止绕过门禁。
4. **非业务能力一律先调研**：工具类、协议、算法、集成、解析、调度、日志、鉴权等，换一家公司不需要重写的能力，禁止手搓。未落 `RC-xx` 结论前 `dispatch` 会物理拦截。
5. **合并后分支清理与并行校验**：`dispatch` 分波后输出 `[PARALLEL]` 可并行数量或 `[SERIAL]` 逐波串行原因与拆分建议，仅 1 个任务时提示拆卡提速；`collect` 与 `drop` 清理沙盒、本地分支、`origin` 存在时的远端同名分支，并执行 `git worktree prune`，失败只告警不阻断（`dispatch` 遇残留分支会提示先 `drop`）；`doctor` 对入口指针漂移只输出 `[WARN]`。
6. **本地垃圾自动回收**：`sync`、`dispatch` 与 `collect` 收尾自动清理超过 7 天的日志与备份、孤儿与废弃沙盒、已合并且已归档的分支、被 `.gitignore` 忽略的缓存/测试报告/临时目录与临时文件，以及仓库根目录被忽略的旧测试产物、旧构建产物（`$GcLegacyBuildPatterns`，默认 `dist-*`、`build-*`）、旧安装包目录（`$GcReleaseDirPrefix`，默认 `release-v`，始终保留最高版本与 `package.json` 的 `build.directories.output`）；配置 `$GcTempWorkspaceDir` 后还会回收系统临时区超期旧目录与本仓库注册的干净旧 worktree。活跃任务沙盒、未合并分支、受保护路径、`$GcKeepBuildPaths` 配置的当前构建、有改动或无法核验的外部沙盒、含 `.git` 的其他仓库临时目录与所有 tracked 文件永不回收。`doctor` 发现可回收残留会打印 `[WARN]` 与可直接复制的命令；手动预览 `gc`，执行 `gc -Apply`，关闭当次自动回收用 `sync -NoGC` 或 `dispatch -NoGC`。

## 流程技能库（`.ai/skills/`，按需加载）

主宪法 `AGENTS.md` 只保留红线与协议骨架，执行细节拆到技能库，靠 YAML `description` 触发条件命中，用到哪个读哪个。

| 阶段 | 技能 | 进入条件 | 出口判据 |
| :---: | :--- | :--- | :--- |
| S1 | `grillme` | 用户提出 M / L 级需求 | `01_INTENT.md` 四要素有明确答案且用户确认 |
| S2 | `research-open-source` | S1 出口达成 | `03_RESEARCH.md` 每课题含 2 到 3 个候选对比、取舍结论与 Plan B |
| S3 | `freezing-spec` | S2 出口达成 | `02_SPEC.md` 无「待填写」且数据模型、接口签名、错误码三节有可执行内容 |
| S4 | `writing-task-cards` | `02_SPEC.md` 已冻结 | 任务卡白名单零重叠且不含共享汇总文档、`user_doc` 规范且功能分片已写入白名单、`research_id` 可命中、依赖已归档、`verify_cmd` 可独立跑通 |
| S5 | `verification-before-done` | 子会话完成实现 | `verify_cmd` 全绿、MVE 有证据、用户可见改动的功能分片已按格式写入、`git status` 无副产物 |
| S0 | `diagnosing-flow` | 任意门禁拦截、日志停滞、技能未触发、实现层 bug 定位 | 先按报错与项目地图缩到文件与函数，再定位根因并给出可执行修复命令 |

规则：触发条件命中必须完整读该技能全文；按 `stage` 顺序接力，产物写进文档才进下一步；场景无技能可用时往 `.ai/logs/skill-gap.log` 记一行缺口，主会话每次收尾读取并转入 `INDEX.md` 缺口表后清空；新增技能必须写 `name`、`description`（触发条件）、`stage`、`version`、`next` 并登记 [INDEX.md](.ai/skills/INDEX.md)。

## 强制输出规范：面向用户的 5 段式大白话汇报

主会话每次向用户交付结果、汇报进展或请求拍板时，**必须**按以下 5 段固定结构输出（少堆砌行话，直接服务决策）：

1. **先写结论**：用大白话简要概述本次实现了什么、采用什么方式。
2. **当前是否存在什么问题，待做什么**：如实列清遗留卡点、未验证项或后续待办（没有写“暂无”）。
3. **需要我提供什么**：明确指出需用户提供的信息或 `[A 推荐 / B 备选]` 选择题（没有写“暂无”）。
4. **下一步要做什么**：给出当前立即可推进的动作或决策建议。
5. **当前距离完整实现的进度**：用百分比或阶段进展直观说明当前进度与剩余里程碑。

## 版本与变更记录

| 版本 | 日期 | 变更 |
| :--- | :--- | :--- |
| 1.15.1 | 2026-12-31 | 修复 `Update-SessionLog` 写 `context/SESSION_LOG.md` 时把 `verify_cmd` 写成 VT 控制字符 + `erify_cmd` 的缺陷：原因是在双引号 here-string 里用了单个反引号包裹 Markdown 行内代码，PowerShell 将反引号+`v` 解释为垂直制表符；现改为双反引号转义（`` ``verify_cmd`` ``），与同行的 `` ``main`` `` 写法一致，`collect` 追加的「验证结果」行可正常输出 Markdown 行内代码且不含 VT 控制字符；模板 `orchestrate.ps1` 同步；无文件/技能/依赖增减，模板仍为 41 个文件 |
| 1.15.0 | 2026-12-31 | 吸收 ponytail 适用点：`verification-before-done` 升 1.7（核心原则补「对方案偷懒，对阅读不偷懒」；`review_notes` 四要素「做什么 / 哪里错 / 怎么修 / 不修会怎样」；被拒发现连理由传给下一轮复审；代码质量核对 `SHORTCUT` 注释）；`writing-task-cards` 升 1.6（`review_required` 说明补四要素）；`AGENTS.md` 编码底线第 2 条补「读清楚再动手、汇报写明跳过项与风险」与 `SHORTCUT` 注释格式，第七节复盘用 `git grep -n "SHORTCUT:"` 登记技术债台账；`docs/04_REVIEW.md` 新增技术债台账章节；`collect` 门禁 2.5 缺四要素标签打印 `[WARN]` 不阻断，`dispatch` 口令提示四要素；`docs/WORKFLOW_REF.md`、`references/protocol-details.md`、`.ai/skills/INDEX.md`（升 1.9）与模板决策 D-29 同步；模板仍为 41 个文件 |
| 1.14.0 | 2026-12-31 | 合并后分支彻底清理 + 派发并行校验 + 老项目偏离自检：`orchestrate.ps1` 新增 `Remove-TaskBranchArtifacts`（沙盒移除、`git worktree prune`、本地分支删除复核、`origin` 存在时删除远端同名分支，输出 `[CLEAN]`/`[WARN]`），`collect` 第 `[6/6]` 步与 `drop` 共用；`dispatch` 遇「分支存在但无沙盒」直接 `BLOCKED` 提示先 `drop`，沙盒已存在提示复用；新增 `Write-ParallelPlanReport` 与 `Get-WhitelistOverlap`，派发前输出 `[PARALLEL]` 可并行数或 `[SERIAL]` 逐波列出重叠文件与拆分建议；`sync` 待派发提示写清 READY 数量与并行校验入口；`doctor` 新增多端入口指针漂移 `[WARN]`（不计入 9 项）；`init-project.ps1` 新增第 `[3/6]` 步老项目偏离自检（旧 AGENTS.md/入口指针未含本流程规则、main 历史直提业务文件、非规范分支与残留任务分支、`core.hooksPath` 被替换、旧规则文件残留、初始化前未提交改动）并打印 loop 闭环指引；`AGENTS.md`、`WORKFLOW_REF.md`、`protocol-details.md`、模板 `CURRENT.md` 与决策 D-28 同步；临时仓库端到端 24 项断言全过；模板仍为 41 个文件 |
| 1.13.0 | 2026-12-29 | 冗余清理能力扩展（参照电商总控工作台 GC 实践做通用化）：`orchestrate.ps1` 顶部新增 5 个配置：`$GcLegacyBuildPatterns` 回收超期旧构建目录（默认 `dist-*`、`build-*`，支持通配符，不含通配符时目录自身作为候选）、`$GcKeepBuildPaths` 始终保留当前构建路径（含父子包含保护，父目录不会被缓存规则整项回收）、`$GcReleaseDirPrefix` 回收旧安装包目录并始终保留最高版本/最新修改/`package.json` 的 `build.directories.output`/前缀加当前版本、`$GcTempWorkspaceDir` 回收系统临时区超期旧目录与本仓库注册的干净旧 worktree（脏或无法核验的进 `[KEEP]`，含 `.git` 的其他仓库目录跳过）、`$GcRootTestFilePatterns` 只回收仓库根目录被忽略的超期测试产物（子目录同名文件不动）；所有新目标仍须同时满足「被 `.gitignore` 忽略 + 无 tracked 文件 + 超期」，并做路径去重与目录联接跳过；`AGENTS.md`、`WORKFLOW_REF.md` 配置表与回收规则表、`references/protocol-details.md`、模板 `CURRENT.md` 与决策 D-27 同步；模板仍为 41 个文件，未新增技能或依赖 |
| 1.12.0 | 2026-12-29 | 初始化脚本新增 `-UpgradeRules` 升级模式：默认模式仍只补齐缺失文件并保留已有规则；升级模式把已存在且与最新模板不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下脚本/钩子/技能库、`docs/WORKFLOW_REF.md`）先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖，内容一致打印 `[LATEST]` 跳过；`context/` 与需求、契约、调研、项目地图、验收复盘、参考资料索引、用户文档等业务数据不覆盖，`.gitignore`、`.gitattributes`、两份共享文档仍走无损合并；`-Force` 仍为全量重置且优先；SKILL.md 同步升级说明与大白话指令 |
| 1.11.0 | 2026-12-28 | 项目地图归档链接：`collect` 归档任务卡时把 `archive/<YYYY-MM>/<归档文件名>` 传给 `Update-ProjectMap`，模块登记表任务号单元格写成 `[`T01`](archive/<YYYY-MM>/<归档文件名>)` 相对链接并对路径分段做 URL 编码，归档文件缺失时退回纯文本任务号；任务号可直接点击打开 `docs/archive/` 下的归档任务卡；模板 `docs/PROJECT_MAP.md`、`docs/WORKFLOW_REF.md`、`docs/小白操作手册.md`、`references/protocol-details.md` 同步；未新增文件、技能或依赖，模板仍为 41 个文件 |
| 1.10.0 | 2026-12-28 | 定位提速与轻量化护栏：`diagnosing-flow` 升 1.5 增实现层第 0 步缩小范围顺序；`verification-before-done` 升 1.6 增复现用例留存、可定位报错与 `repro_cmd`/`root_cause` 字段；`writing-task-cards` 升 1.5 增 XS 修复要求与轻量化边界；`research-open-source` 升 1.3 固化依赖选择顺序；`freezing-spec` 升 1.2 依赖清单增体积与传递依赖列；`collect` 增门禁 2.6 强制 `fix/*` 填复现命令与根因，归档时根因写入 `PROJECT_MAP.md` 与 `SESSION_LOG.md`；`doctor` 与 `collect` 增体量预算 `[WARN]`/`[BUDGET]` 提醒（不阻断）；`AGENTS.md`、`WORKFLOW_REF.md`、`02_SPEC.md` 模板与 `protocol-details.md` 同步 |
| 1.9.0 | 2026-12-28 | 开发测试过期文件清理增强：`$GcCacheNames` 扩到 31 项（新增测试报告、覆盖率、前端缓存与 `tmp`/`temp` 等临时目录），新增 `$GcFilePatterns` 15 个临时文件通配符（`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage` 等）与 `$GcProtectedRelPaths` 受保护路径（`.workbuddy`、`docs`、`context` 等）；`dispatch` 末尾新增自动回收，`doctor` 发现可回收残留时输出 `[WARN]` 与 `gc -Apply` 命令（仍为 9 项）；目录残留按内部最新修改时间判定过期，删除前检查目录联接与符号链接；模板 `.gitignore` 与 `init-project.ps1` 增量补齐常见开发测试临时产物忽略规则；`AGENTS.md`、`WORKFLOW_REF.md`、`README.md`、`docs/小白操作手册.md` 同步 |
| 1.8.0 | 2026-12-26 | 外部参考资料落盘：新增模板 `docs/references/INDEX.md`（存放规则与资料索引表），`init-project.ps1` 必检产物增加该文件（模板共 41 个文件）；`AGENTS.md` 新增红线 8「参考资料必须落盘」并在主会话启动流加第 0 步、角色 A 唤醒与角色 B 状态声明补读 `docs/references/INDEX.md`；`doctor` 第 6 项纳入 `docs/references/INDEX.md` 并校验「文件 \| 来源」索引表头；`grillme` 升 1.2、`freezing-spec` 升 1.1（缺资料禁止猜第三方接口）、`INDEX` 升 1.7；`WORKFLOW_REF.md` 新增第四节、`01_INTENT.md`/`02_SPEC.md` 模板与 `protocol-details.md` 同步 |
| 1.7.0 | 2026-12-26 | 审查闭环与流程分级：任务卡新增可选布尔字段 `review_required`，`dispatch` 校验类型并在口令中提示，`collect` 新增门禁 2.5 校验 `HANDOVER` 的 `review_spec`/`review_quality` 为 `PASS` 且 `review_notes` 非空；`verification-before-done` 升 1.5（TDD 最小循环 + 两阶段审查）、`diagnosing-flow` 升 1.4（实现层四阶段与三次上限）、`writing-task-cards` 升 1.4（`review_required` 判断标准），`INDEX` 升 1.6；`AGENTS.md` 与 `WORKFLOW_REF.md` 增 L/M、S、XS 规模分级，模板决策追加 D-21 |
| 1.6.0 | 2026-12-26 | 破坏性操作安全边界：`drop` 销毁前盘点未提交改动与未合并提交，有风险时必须输入完整指令 `DROP <Txx>` 二次确认，并补齐 `fix/Txx*` 分支清理；`Remove-WorktreeSafely` 默认不带 `--force` 并返回移除结果，`collect` 与确认后的 `drop` 才强制移除；`gc` 回收孤儿沙盒前强制核验 `.git` 可解析且工作区干净，无法核验一律保留并提示，`gc` 的 worktree 回收改走安全移除并先解除 Junction，跳过项明细在无目标时也展示；分支名解析统一剥离 `git branch --list` 的 `*`/`+` 前缀，修复 worktree 尚存时分支删除静默失败；`tag` 命令在 `CURRENT.md` 已手动改为新版本时也单独核对并同步 `README.md` 后一同提交 |
| 1.5.0 | 2026-12-24 | 最终收尾优化：新增 `docs/04_REVIEW.md` 验收复盘模板并纳入 `init-project.ps1` 必检产物（模板共 40 个文件）；`Update-CurrentVersionFile`、`collect`、`tag` 发版时同步改写 `README.md` 的「当前版本」行，`doctor` 第 9 项同步校验 `README.md` 版本与主干最高 tag 一致；`doctor` 第 8 项新增解析 `INDEX.md` 技能清单表，校验各 `SKILL.md` 版本与登记一致、技能须登记、`next` 目标须存在；`doctor` 第 5 项对 `context/SESSION_LOG.md` 超过 300 行输出 `[WARN]`（不阻断）；`.gitattributes` 统一 `* text=auto`，老项目增量补齐同步生效；`WORKFLOW_REF.md` 与模板决策 D-19 同步；`init-project.ps1` 遇到已有 `README.md` / `docs/小白操作手册.md` 且缺自动汇总标记时无损追加标记区块，修复老项目增量升级后 `doctor` 第 6 项直接失败的问题 |
| 1.4.0 | 2026-12-24 | 门禁与健壮性收敛：`Get-TaskUserDoc` 把显式空串与缺失字段统一按缺失拦截（修复 `"user_doc": ""` 被当作 `N/A` 绕过的漏洞）；`doctor` 第 6 项纳入 `README.md`、`docs/小白操作手册.md`，并预检两份共享文档的 `AUTO-USER-DOCS-*` 标记区块与现存分片格式；`orchestrate.ps1` 全部外部命令（`git` 与 `cmd /c`）统一走 `Invoke-QuietNative`，消除 PowerShell 5.1 Stop 模式下 stderr 误炸停；模板 `context/CURRENT.md` 版本行改为「首次 `tag` 后自动写入」，不再写死 `v1.0.0`；SKILL 描述修正为 9 项体检 |
| 1.3.0 | 2026-12-18 | 修复配套文档导致并行任务白名单冲突破坏并行：`README.md` 与 `docs/小白操作手册.md` 改为由 `collect` 从 `docs/user-docs/*.md` 任务分片自动汇总，禁止写入任务白名单；任务卡 `TASK-CONFIG` 新增必填 `user_doc` 字段；`dispatch` 校验 `user_doc` 路径与白名单、拒绝共享文档，`collect` 合并前预检分片与汇总标记、合并后自动汇总并同提交提交；模板自带两份共享文档与 `docs/user-docs/` 目录；`writing-task-cards` 升 1.3、`verification-before-done` 升 1.4、`diagnosing-flow` 升 1.3，`INDEX` 升 1.5；模板决策追加 D-17 |
| 1.2.1 | 2026-12-15 | `README.md` 纳入 `main` 可直接提交的文档放行名单（`.ai/hooks/pre-commit` 的 `is_doc` 与 `AGENTS.md` 红线 1 同步补入） |
| 1.2.0 | 2026-12-15 | 新增 S3 技能 `freezing-spec`，技能链顺延为 S1 到 S5（`writing-task-cards` 改 S4、`verification-before-done` 改 S5）；`orchestrate.ps1`：`collect` 同提交写入 `CURRENT.md` 版本并打 tag、tag 失败阻断收尾，新增 `tag` 命令，`dispatch` 新增任务卡配置/契约/依赖归档门禁，成环直接 `BLOCKED`；`02_SPEC.md` 模板精简为依赖与许可清单；`AGENTS.md` 增加收尾读取并清空 `skill-gap.log`；模板决策追加 D-16 |
| 1.1.4 | 2026-12-15 | `doctor` 扩为 9 项：新增 `context/CURRENT.md` 版本号必须等于主干最高 `vX.Y.Z` tag（无 tag 跳过）；`AGENTS.md` 增加上下文压缩或重启后的恢复规程（重读 `CURRENT` / `SESSION_LOG` / 任务卡 `HANDOVER` / 命中的 `SKILL.md`，禁止仅凭摘要动手）；`diagnosing-flow` 升 1.1 并补两条 doctor 第 9 项对照；模板决策追加 D-15 |
| 1.1.3 | 2026-12-15 | 版本号规则覆盖全部 `main` 提交：`AGENTS.md` 第四节第 3 条与角色 A 收尾第 4 步明确主会话直接提交的规范、文档、配置、脚本改动也必须在提交后打新 tag；`WORKFLOW_REF.md` 同步；模板决策追加 D-14 |
| 1.1.2 | 2026-12-15 | `AGENTS.md` 第 4 节第 6 条升级为硬规则：`README.md` 与 `docs/小白操作手册.md` 在改动用户可见能力的同一任务内同步编写，当前无业务功能时允许暂不存在；`verification-before-done` 新增第 2.5 步配套文档核对；模板决策账本追加 D-13 |
| 1.1.1 | 2026-12-14 | 新增垃圾回收子系统：`orchestrate.ps1 gc`（默认预览，`-Apply` 执行）与 `sync` 自动回收；回收超期日志/备份、孤儿与废弃沙盒、已合并且已归档分支、被忽略的构建缓存；活跃任务与未合并分支永久保留；`AGENTS.md` 增加「本地垃圾回收」规程，`WORKFLOW_REF` 增加回收规则表与 3 个可调配置 |
| 1.1.0 | 2026-12-12 | 模板回灌调研阶段（`03_RESEARCH.md` + `research-probe.ps1`）与流程技能库（5 技能 + INDEX）；`orchestrate.ps1` 升级为自动分波、自动合并、自动版本 tag、8 项 doctor、调研结构门禁；`AGENTS.md` 增加红线 7、编码行为底线与并行开发规范 |
| 1.0.0 | 2026-11-27 | 首个稳定版：`context/` 跨端闭环、六道 collect 门禁、多端入口指针、5 段式汇报 |

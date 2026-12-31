# CURRENT — 项目实时交接与热状态（跨 Agent 唯一入口）

> 本文件纳入 Git 版本控制，**严格控制在 100 行以内**。任何 Agent 开始开发前必须先读本文件，结束主会话或归档任务时必须同步更新。
> **上下文压缩或重启后的恢复入口**：本文件 + `context/SESSION_LOG.md` 最近 2 条 + 当前任务卡 `HANDOVER`；规则有分歧查 `context/DECISIONS.md`，命中阶段重读对应 `.ai/skills/*/SKILL.md` 全文。磁盘文档是唯一事实来源，禁止仅凭摘要动手。

- **最后更新**：2026-12-31
- **当前分支**：`main`
- **当前版本 tag**：`v1.0.25`（版本号只认 main 主干，每次改动落 main 都必须递增）
- **所处阶段**：阶段 0 完成；配套文档规范已先行落定，业务开发尚未启动

## 1. 当前结论与已实现状态
- 已建成精简版 `AGENTS.md`（按需拆出 `docs/WORKFLOW_REF.md`）与国内外主流多端入口指针。
- 已建成跨 Agent 上下文 `context/`、防直推 `pre-commit` 门禁，以及含 `doctor` 体检的 `orchestrate.ps1`。
- **技能库升级为接力结构**：`.ai/skills/` 共 6 个技能，新增 `freezing-spec`（S3 契约冻结）与 `diagnosing-flow`（S0 横切诊断）；顺序技能按 S1 到 S5 接力，元数据齐备，跳步会被门禁拦住。
- **调研门禁从「有没有写」升级为「结构是否合规」**：`dispatch` 会解析目标 `RC` 段落，校验候选数量在 2 到 3 个之间、对比表横排、含「选用」结论；候选不足或竖排表直接 `BLOCKED`，缺 Plan B 只提示。
- **新增证据采集脚本** `.ai/scripts/research-probe.ps1`：一次拉取多个仓库的 Star、License、最近提交与归档状态，直接输出可粘贴的横排对比表。已解决本地代理返回 403 的问题，策略为「先绕过代理直连，失败回退系统代理」。
- `doctor` 扩为 9 项，新增技能库索引与元数据一致性检查，以及 `context/CURRENT.md` 版本号必须等于主干最高 `vX.Y.Z` tag 的检查（尚无 tag 时跳过第 9 项）。
- **上下文压缩恢复规程已写入规范**：`AGENTS.md` 角色 A 唤醒第 1 步与角色 B 状态声明均要求压缩或重启后重读 `CURRENT.md`、`SESSION_LOG.md` 最近 2 条、任务卡 `HANDOVER` 与命中的 `SKILL.md` 全文，禁止仅凭摘要动手。
- **项目骨架已回灌 loop 技能**：`templates/` 与本项目同源，新项目跑一次 `init-project.ps1` 即得同一套骨架（当前 41 文件，含 `README.md`、`docs/小白操作手册.md`、`docs/04_REVIEW.md`、`docs/references/INDEX.md` 与 `docs/user-docs/`）；存量项目加 `-UpgradeRules` 可备份旧规则后升级关键约束文件；技能现为 `v1.15.1`。
- **本地垃圾自动回收已就绪**：`sync`、`dispatch` 与 `collect` 收尾自动按 7 天保留期清理超期日志/备份、孤儿与废弃沙盒、已合并且已归档分支、被 `.gitignore` 忽略的缓存/测试报告/临时目录与临时文件（`dist`、`build`、`coverage`、`htmlcov`、`test-results`、`tmp`、`*.tmp`、`*.bak`、`*.log`、`.coverage` 等）；并按顶部配置回收超期旧构建产物（`$GcLegacyBuildPatterns`，默认根目录 `dist-*`、`build-*`）、旧安装包目录（`$GcReleaseDirPrefix`，默认 `release-v*`，保留最高版本/当前输出）、仓库根目录被忽略的旧测试产物（`$GcRootTestFilePatterns`）、系统临时区旧目录与本仓库注册的干净旧外部沙盒（`$GcTempWorkspaceDir`，脏或无法核验的进 `[KEEP]`，含 `.git` 的其他仓库目录跳过）；`$GcKeepBuildPaths` 配置的当前构建及其父目录不会被缓存回收连带删除。活跃任务沙盒、未合并分支、`.workbuddy/`、`docs/`、`context/` 与 tracked 文件永不回收。`gc` 预览，`gc -Apply` 立即执行，`sync -NoGC` 关闭当次自动回收；`doctor` 发现可回收残留会打印 `[WARN]` 与清理命令。
- **流程闭环加固（D-16）**：① `collect` 在合并提交内同步写入 `CURRENT.md` 新版本号并打同号 tag，tag 失败即阻断收尾；新增 `orchestrate.ps1 tag` 供主会话直接提交后补写版本并打 tag，消除版本互锁；② `dispatch` 新增任务卡配置门禁（编号唯一、分支匹配、白名单非空且无通配、`verify_cmd` 非空）、契约门禁（非 `fix/*` 要求 `02_SPEC.md` 无「待填写」且三节有内容）、依赖归档门禁，成环直接 `BLOCKED`；③ `02_SPEC.md` 模板去掉重复调研段，改为依赖与许可清单；④ 主会话收尾读取并清空 `.ai/logs/skill-gap.log`。
- **模板端到端实测完成**：临时仓库实测 `init-project.ps1` 部署 40 文件 + `doctor` 9 项 PASS；`collect` 全流程（白名单/验收/归档/解锁/更新 CURRENT/打 tag/清沙盒）通过；`tag` 命令两条路径与幂等通过；`fix/*` 豁免契约与调研门禁通过；临时目录已清理。
- **公开发布整理**：`cross-agent-doc-loop` 技能包完整副本放入 `docs/skills/cross-agent-doc-loop/`（`README.md` 补入 `pre-commit` 与 `AGENTS.md` 的 main 文档放行名单）；`context/` 中的本机路径与用户名已脱敏；首版 `README.md`、`docs/小白操作手册.md` 已建立；项目已推送至 GitHub 公开仓库 `JiaYuan-Wu/cross-agent-doc-loop`。
- **用户文档分片与自动汇总（D-18）**：修复「每个用户可见任务都要改 `README.md` 与 `docs/小白操作手册.md` 导致白名单重叠、任务全部串行」的缺陷。共享文档改为禁入 `whitelist`，任务只写自己的分片 `docs/user-docs/<slug>.md` 并在任务卡填 `user_doc` 字段（纯内部改动填 `N/A`），`collect` 合并时扫描全部分片自动重写两份共享文档的 `AUTO-USER-DOCS-*` 标记区块并同提交落 `main`；`dispatch` 与 `collect` 双向拦截共享文档入白名单，合并前预检全部分片格式阻断半归档。
- **门禁与健壮性收敛（D-19）**：① `Get-TaskUserDoc` 把显式空串与缺失字段统一按缺失拦截，堵住 `"user_doc": ""` 被当作 `N/A` 绕过的漏洞；② `doctor` 第 6 项纳入 `README.md`、`docs/小白操作手册.md`，并预检共享文档的 `AUTO-USER-DOCS-*` 标记区块与现存分片格式；③ `orchestrate.ps1` 全部外部命令（`git` 与 `cmd /c`）统一走 `Invoke-QuietNative`，消除 PowerShell 5.1 Stop 模式下 stderr 误炸停；④ 同步修正模板版本行说明、项目手册示例版本占位与 README 命令数量。上游技能升 `v1.4.0`。
- **最终收尾优化（D-20）**：① 补上被多处引用却缺失的 `docs/04_REVIEW.md` 验收复盘模板，并纳入 `init-project.ps1` 必检产物（模板 39 → 40 文件）；② 发版版本防漂移：`Update-CurrentVersionFile` 同步改写 `README.md` 的「当前版本」行，`collect` 与 `tag` 一并暂存，`doctor` 第 9 项校验 `README.md` 与主干 tag 一致；③ `doctor` 第 8 项解析 `INDEX.md` 技能清单表，校验 `SKILL.md` 版本与登记一致、技能必须登记、`next` 目标存在；④ `doctor` 第 5 项对 `SESSION_LOG.md` 超 300 行输出 `[WARN]`；⑤ `.gitattributes` 统一 `* text=auto`，老项目增量补齐；⑥ 修正 `README.md` 陈旧版本号与「39 个文件」描述。上游技能升 `v1.5.0`。
- **破坏性操作安全边界（D-21）**：① `drop` 销毁前盘点沙盒未提交改动与 `main` 未合并提交（含 `feat/*`、`fix/*` 分支），有风险时打印清单并要求输入完整指令 `DROP <Txx>` 才继续，无风险保留 `y` 确认；② `Remove-WorktreeSafely` 拆出 `Remove-JunctionLinks` 并默认不带 `--force`，仅 `collect` 与二次确认后的 `drop` 才强制移除；③ `gc` 回收孤儿沙盒前强制核验 `.git` 可解析且工作区干净，无法核验或有改动一律 `[KEEP]` 并打印原因，`gc` 的 worktree 回收也改走安全移除以解除 Junction；④ 修复分支名解析未剔除 `git branch --list` 的 `+` 前缀导致删除静默失败的缺陷；⑤ `tag` 命令补上「`CURRENT.md` 手动预写时同样同步并暂存 `README.md`」。上游技能升 `v1.6.0`。
- **审查闭环与流程分级（D-22）**：① 任务卡新增可选布尔字段 `review_required`，`dispatch` 校验类型并在口令中提示，`collect` 新增门禁 2.5 校验 `HANDOVER` 的 `review_spec`/`review_quality` 均为 `PASS` 且 `review_notes` 非空；② `verification-before-done` 升 1.5（TDD 最小循环 + 两阶段审查），`diagnosing-flow` 升 1.4（实现层四阶段与连续失败 3 次上限），`writing-task-cards` 升 1.4（`review_required` 判断标准），`INDEX` 升 1.6；③ `AGENTS.md` 与 `WORKFLOW_REF.md` 增 L/M、S、XS 规模分级表。上游技能升 `v1.7.0`。
- **外部参考资料落盘（D-23）**：① 新增 `docs/references/` 目录与 `INDEX.md`（存放规则 + 资料索引表），用户给的 API 文档、字段说明、样例报文与外部链接统一按「一份资料一个文件」存放并在索引登记；② `AGENTS.md` 新增红线 8，主会话启动流增「第 0 步 参考资料落盘」与「按需查阅参考资料」贯穿拷问、调研、契约、实现与审查，角色 A 唤醒与角色 B 状态声明补读索引，缺资料设 `BLOCKED` 禁止猜接口；③ `doctor` 第 6 项纳入 `docs/references/INDEX.md` 并校验「文件 | 来源」表头，`init-project.ps1` 必检产物同步，模板 40 → 41 文件；④ `grillme` 升 1.2、`freezing-spec` 升 1.1、`INDEX` 升 1.7，`WORKFLOW_REF.md` 新增第四节，`01_INTENT.md` 增「参考资料」行，`02_SPEC.md` 头部加外部资料指向。上游技能升 `v1.8.0`。
- **开发测试过期文件清理增强（D-24）**：① GC 覆盖面扩大：`$GcCacheNames` 由 18 项扩到 31 项，新增测试报告/覆盖率/缓存与临时目录（`htmlcov`、`test-results`、`playwright-report`、`.cache`、`tmp`、`temp`、`target` 等）；新增 `$GcFilePatterns` 15 个临时/测试文件通配符与 `$GcProtectedRelPaths` 保护路径；② `dispatch` 末尾新增自动清理，`doctor` 发现可回收残留打印 `[WARN]`（仍为 9 项）；③ 目录按内部最新文件时间判断过期，删除前拒绝穿越目录联接与符号链接；④ 模板 `.gitignore` 与 `init-project.ps1` 增量补齐开发测试忽略规则。上游技能升 `v1.9.0`。
- **定位提速与轻量化护栏（D-25）**：① `diagnosing-flow` 升 1.5，实现层 bug 增第 0 步「先缩小范围」（报错栈顶行号、查 `PROJECT_MAP.md`、只在命中文件搜索约 40 行、查最近提交与回执，再进四阶段）；② `HANDOVER` 新增 `repro_cmd` 与 `root_cause`，`collect` 新增门禁 2.6 强制 `fix/*` 填写，归档时根因写入 `PROJECT_MAP.md` 摘要与 `SESSION_LOG.md`；③ `verification-before-done` 升 1.6 增回归用例留存与可定位报错要求；④ `research-open-source` 升 1.3、`freezing-spec` 升 1.2、`writing-task-cards` 升 1.5 固化依赖选择顺序（原生 > 标准库 > 小型库 > 重型框架）、体积与传递依赖登记、修 Bug 不新增依赖；⑤ `doctor` 对 `AGENTS.md`（>200 行）、单个 `SKILL.md`（>150 行）、`orchestrate.ps1`（>2500 行）打印 `[WARN]`，`collect` 对单任务改动超 8 文件或 400 行打印 `[BUDGET]`，均不阻断且不改 9 项计数；未新增文件与技能，模板保持 41 文件。上游技能升 `v1.10.0`。

- **项目地图归档链接（D-26）**：`collect` 归档任务卡时把 `archive/<YYYY-MM>/<归档文件名>` 传给 `Update-ProjectMap`，模块登记表任务号单元格写成 `[`T01`](archive/<YYYY-MM>/<归档文件名>)` 相对链接，路径分段自动 URL 编码并额外编码括号；归档文件缺失时退回纯文本任务号。模板与项目 `docs/PROJECT_MAP.md`、`WORKFLOW_REF.md`、`docs/小白操作手册.md`、`references/protocol-details.md`、`README.md` 同步，上游技能升 `v1.11.0`。
- **存量项目规则升级模式（D-27）**：`init-project.ps1` 新增 `-UpgradeRules` 开关，把已存在且与最新模板不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下脚本/钩子/技能库、`docs/WORKFLOW_REF.md`）先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖，内容一致打印 `[LATEST]` 跳过；`context/` 与需求、契约、调研、项目地图、验收复盘、参考资料索引、已有用户文档不覆盖；`.gitignore`、`.gitattributes`、两份共享文档仍走无损合并；`-Force` 保持全量重置且优先。上游技能升 `v1.12.0`。
- **冗余清理扩展（D-28）**：参照电商总控工作台 GC 实践，`orchestrate.ps1` 顶部新增 5 个配置：`$GcLegacyBuildPatterns`（默认 `dist-*`、`build-*`，支持通配符，不含通配符时目录自身作为候选）、`$GcKeepBuildPaths`（当前构建保留路径，含父子包含保护，父目录不再被缓存规则整项回收）、`$GcReleaseDirPrefix`（默认 `release-v`，保留最高版本/最新修改/`package.json` 的 `build.directories.output`/前缀+当前版本）、`$GcTempWorkspaceDir`（默认空；仅回收临时区超期且无 `.git` 旧目录与本仓库注册的干净旧 worktree，脏或无法核验的进 `[KEEP]`）、`$GcRootTestFilePatterns`（默认空；只匹配仓库根目录 ignored 超期文件）；所有新目标仍须满足 ignored + 无 tracked + 超期，按规范化全路径去重，目录联接跳过。上游技能升 `v1.13.0`。
- **合并后分支清理、派发并行校验与老项目偏离自检（D-29）**：① `orchestrate.ps1` 新增 `Remove-TaskBranchArtifacts`，`collect` 第 `[6/6]` 步与 `drop` 共用：移除沙盒、`git worktree prune`、删除本地分支并复核、`origin` 存在且远端有同名分支时 `git push origin --delete`，输出 `[CLEAN]`/`[WARN]`；`dispatch` 遇「分支存在但无沙盒」直接 `BLOCKED` 并提示先 `drop`，沙盒已存在提示复用；② 新增 `Write-ParallelPlanReport` 与 `Get-WhitelistOverlap`：`dispatch` 派发前输出 `[PARALLEL]` 可并行数与波次，或 `[SERIAL]` 逐波列出串行原因（重叠文件）与拆分建议；`sync` 待派发提示写清 READY 数量与并行校验入口；③ `doctor` 新增多端入口指针漂移 `[WARN]`（不计入 9 项）；④ `init-project.ps1` 新增第 `[3/6]` 步老项目偏离自检（旧 AGENTS.md/入口指针未含本流程规则、main 历史直提业务文件、非规范分支与残留任务分支、`core.hooksPath` 被替换、旧规则文件残留、初始化前未提交改动）并打印 loop 闭环指引。上游技能升 `v1.14.0`。
- **编码节俭与审查纪律（D-30，吸收 ponytail 适用点）**：① `AGENTS.md` 编码底线第 2 条扩写「对方案偷懒，对阅读不偷懒」，要求先读清调用链再动手、汇报写明跳过项与风险，有意简化写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释；② `verification-before-done` 升 1.7：`review_notes` 必须按四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）书写，上一轮被拒的发现连理由传给下一轮审查，代码质量检查核对 `SHORTCUT` 注释；③ `writing-task-cards` 升 1.6：`review_required` 说明补四要素；④ `collect` 门禁 2.5 缺四要素标签打印 `[WARN]` 不阻断，`dispatch` 口令提示四要素；⑤ `docs/04_REVIEW.md` 新增第五节技术债台账，收尾用 `git grep -n "SHORTCUT:"` 汇总。上游技能升 `v1.15.0`。
- **SESSION_LOG 反引号转义修复（D-31）**：`Update-SessionLog` 的 `verify_cmd` 由单反引号改为双反引号转义（与同行 `main` 写法一致），消除 PowerShell 双引号 here-string 把反引号加 `v` 解释成垂直制表符控制字符的问题，之后每次 `collect` 写出的 `context/SESSION_LOG.md`「验证结果」行不再需要手工修正。上游技能升 `v1.15.1`。

## 2. 当前存在的问题与待办
- **真实业务全流程未跑**：`dispatch` 与 `collect` 的门禁已用临时任务卡双向实测（候选不足拦截退出码 1、三候选放行退出码 0，沙盒与分支已清理），仍未用真实业务任务跑通端到端。
- **配套文档已建初版**：`README.md` 与 `docs/小白操作手册.md` 已随首次发布建立，并各含一个 `AUTO-USER-DOCS-*` 自动汇总标记区块，由 `collect` 根据 `docs/user-docs/` 分片自动重写；禁止手改区块，也不要再把两份共享文档写进任务白名单。
- **技能缺自动化行为测试**：技能写得对不对只能人工读。已记在 `.ai/skills/INDEX.md` 的缺口表中，参考 `superpowers-evals` 思路，当前无对应宿主，暂不引入。
- **业务需求尚未启动**：`docs/01_INTENT.md`、`docs/02_SPEC.md` 仍为骨架，`docs/tasks/` 无活跃任务。
- **参考资料落盘靠会话遵守**：`doctor` 只校验 `docs/references/INDEX.md` 存在与索引表头，不校验每份资料是否完整、准确或已全部登记。
- **定位留痕与体量提醒的边界**：`fix/*` 的 `repro_cmd`、`root_cause` 只校验非空，根因实质正确性由主会话收尾抽查；`[WARN]` 与 `[BUDGET]` 只提醒不阻断，阈值在 `orchestrate.ps1` 顶部 `$Budget*` 变量调整。
- **项目地图归档链接边界**：只对之后新归档的任务行生成链接，历史行保持纯文本任务号；归档文件被手工删除时链接失效；普通文件名与带空格括号文件名的 URL 编码链接均已在临时仓库实测通过。
- **规则升级边界**：`-UpgradeRules` 只覆盖流程约束文件并先备份到 `.ai/logs/backup-*`（7 天后由 `gc` 回收）；规则文件里若有项目自定义补充，需从备份手工合并；`context/` 与业务文档不会自动升级。
- **过期清理边界**：只回收被 `.gitignore` 忽略、未被 Git 跟踪且超期的文件，目录按内部最新文件时间判断；旧构建、旧安装包、临时区与根目录测试产物默认只启用通用低风险项，系统临时区与根目录测试文件通配符默认关闭需按项目配置；`$GcTempWorkspaceDir` 指向多项目共用目录时会清掉其中超期的非 Git 目录，只应配置本项目专用临时区；`-UpgradeRules` 覆盖规则文件会覆盖项目在顶部做的 GC 定制，需从备份合并；`doctor` 只提醒不阻断，保留期默认 7 天（`$GcRetentionDays`）。

## 3. 需要用户提供 / 决策什么
- 暂无待决策项。下一个业务需求提出时，按四步启动流走，技能会自动接力。

## 4. 下一步要做什么
1. 开工例行：`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync`（新环境加跑 `doctor`）。
2. 新需求先读 `.ai/skills/INDEX.md`，按 S1 到 S5 顺序执行；任一阶段被拦先读 `diagnosing-flow`。
3. 调研客观指标统一用 `research-probe.ps1` 采集，人工只补五行判断；契约冻结按 `freezing-spec` 填完 `docs/02_SPEC.md` 后提交再拆卡。
4. 主会话直接提交到 `main` 后必须运行 `orchestrate.ps1 tag` 收尾，未打 tag 不得宣布完成。
5. 磁盘或临时文件占用变大时，先跑 `orchestrate.ps1 gc` 看清单，确认无误再加 `-Apply` 清理。

## 5. 当前进度总览
- **研发框架与跨 Agent 闭环**：`100%`（已就绪并通过隔离验证）
- **多会话并行规范**：`100%`（AGENTS.md 第四节 + 脚本三项机制）
- **流程技能库与接力契约**：`100%`（6 个技能 + 索引 + S1 到 S5 串联 + S0 诊断技能）
- **开源调研阶段与结构门禁**：`100%`（模板、RC-01、候选数量校验、采集脚本、doctor 第 7 至第 9 项）
- **骨架模板化（loop 技能回灌）**：`100%`（`templates/` 与本项目同源，技能现为 `v1.15.1`，新项目 41 文件部署实测 + 全链路冒烟通过）
- **存量项目规则升级模式**：`100%`（`-UpgradeRules` 备份后覆盖关键规则文件、业务数据保留、重复执行幂等，已临时仓库实测）
- **冗余清理扩展（旧构建/旧安装包/临时区/根目录测试产物）**：`100%`（5 个 `$Gc*` 配置项生效，保留与跳过边界已临时仓库端到端实测 0 失败）
- **版本闭环与派发门禁**：`100%`（`collect` 同提交写版本并打 tag、`tag` 命令、配置/契约/依赖门禁，均已临时仓库实测）
- **抗压缩与热状态一致性**：`100%`（压缩恢复规程写入 `AGENTS.md`；doctor 第 9 项校验 `CURRENT.md`、`README.md` 版本号与主干最高 tag 一致，正反与无 tag 跳过实测）
- **垃圾回收与磁盘治理**：`100%`（`gc` 预览/执行 + `sync`/`dispatch`/`collect` 自动回收 + `doctor` 残留 `[WARN]` + 活跃资源与未合并分支保护；覆盖 31 类缓存/临时目录与 15 类临时文件、旧构建、旧安装包、根目录测试产物、系统临时区旧目录与外部旧沙盒，联接/符号链接拒绝穿越；当前构建父子包含保护与旧安装包保留规则已临时仓库实测 0 失败）
- **配套文档规范（README / 小白操作手册）**：`100%`（规则已写入 `AGENTS.md` 与 S4 技能；首版 `README.md` 与 `docs/小白操作手册.md` 已建立）
- **用户文档分片与并行解耦**：`100%`（分片目录 `docs/user-docs/`、任务卡 `user_doc` 必填、`dispatch`/`collect` 双向拦截、`collect` 自动汇总并同提交落 `main`，已端到端实测）
- **外部参考资料落盘**：`100%`（`docs/references/` 与 `INDEX.md`、红线 8、主会话第 0 步与各阶段按需查阅、doctor 第 6 项索引校验，已临时仓库实测并随 `v1.0.17` 发版）
- **定位提速与轻量化护栏**：`100%`（`fix/*` 门禁 2.6 强制复现命令与根因、根因自动进项目地图与会话日志、依赖体积约束、`doctor` 体量 `[WARN]` 与 `collect` `[BUDGET]`，已在临时仓库实测）
- **项目地图归档链接**：`100%`（`collect` 自动把任务号写成指向归档任务卡的相对链接，路径分段 URL 编码且括号额外编码，普通文件名与带空格括号文件名已临时仓库实测）
- **GitHub 公开发布**：`100%`（`JiaYuan-Wu/cross-agent-doc-loop`，根目录为项目骨架，`docs/skills/cross-agent-doc-loop/` 为技能包副本，`context/` 已脱敏）
- **合并后分支清理与派发并行校验**：`100%`（`collect`/`drop` 清理沙盒+本地分支+远端同名分支+prune，`dispatch` 输出 `[PARALLEL]`/`[SERIAL]` 并行校验，`init-project.ps1` 老项目偏离自检与 loop 闭环指引；临时仓库 24 项断言全过）
- **编码节俭与审查纪律（ponytail 适配）**：`100%`（`review_notes` 四要素、被拒理由传递、`SHORTCUT` 技术债台账、多端入口指针漂移告警已落地并实测）
- **业务功能开发**：`0%`（等待首个需求启动）

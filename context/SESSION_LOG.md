# SESSION_LOG — 跨 Agent 开发与交接流水账

> 按时间倒序记录。每次有效开发、排障或 `collect` 归档收尾时追加一条，确保任何新打开的 Agent 都能快速回溯脉络。

## 2026-12-31 | Agent: WorkBuddy | 修复 Update-SessionLog 反引号转义缺陷（verify_cmd 控制字符）
- **改动摘要**：① 根因：`templates/.ai/scripts/orchestrate.ps1` 的 `Update-SessionLog` 在双引号 here-string 里把行内代码 `verify_cmd` 写成单反引号，PowerShell 把反引号加 `v` 当转义符输出垂直制表符（0x0B），每次 `collect` 后 `context/SESSION_LOG.md` 的「验证结果」行都被写坏需手工修正；② 修复：改为双反引号转义（与同行的 `main` 写法一致），并扫描脚本全部双引号 here-string 确认仅此一处；③ 同步：上游 `SKILL.md` 升 `v1.15.1`（对应项目 `v1.0.25`）、模板决策追加 D-30，项目 `.ai/scripts/orchestrate.ps1`、`docs/skills/` 副本（重建并脱敏）、`README.md`、`context/CURRENT.md` 更新，项目决策追加 D-31。
- **验证结果**：临时仓库端到端实测 8 项断言全过：`collect T01` 成功；`context/SESSION_LOG.md` 控制字符计数 0；行内 `verify_cmd` 与 `main` 反引号完整；无垂直制表符（0x0B）；`doctor` 9 项 PASS；脚本 UTF-8 BOM 与语法校验 0 错误；测试目录与脚本已清理。
- **遗留 / 下一步**：历史已手工修正的日志行不自动重写；旧项目日志若仍残留控制字符手工替换该行即可，新 `collect` 不再复现。

## 2026-12-31 | Agent: WorkBuddy | 吸收 ponytail 编码节俭与审查纪律（四要素 review_notes、SHORTCUT 技术债台账）
- **改动摘要**：① 模板优先：`AGENTS.md` 编码底线标题补入 ponytail，第 2 条补「对方案偷懒，对阅读不偷懒」（先读清调用链再动手、汇报写明跳过项与风险、有意简化写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释），第七节复盘用 `git grep -n "SHORTCUT:"` 登记技术债；`verification-before-done` 升 1.7（核心原则补「少写代码不等于少读代码」；第 4 步 `review_notes` 四要素；被拒发现连理由传给下一轮审查；代码质量核对 `SHORTCUT` 注释）；`writing-task-cards` 升 1.6（`review_required` 说明补四要素）；`docs/04_REVIEW.md` 新增第五节技术债台账；`INDEX.md` 升 1.9；`docs/WORKFLOW_REF.md` 与 `references/protocol-details.md` 同步；模板决策 D-29；② 脚本：`collect` 门禁 2.5 对 `review_notes` 缺四要素标签打印 `[WARN]` 不阻断，`dispatch` 审查提示补四要素写法；③ 文档同步：上游 `SKILL.md` 升 `v1.15.0`（对应项目 `v1.0.24`），项目 `README.md`、`docs/小白操作手册.md`、`AGENTS.md`、`docs/WORKFLOW_REF.md`、`docs/04_REVIEW.md`、`.ai/skills/` 三文件、`docs/skills/` 副本（重建并脱敏）更新，项目决策追加 D-30。
- **验证结果**：临时仓库端到端实测：① 初始化 41 文件 + `doctor` 9 项 PASS；② `review_required: true` 任务 `review_notes` 仅写「已审查」时 `collect` 合并成功并打印 `[WARN] 任务 T01 的 review_notes 缺少四要素中的: 做什么、哪里错、怎么修、不修会怎样`；③ `review_notes` 按四要素书写时不打印该 `[WARN]`；④ `dispatch` 派发口令包含四要素提示；⑤ 两个脚本 UTF-8 BOM 与语法 0 错误；项目 `doctor` 9 项 PASS；测试目录与脚本已清理。
- **遗留 / 下一步**：四要素只做 `[WARN]` 软校验不阻断合并；`SHORTCUT` 注释依赖子会话自觉与审查抽查；多端入口指针漂移 `[WARN]` 已在上一轮落地；真实业务端到端流程仍未跑。

## 2026-12-31 | Agent: WorkBuddy | 合并后分支清理、派发并行校验与老项目偏离自检
- **改动摘要**：① 模板优先：`orchestrate.ps1` 新增 `Remove-TaskBranchArtifacts`（沙盒移除 -> `git worktree prune` -> 本地分支删除并复核 -> `origin` 存在且远端有同名分支时 `git push origin --delete`，输出 `[CLEAN]`/`[WARN]`），`collect` 第 `[6/6]` 步与 `drop` 共用；`dispatch` 遇「分支存在但无沙盒」直接 `BLOCKED` 提示先 `drop`，沙盒已存在提示复用，并新增 `Get-WhitelistOverlap` 与 `Write-ParallelPlanReport` 输出 `[PARALLEL]`/`[SERIAL]` 并行校验与串行原因；`sync` 待派发提示写清 READY 数量与并行校验入口；`doctor` 新增多端入口指针漂移 `[WARN]`（不计入 9 项）；`scripts/init-project.ps1` 新增第 `[3/6]` 步老项目偏离自检（旧 AGENTS.md/入口指针未含本流程规则、main 历史直提业务文件、非规范分支与残留任务分支、`core.hooksPath` 被替换、旧规则文件残留、初始化前未提交改动）并打印 loop 闭环指引；② 文档同步：上游 `SKILL.md` 升 `v1.14.0`，模板 `AGENTS.md`、`WORKFLOW_REF.md`、`references/protocol-details.md`、`context/CURRENT.md`、决策 D-28 同步；项目 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`.ai/scripts/orchestrate.ps1`、`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md`、`context/CURRENT.md` 更新，项目决策追加 D-29；技能副本整体重建并脱敏 `SKILL.md`。
- **验证结果**：临时仓库端到端实测 24 项断言全过：① 老项目场景：`[3/6]` 自检报告直接提交到 main 的业务文件、非规范分支 `dev`、旧版 `.cursorrules`，旧 `AGENTS.md` 被默认模式保留时提示 `[提示] 发现偏离` 并给出 `-UpgradeRules` 命令，结尾打印 `[LOOP]` 闭环；新项目初始化输出 `[PASS] 未发现老项目习惯偏离`；② 并行校验：2 个不重叠任务输出 `[PARALLEL] 并行校验通过：2 个任务最多可同时并行 2 个` 并建 2 个沙盒；2 个共享 `src/shared.txt` 的任务输出 `[SERIAL]`、`串行原因: whitelist 重叠` 并点名重叠文件；重复 `dispatch` 提示「上次可能已派发」；③ 合并清理：`collect T03` 前先把任务分支推到本地 bare 远端，合并输出 `[CLEAN] 合并后已清理: 沙盒目录、本地分支 feat/T03-shared、远端分支 origin/feat/T03-shared`，沙盒目录、本地分支与远端分支均已消失，`[DONE]` 正常打印，之后 `doctor` 9 项 PASS；④ 两个脚本 UTF-8 BOM 与 PowerShell 语法 0 错误；测试目录与脚本已清理。
- **遗留 / 下一步**：远端分支删除仅在 `origin` 存在且远端有同名分支时触发，推送失败只告警；老项目偏离自检只提示不自动清理旧文件/旧分支或改写历史；真实业务端到端流程仍未跑。

## 2026-12-29 | Agent: WorkBuddy | 垃圾回收扩展旧构建、旧安装包、根目录测试产物与系统临时区
- **改动摘要**：① 模板优先：参照 `F:\workbuddy-workspace\电商总控工作台` 的 GC 实践，`templates/.ai/scripts/orchestrate.ps1` 顶部新增 `$GcLegacyBuildPatterns`、`$GcKeepBuildPaths`、`$GcReleaseDirPrefix`、`$GcTempWorkspaceDir`、`$GcRootTestFilePatterns` 5 个配置；GC 新增旧构建产物、旧安装包目录、根目录测试产物、系统临时区旧目录与外部旧沙盒 5 类目标，全部复用「ignored + 无 tracked + 超期」前置校验、规范化全路径去重与目录联接跳过；旧安装包保留最高版本/最新修改/`package.json` 的 `build.directories.output`/前缀+当前版本；`$GcKeepBuildPaths` 含父子包含保护且缓存回收同步跳过，精确路径模式修复为匹配目录自身；外部 worktree 需在本仓库注册、干净且超期，脏或无法核验进 `[KEEP]`，含 `.git` 的其他仓库目录跳过；② 文档同步：上游 `SKILL.md` 升 `v1.13.0` 并更新大白话指令、日常规程与 changelog，模板 `AGENTS.md`、`WORKFLOW_REF.md`（配置表与规则表）、`references/protocol-details.md`、`context/CURRENT.md`、`context/DECISIONS.md` 追加 D-27 同步；项目 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`README.md`、`docs/小白操作手册.md`、`context/CURRENT.md` 更新，项目决策追加 D-28；技能副本整体重建并脱敏 `SKILL.md`。
- **验证结果**：临时仓库端到端实测 0 失败：① 初始化 41 文件 + `doctor` 9 项 PASS；② 预览与 `gc -Apply` 准确回收 14 项：外部旧沙盒 `wt-old`、旧构建 `dist-old`/`build-temp`/`backend\dist\old-lib`/`backend\dist-2024`/`backend\build`/`backend\build-2024`、旧安装包 `release-v1.0.1`/`v1.0.2`、旧临时目录 `old-session-1`、根目录测试产物 3 个与根目录 `x.tmp`；③ 保留校验全部通过：保留期内构建与测试产物、含 tracked 文件的忽略目录、非忽略目录、当前构建 `backend\dist\workbench-backend`、`release-v1.0.3` 与最高版本 `v1.0.5`、子目录同名测试文件、`docs\old.tmp`、含 `.git` 的其他仓库临时目录、目录联接及其目标、脏外部沙盒 `wt-dirty`（`[KEEP]` 提示）、最近外部沙盒 `wt-recent`；`backend\dist` 父目录未被缓存规则整项回收；④ `sync` 自动回收新增旧构建 `dist-sync-old`；⑤ 脚本 UTF-8 BOM 与语法 0 错误；测试目录与脚本已清理。
- **遗留 / 下一步**：模板默认只启用 `dist-*`、`build-*` 与 `release-v`，系统临时区与根目录测试文件通配符默认关闭，具体项目需按需配置；`$GcTempWorkspaceDir` 若指向多项目共享临时区会清掉其中超期的非 Git 目录；`-UpgradeRules` 覆盖规则文件会覆盖项目在脚本顶部的 GC 定制，需从备份合并；真实业务端到端流程仍未跑。

## 2026-12-29 | Agent: WorkBuddy | 初始化脚本新增流程规则升级模式（-UpgradeRules）
- **改动摘要**：① 模板优先：`scripts/init-project.ps1` 新增 `-UpgradeRules` 开关，对已存在且与最新模板不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下脚本/钩子/技能库、`docs/WORKFLOW_REF.md`）先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖，内容一致打印 `[LATEST]` 跳过；`context/` 与需求、契约、调研、项目地图、验收复盘、参考资料索引、已有用户文档不覆盖，`.gitignore`、`.gitattributes` 与两份共享文档继续走无损合并，`-Force` 保持全量重置且优先；② 文档同步：上游 `SKILL.md` 新增升级命令、脚本行为说明与大白话指令，模板决策追加 D-26；项目 `README.md` 与 `docs/小白操作手册.md` 补充新项目与老项目两种用法；项目决策追加 D-27；上游技能升 `v1.12.0`；③ 技能副本整体重建并脱敏 `SKILL.md`。
- **验证结果**：临时仓库端到端实测通过：① 初始化 41 文件，默认模式重跑保留被篡改的旧规则；② 加 `-UpgradeRules` 后 5 个被修改的规则文件恢复为最新模板，`AGENTS.md`、`CLAUDE.md`、`orchestrate.ps1`、`grillme/SKILL.md`、`WORKFLOW_REF.md` 哈希与模板一致，脚本 BOM 保留；备份目录包含 5 份旧文件且内容含旧标记；`PROJECT_MAP.md`、`context/CURRENT.md`、`docs/references/INDEX.md` 与 `.gitignore` 自定义行均保留；`doctor` 9 项 PASS；③ 第二次执行 `-UpgradeRules` 退出码 0，输出 23 个 `[LATEST]`、0 个 `[UPGRADE]`，备份目录数量不变；④ 临时项目、测试脚本与日志已清理。
- **遗留 / 下一步**：被覆盖的规则文件中若含项目自定义补充需从备份手工合并；备份目录会被 `gc` 按 7 天保留期回收，长期保留需手工转存；真实业务端到端流程仍未跑。

## 2026-12-28 | Agent: WorkBuddy | 项目地图任务号写入归档链接（一键回看归档任务卡）
- **改动摘要**：① 模板优先：`orchestrate.ps1` 的 `Update-ProjectMap` 新增 `$ArchiveRelPath` 参数，`collect` 归档任务卡时把 `archive/<YYYY-MM>/<归档文件名>` 传入，模块登记表任务号单元格输出 `[`T01`](archive/<YYYY-MM>/<文件名>)` 相对链接；路径分段用 `EscapeDataString` 做 URL 编码并额外编码括号，归档文件未写出时退回纯文本任务号；② 模板与说明：`templates/docs/PROJECT_MAP.md`、`WORKFLOW_REF.md`、`docs/小白操作手册.md`、`references/protocol-details.md` 同步，模板决策追加 D-25；③ 项目同步：`.ai/scripts/orchestrate.ps1`、`docs/PROJECT_MAP.md`、`docs/WORKFLOW_REF.md`、`docs/小白操作手册.md`、`README.md` 更新，项目决策追加 D-26；④ 技能副本整体重建并脱敏 `SKILL.md`，上游技能升 `v1.11.0`。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 41 文件 + `doctor` 9 项 PASS；② `fix/T01-demo` 任务 `dispatch` 与 `collect` 后，项目地图生成 `[`T01`](archive/2026-12/T01-demo.md)`，目标文件存在、状态为 `ARCHIVED` 且含根因；③ 把任务卡换成带空格与括号的 `T01-demo (1).md` 重跑，链接生成为 `archive/2026-12/T01-demo%20%281%29.md`，解码后的归档文件存在且内容正确；④ 临时仓库、沙盒与测试脚本已清理。
- **遗留 / 下一步**：历史已归档行不会自动补链接；归档文件被手工删除时链接失效；真实业务端到端流程仍未跑。

## 2026-12-28 | Agent: WorkBuddy | 定位提速与轻量化护栏（缩小范围顺序、修复根因留痕、体量预算提醒）
- **改动摘要**：① 模板优先：`diagnosing-flow` 升 1.5（实现层 bug 第 0 步先缩小范围：报错栈顶行号 → 查 `PROJECT_MAP.md` → 命中文件内搜索约 40 行 → 查最近提交与回执 → 稳定复现，再进四阶段；增全仓通读反例）；`verification-before-done` 升 1.6（保留回归用例、失败输出留首尾各 20 行、错误信息可定位与不吞堆栈、`repro_cmd`/`root_cause` 字段）；`writing-task-cards` 升 1.5（XS `fix/*` 复现要求与轻量化边界）；`research-open-source` 升 1.3（依赖选择顺序与体积数据）；`freezing-spec` 升 1.2（依赖清单增体积/传递依赖列）；② 脚本层：`collect` 增门禁 2.6，`fix/*` 缺 `repro_cmd` 或 `root_cause` 直接 `BLOCKED`；归档时根因写入 `PROJECT_MAP.md` 摘要与 `SESSION_LOG.md`；`doctor` 对 `AGENTS.md`/单个 `SKILL.md`/`orchestrate.ps1` 超预算打印 `[WARN]`，`collect` 对单任务改动超预算打印 `[BUDGET]`，均不阻断且不改 9 项计数；③ 规范层：`AGENTS.md` 红线 4 补依赖体积与修 Bug 不新增依赖，编码底线增第 5 条「报错可定位」；`WORKFLOW_REF.md` 增轻量化约定、修复要求与预算配置表；`02_SPEC.md` 依赖表增列；`protocol-details.md` 与模板决策 D-24 同步；④ 文档与账本：`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md`、`context/CURRENT.md` 更新，项目决策追加 D-25，上游技能升 `v1.10.0`，技能副本整体同步并脱敏。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 41 文件 + `doctor` 9 项 PASS、无体量 WARN；② 构造 420 行改动的 `fix/T01-demo` 任务，`HANDOVER` 缺 `repro_cmd`/`root_cause` 时 `collect` 退出码 1 且输出 `[BLOCKED]` 含两字段名；补齐后 `collect` 退出码 0，打印 `[BUDGET]` 与 `[DONE]`，生成 `v1.0.1`；③ `PROJECT_MAP.md` 摘要包含根因文本，`SESSION_LOG.md` 同时包含根因与复现命令；④ 向 `AGENTS.md` 追加 40 行、向 `diagnosing-flow/SKILL.md` 追加 30 行后 `doctor` 仍 9 项 PASS、退出码 0，并分别打印两项 `[WARN]`；⑤ 临时仓库与沙盒已清理，测试脚本已删除。项目侧待提交后跑 `doctor` 与 `tag`。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；体量 WARN/BUDGET 只提醒不阻断；根因内容准确性需主会话收尾抽查。

## 2026-12-28 | Agent: WorkBuddy | 开发测试过期文件清理增强（扩大回收范围、自动触发、体检预警、联接保护）
- **改动摘要**：① 模板优先（先改上游 `~/.agents/skills/cross-agent-doc-loop/` 再回灌项目并重建副本）：`orchestrate.ps1` 的 GC 扩充 `$GcCacheNames` 到 31 项（测试报告/覆盖率/前端缓存/临时目录），新增 `$GcFilePatterns` 15 个临时文件通配符与 `$GcProtectedRelPaths` 受保护路径；`dispatch` 末尾新增自动 GC；`doctor` 增加可回收残留 `[WARN]`（调用 `SummaryOnly`，不改 9 项判定）；目录过期时间按内部最新文件判断并跳过联接，删除前拒绝穿越目录联接/符号链接；模板 `.gitignore` 与 `init-project.ps1` 补齐常见开发测试临时产物与构建输出忽略规则；② 规范层：`AGENTS.md` 垃圾回收段、`WORKFLOW_REF.md` 配置表与回收规则表同步；③ 文档与账本：`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md`、模板决策追加 D-23、项目追加 D-24，技能升 `v1.9.0`；④ 技能副本整体重建并脱敏。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 41 文件 + `doctor` 9 项 PASS；② 构造 10 天前的过期 `dist`、`build`（内含目录联接）、`test-results`、`htmlcov`、`.pytest_cache`、`tmp` 与 `foo.tmp`，`gc` 预览列出 7 项，新鲜 `out/` 不列入；③ `doctor` 输出 `[WARN] 发现 7 项可回收...` 并仍 PASS 退出码 0；④ `gc -Apply` 清理 6 项，含联接的 `build` 被 `[KEEP]` 且外部目标目录文件完好；⑤ 新鲜 `out/`、被跟踪的 `keep.log`、`.workbuddy/old.tmp`、`docs/old.tmp`、`context/old.tmp` 均保留；⑥ 再建 10 天前的 `temp/` 运行 `sync -NoAutoMerge`，自动删除；⑦ 临时目录与测试脚本已清理。项目侧 `doctor` 9 项 PASS。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；清理仅覆盖被 `.gitignore` 忽略且超期的文件，保留期默认 7 天；含联接/符号链接的缓存目录需人工确认。

## 2026-12-26 | Agent: WorkBuddy | 外部参考资料落盘（docs/references 目录、按需查阅、缺资料禁止猜接口）
- **改动摘要**：① 模板优先（先改上游 `~/.agents/skills/cross-agent-doc-loop/` 再回灌项目并重建副本）：新增 `templates/docs/references/INDEX.md`（存放规则与资料索引表），`init-project.ps1` 必检产物增加该文件，模板 40 → 41 文件；`orchestrate.ps1` 的 `doctor` 第 6 项纳入 `docs/references/INDEX.md` 并校验「文件 | 来源」索引表头；② 规范层：`AGENTS.md` 新增红线 8，角色 A 唤醒与角色 B 状态声明补读索引，新需求启动流新增第 0 步落盘与各阶段按需查阅；`WORKFLOW_REF.md` 新增第四节；`docs/01_INTENT.md` 增「参考资料」行，`docs/02_SPEC.md` 头部加外部资料指向，模板 `context/DECISIONS.md` 追加 D-22；③ 技能层：`grillme` 升 1.2、`freezing-spec` 升 1.1、`INDEX` 升 1.7；④ 文档与账本：`README.md`、`docs/小白操作手册.md`（新增第 10 节与报错对照）、`docs/PROJECT_MAP.md`、`context/CURRENT.md` 同步，项目追加 D-23；⑤ 技能副本整体重建并脱敏 `SKILL.md`。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 41 文件 + `doctor` 9 项 PASS；② 将 `docs/references/INDEX.md` 的索引表头替换成 `name | src` 后 `doctor` 第 6 项 `[FAIL]`，提示「参考索引问题: docs/references/INDEX.md 缺少「文件 | 来源」索引表头」，退出码 1；③ 恢复模板后 `doctor` 9 项 PASS，退出码 0；④ 临时目录已清理。项目侧提交打 tag 后 `doctor` 9 项 PASS。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；参考资料落盘依赖会话遵守，`doctor` 只校验索引文件存在与表头，不校验资料内容完整准确或全部登记。

## 2026-12-26 | Agent: WorkBuddy | 审查闭环与流程分级（review_required 门禁、两阶段审查、系统化调试、规模分级）
- **改动摘要**：① 脚本层（先改上游模板再回灌项目与副本）：`dispatch` 校验任务卡 `review_required` 必须为布尔值，并在 `true` 时的派发口令追加审查提示；`collect` 新增门禁 2.5，`review_required: true` 时要求 `HANDOVER` 的 `review_spec`、`review_quality` 均为 `PASS` 且 `review_notes` 非空，否则 `BLOCKED` 并给出修复指引；② 技能层：`verification-before-done` 升 1.5（第 0 步 TDD 最小循环、第 4 步两阶段审查、HANDOVER 增加三个审查字段与硬禁项）、`diagnosing-flow` 升 1.4（实现层 bug 四阶段与连续修复 3 次上限、两条新报错对照）、`writing-task-cards` 升 1.4（`review_required` 判断标准与 dispatch 校验描述）、`INDEX` 升 1.6（三个技能版本、S4/S5 出口判据、变更记录）；③ 文档与账本：`AGENTS.md` 角色 B 回执补审查字段，`AGENTS.md` 与 `WORKFLOW_REF.md` 增 L/M、S、XS 规模分级表，任务卡与 HANDOVER 模板补 `review_required` 与三个审查字段，`WORKFLOW_REF.md` 门禁 2 补门禁 2.5，`references/protocol-details.md` 同步门禁、技能出口判据、drop/gc/tag 描述，模板追加 D-21，项目追加 D-22，`README.md` 技能包版本改为 `v1.7.0` 并补审查与分级能力行，`docs/小白操作手册.md` 增两条审查报错对照与流程分级说明；④ 技能副本整体重建并脱敏。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 40 文件 + `doctor` 9 项 PASS；② `review_required: "yes"`（非布尔）被 `dispatch` 拦截，报 `review_required 必须是布尔值 true 或 false（当前为 'yes'）`，退出码 1；③ `review_required: true` 的 T01 派发成功且口令带审查提示；沙盒提交后 `collect T01` 因审查记录缺失被 `BLOCKED` 并给出补写指引，`main` 未变动；补齐 `review_spec`、`review_quality` 为 `PASS` 与 `review_notes` 后 `collect T01` 全流程通过并打 `v1.0.2`，沙盒清理；④ `review_required: false` 的 T02 无审查字段仍直接通过并打 `v1.0.3`，`doctor` 9 项 PASS；⑤ 临时仓库与沙盒已清理。项目侧提交打 tag 后 `doctor` 9 项 PASS。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；`review_notes` 语义质量依赖主会话收尾抽查；无 LICENSE 与拆分 `orchestrate.ps1` 仍为观察项。

## 2026-12-26 | Agent: WorkBuddy | 破坏性操作安全边界（drop 二次确认、清理去强制、孤儿沙盒先核验）
- **改动摘要**：① 脚本层（先改上游模板再回灌项目与技能副本）：`drop` 销毁前盘点沙盒 `git status --porcelain`、`main..HEAD` 与 `feat/*`、`fix/*` 分支未合并提交，有风险或无法核验时要求输入完整指令 `DROP <Txx>`，无风险保留一次 `y`，输入不匹配则零删除退出；`Remove-WorktreeSafely` 拆出 `Remove-JunctionLinks`，默认不带 `--force` 并返回移除结果，仅 `collect` 与确认后的 `drop` 强制移除；`gc` 回收孤儿沙盒前核验 `.git` 可解析且工作区干净，无法核验或有改动一律 `[KEEP]` 并写明原因；`gc -Apply` 的 worktree 回收改走 `Remove-WorktreeSafely -Force`，跳过项在无目标时也打印明细；② 修复过程中发现 `git branch --list` 的 `+` 前缀导致分支名带 `+ ` 使 `git branch -D` 静默失败，改为正则剥离 `*`/`+`/空格；③ 文档与账本：`WORKFLOW_REF.md`、`AGENTS.md` 本地垃圾回收段、项目 `docs/小白操作手册.md`（gc 与 drop 说明）、模板 `context/DECISIONS.md` 追加 D-20、项目追加 D-21，上游技能升 `v1.6.0`，`README.md` 技能包版本改为 `v1.6.0`；④ 技能副本整体重建并脱敏。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 40 文件 + `doctor` 9 项 PASS；② 干净沙盒 `drop` 输入 `n` 保留、输入 `y` 清理；脏沙盒唯一输入 `y` 被拒并列出 `?? dirty.txt`，输入 `DROP T02` 后销毁；有未合并提交的沙盒仅输入 `y` 被拒，输入 `DROP T03` 后沙盒与分支均删除；无沙盒仅有未合并分支 `feat/T04-orphan` 同样先拒后删；③ `drop` 后确认 `fix/*` 与 `feat/*` 分支不残留，修复前 T03/T09/T11 分支因 `+` 前缀残留，修复后 T11 复测分支与沙盒全部清理；④ `gc` 预览把无 `.git` 的 T05 标为「孤儿沙盒无法核验未提交改动，保留待人工确认」，把脏孤儿 T12 标为「有 1 项未提交改动，保留待人工确认」，干净孤儿 T07 与废弃沙盒 T08、T14 均成功回收；⑤ Junction 保护实测：主仓库外共享目录通过 `node_modules` Junction 挂入 T13、T14，`drop` 与 `gc -Apply` 清理后共享目录 marker 文件仍存在；⑥ `tag` 两条路径复测：首次 `tag` 提交同时暂存 `CURRENT.md` 与 `README.md` 并打 `v1.0.1`，手动把 `CURRENT.md` 改为 `v1.0.2` 后再运行 `tag` 只提交 `README.md` 并打 `v1.0.2`，两次结束后工作区均干净、`doctor` 9 项 PASS；⑦ 临时仓库、共享目录与全部沙盒已清理。项目侧提交打 tag 后 `doctor` 9 项 PASS。
- **遗留 / 下一步**：第二轮「审查闭环与流程分级」（`review_required` 门禁、`verification-before-done` 1.5、`diagnosing-flow` 1.4、规模分级）尚未开始；真实业务端到端流程仍未跑。

## 2026-12-24 | Agent: WorkBuddy | 最终收尾优化（04_REVIEW 模板、版本防漂移、技能索引深度校验、SESSION_LOG 软提醒、老项目标记补齐）
- **改动摘要**：① 模板优先（先改上游 `~/.agents/skills/cross-agent-doc-loop/` 再回灌项目并重建副本）：新建 `templates/docs/04_REVIEW.md` 验收复盘模板并纳入 `init-project.ps1` 必检产物与 `doctor` 第 6 项必备路径，模板 39 → 40 文件；`Update-CurrentVersionFile` 同步改写 `README.md` 的「当前版本：`vX.Y.Z`」行，`collect` 与 `tag` 收尾提交一并暂存 `README.md`，`doctor` 第 9 项追加校验 `README.md` 版本与主干 tag 一致；`doctor` 第 8 项解析 `INDEX.md` 技能清单表，校验 `SKILL.md` 版本与登记一致、技能必须登记、`next` 目标存在；`doctor` 第 5 项对 `SESSION_LOG.md` 超 300 行输出 `[WARN]`；`.gitattributes` 统一 `* text=auto` 且老项目增量补齐；`init-project.ps1` 对已存在的 `README.md` / `docs/小白操作手册.md` 缺自动汇总标记时无损追加标记区块；② 文档与账本：`SKILL.md` 升 `v1.5.0`、`references/protocol-details.md`、`WORKFLOW_REF.md`、`AGENTS.md` 第七节与版本说明、模板 `context/DECISIONS.md` 追加 D-19；项目 `README.md` 修正陈旧版本号（`v1.0.12` → `v1.0.14`、技能 `v1.3.0` → `v1.5.0`）与「39 个文件」描述，`docs/小白操作手册.md` 同步文件数与新增报错对照行，`context/CURRENT.md` 刷新热状态，追加决策 D-20；③ 技能副本整体重建并脱敏。
- **验证结果**：临时仓库端到端实测通过：① 全新项目 `init-project.ps1` 部署 40 文件 + `doctor` 9 项 PASS；② 首版 `tag` 生成 `chore(release)` 并打 `v1.0.1`，随后提交带「当前版本：`v1.0.0`」的 `README.md` 再运行 `tag`，`README.md` 与 `context/CURRENT.md` 同提交更新为 `v1.0.2`，`doctor` 第 9 项显示「v1.0.2 与主干最高 tag 一致（context/CURRENT.md 与 README.md）」；③ doctor 反向用例全部命中并给出修复建议：`README.md` 版本改为 `v1.0.0` → `[FAIL] README.md 当前版本(v1.0.0)与主干 tag(v1.0.2) 一致`；`grillme` 版本改为 1.9 → `版本不一致（INDEX 登记 1.1，SKILL.md 为 1.9）`；`next` 改为 `ghost-skill` → FAIL；新增未登记技能目录 → `未登记在 INDEX.md 技能清单表中; 索引登记 6 个，实际目录 7 个`；`SESSION_LOG.md` 补至 313 行 → 仅输出 `[WARN]` 且 `doctor` 退出码 0；④ 老项目增量升级：已有 `.gitattributes` 只补 `* text=auto`、已有 `README.md` 追加自动汇总标记且保留原内容，`doctor` 9 项 PASS；⑤ 临时目录与测试仓库已清理。项目侧 `doctor` 在提交打 tag 后 9 项 PASS。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；LICENSE、拆分 `orchestrate.ps1` 等仍为观察项。

## 2026-12-24 | Agent: WorkBuddy | 门禁与健壮性收敛（空串绕过漏洞、doctor 用户文档预检、外部命令统一包裹）
- **改动摘要**：① 脚本层（先改上游模板再回灌项目与技能副本）：`Get-TaskUserDoc` 把显式空串与缺失字段统一返回空串交由 `dispatch` 拦截，修复 `"user_doc": ""` 被当作 `N/A` 绕过的漏洞；`doctor` 第 6 项 `$requiredPaths` 纳入 `README.md` 与 `docs/小白操作手册.md`，并预检两份共享文档的 `AUTO-USER-DOCS-*` 标记区块与 `docs/user-docs/` 现存分片格式（仍为 9 项体检）；`orchestrate.ps1` 内全部外部命令（`git`、`cmd /c`，含 `dispatch`/`collect`/`tag`/`drop`/`sync` 与 `Remove-WorktreeSafely`）统一走 `Invoke-QuietNative`，消除 PowerShell 5.1 `Stop` 模式下 stderr 误炸停；② 模板与文档：模板 `context/CURRENT.md` 版本行改为「首次 `tag` 后由脚本自动改写」，`WORKFLOW_REF.md` 同步 `doctor` 第 6 项与 `user_doc` 空串规则，项目 `README.md` 命令数量改为八个（补 `help`）并补 body 说明，`docs/小白操作手册.md` 报错示例改用 `<旧版本>`/`<新版本>` 占位并新增 doctor 第 6 项报错对照，`context/CURRENT.md` 清理过期版本号、「36 文件」与重复「本轮」；③ 上游技能升 `v1.4.0`（描述修正为 9 项体检），`docs/skills/cross-agent-doc-loop/` 副本重建并脱敏；④ 追加决策 D-19。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 39 文件 + `doctor` 9 项 PASS；② doctor 反向三例均 `[FAIL]` 并给出修复建议：删掉 `README.md` 的 `AUTO-USER-DOCS-README-END` 标记、放入缺「## 小白操作手册」的坏分片 `docs/user-docs/broken.md`、重命名 `README.md`，恢复后全部 PASS；③ 任务卡 `"user_doc": ""` 被 `dispatch` 拦截退出码 1，提示「缺少 user_doc 字段」；④ 修正后两张任务卡（T01 带分片、T02 填 `N/A`）同波并行派发，模拟子会话提交后 `collect T01` 自动汇总并打 tag `v1.0.1`，`collect T02` 不触发汇总并打 tag `v1.0.2`，`README.md` 仅含 T01 的功能条目；⑤ 主会话直提后 `orchestrate.ps1 tag` 自动生成 `chore(release)` 提交并打 tag `v1.0.3`；⑥ 临时仓库与沙盒、分支已清理。项目侧 `doctor` 除版本待打 tag 外全部 PASS（`orchestrate.ps1` BOM 与语法无误、CURRENT.md 55 行）。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；观察项（无 LICENSE、`SESSION_LOG.md` 无归档上限、`.gitattributes` 仅约束 `pre-commit`、拆分 `orchestrate.ps1`）按原建议本轮未改动。

## 2026-12-18 | Agent: WorkBuddy | 用户文档分片与 collect 自动汇总（修复并行白名单冲突）
- **改动摘要**：① 规范层：`AGENTS.md` 第四节第 6 条改为「共享文档禁入白名单 + 分片写作 + collect 自动汇总」，`docs/WORKFLOW_REF.md` 任务卡模板新增 `user_doc` 字段与分片模板章节，`writing-task-cards`(1.3)、`verification-before-done`(1.4)、`diagnosing-flow`(1.3)、`INDEX.md`(1.5) 同步；② 脚本层：`orchestrate.ps1` 新增 `Get-TaskUserDoc`、`Test-UserDocPathValid`、`Test-UserDocFragment`、`Update-UserDocs`；`dispatch` 拦截共享文档入白名单并校验 `user_doc` 必填 / 路径合规 / 在 `whitelist` 内；`collect` 门禁 3 拒绝共享文档、合并前预检全部分片与两处标记区块、合并后自动汇总并同提交落 `main`；③ 模板与文档：上游模板新增 `README.md`、`docs/小白操作手册.md`、`docs/user-docs/.gitkeep`（模板 36 变 39 文件），`init-project.ps1` 必备产物同步，项目与模板的 `README.md`、`docs/小白操作手册.md` 增加自动汇总标记区块，`docs/PROJECT_MAP.md` 更新；④ 上游技能升 `v1.3.0`，`docs/skills/cross-agent-doc-loop/` 副本整体重建并脱敏副本 `SKILL.md`；⑤ 追加决策 D-18。
- **验证结果**：临时仓库端到端实测通过：① `init-project.ps1` 部署 39 个文件 + `doctor` 9 项 PASS；② 两张带不同分片（`docs/user-docs/feature-a.md`、`docs/user-docs/feature-b.md`）的 READY 任务卡经 `dispatch` 分入同一波次（第 1 波并行 2 个任务），修复前因共享文档白名单重叠只能串行；③ 模拟两个子会话写分片并提交后依次 `collect T01`、`collect T02`：两次均输出 `[PASS] 用户文档分片预检通过` 与 `[USERDOC] 已汇总 N 篇用户文档分片`，`README.md` 与 `docs/小白操作手册.md` 自动汇总区块同时包含功能甲、功能乙，且两份共享文档随对应合并提交同提交落 `main`，自动打 tag `v1.0.1`、`v1.0.2`，副本分片 `docs/user-docs/*.md` 保留在仓库中；④ 反向用例全部拦截：白名单含 `README.md`、缺 `user_doc`、`user_doc` 未写入白名单、`user_doc` 路径不合规在 `dispatch` 退出码 1；分片缺「## README 摘要」时 `collect` 预检退出码 1 且 `main` 未变动；绕过 `dispatch` 手工建分支后，白名单含共享文档被 `collect` 门禁 3 拦截，白名单含 `docs/user-docs/` 分片但缺 `user_doc` 被预检拦截；⑤ `fix/*` 快速通道与纯内部任务填 `user_doc: "N/A"` 均可派发，T08 合并后不触发汇总、不改两份共享文档；⑥ 实测后 `doctor` 9 项 PASS，临时仓库与全部沙盒、分支已清理。
- **遗留 / 下一步**：真实业务端到端流程仍未跑。

## 2026-12-15 | Agent: WorkBuddy | 公开发布整理：脱敏、技能包入库与 README 初版
- **改动摘要**：① `context/` 中出现的本机路径与用户名脱敏为通用占位；② 上游技能 `cross-agent-doc-loop` 升 `v1.2.1`：`.ai/hooks/pre-commit` 的 `is_doc` 白名单与 `AGENTS.md` 红线 1 同步补入 `README.md`，修复规范要求同步写 README 与钩子拦截的冲突，模板与项目逐项 diff 同源；③ 技能包完整副本放入 `docs/skills/cross-agent-doc-loop/`（39 个文件），副本 `SKILL.md` 的初始化示例改为 `$env:USERPROFILE` 通用写法；④ 建立首版 `README.md` 与 `docs/小白操作手册.md`，更新 `docs/PROJECT_MAP.md` 与 `context/CURRENT.md`；⑤ 追加决策 D-17；提交后运行 `orchestrate.ps1 tag` 打 `v1.0.11`，并推送 GitHub 公开仓库 `JiaYuan-Wu/cross-agent-doc-loop` 的 `main` 与全部版本 tag。
- **验证结果**：用仓库内技能副本对临时目录执行 `init-project.ps1`：部署 36 个文件，`doctor` 9 项 PASS（新建无 tag 仓库第 9 项按规则跳过），`sync` 正常；临时目录已清理。提交后项目 `doctor` 复跑 9 项 PASS。
- **遗留 / 下一步**：真实业务端到端流程仍未跑；`README.md` 与 `docs/小白操作手册.md` 随后续功能同步维护。

## 2026-12-15 | Agent: WorkBuddy | 流程闭环加固（版本自动化闭环、派发门禁、契约技能、缺口回收）
- **改动摘要**：① `orchestrate.ps1`：`collect` 合并前校验 `CURRENT.md` 版本行，合并提交内同步写入下一 tag 并打同号 tag，tag 失败报错退出且不打印 `[DONE]`；新增 `tag` 命令处理主会话直接提交后的版本补写与打 tag；`dispatch` 新增任务卡配置门禁（编号唯一、branch 匹配、whitelist 非空且禁通配、verify_cmd 非空、depends_on 全部已归档）、契约门禁（`02_SPEC.md` 无「待填写」且三节有内容）、循环依赖改 `BLOCKED`；② 新增 S3 技能 `freezing-spec`，阶段顺延 S1 到 S5，更新 `research-open-source`(1.2)、`writing-task-cards`(1.2)、`verification-before-done`(1.3)、`diagnosing-flow`(1.2) 与 `INDEX.md`(1.4)；③ `docs/02_SPEC.md` 模板改为依赖与许可清单；④ `AGENTS.md` 收尾增加缺口日志读取清空与 `tag` 命令使用，更新 `WORKFLOW_REF.md`、`PROJECT_MAP.md`、`ENV.md`、模板 `CURRENT.md`；⑤ 新增决策 D-16，上游技能升 `v1.2.0`。
- **验证结果**：模板优先修改后在临时仓库端到端实测：`init-project.ps1` 部署 36 文件 + `doctor` 9 项 PASS（6 技能）；未冻结 SPEC 派发被 `[BLOCKED] 契约未冻结：docs/02_SPEC.md 仍含「待填写」占位` 拦截（退出码 1）；未归档依赖、通配白名单、空 `verify_cmd`、分支编号不匹配均被配置门禁拦截（退出码 1）；合法任务派发成功（沙盒 + 会话名 `T01-冒烟任务`）；模拟子会话完成后 `collect T01` 全流程通过（白名单/验收/归档/解锁 T02/`CURRENT.md` 自动写 `v1.0.1`/打 tag `v1.0.1`/清理沙盒与分支）；`doctor` 9 项 PASS；`tag` 命令两条路径（未预写版本生成 `chore(release)` 提交并打 tag、预写版本直接打 tag）与重复运行跳过均通过；`fix/*` 豁免契约与调研门禁通过。临时仓库与沙盒已清理。
- **遗留 / 下一步**：两份使用文档仍待首个面向用户的任务产出；真实业务端到端流程未跑。

## 2026-12-15 | Agent: WorkBuddy | 上下文压缩恢复规程与 doctor 第 9 项版本号校验
- **改动摘要**：① `orchestrate.ps1` 的 `doctor` 扩为 9 项，新增 `context/CURRENT.md` 写明的版本号必须等于主干最高 `vX.Y.Z` tag；无版本 tag 的新项目跳过并 PASS，缺版本行或版本不一致均 FAIL 并给出修复建议；`help` 与结束文案同步改为 9 项；② `AGENTS.md` 角色 A 唤醒第 1 步增加「压缩或重启恢复」：先 `sync`，重读 `CURRENT.md`、`SESSION_LOG.md` 最近 2 条、任务卡 `HANDOVER`，有分歧查 `DECISIONS.md`，命中阶段重读 `SKILL.md` 全文，禁止仅凭摘要动手；角色 B 状态声明同步一句；③ `CURRENT.md` 顶部写恢复入口并写明 `v1.0.9`；`WORKFLOW_REF.md`、模板 `ENV.md`、模板 `CURRENT.md` 同步 9 项与恢复入口；④ `diagnosing-flow` 升 `1.1` 并补两条 doctor 第 9 项对照，`INDEX.md` 升 `1.3`；上游技能 `cross-agent-doc-loop` 升 `v1.1.4`；⑤ 决策账本追加 D-15。
- **验证结果**：项目内三向实测：版本不一致时 `[FAIL] context/CURRENT.md 版本号(v1.0.9)与主干 tag(v1.0.8) 一致`、退出码 1；临时改回 `v1.0.8` 后 9 项全 PASS、退出码 0；缺版本行时 `[FAIL] context/CURRENT.md 写明版本号且与主干 tag v1.0.8 一致`、退出码 1。无 tag 临时仓库（`_doc9-smoke`，已清理）9 项全 PASS，第 9 项输出「尚无版本 tag，首次发布前跳过」、退出码 0。模板与项目的 `AGENTS.md`、`WORKFLOW_REF.md`、`orchestrate.ps1`、`INDEX.md`、`diagnosing-flow` 逐项 diff 同源，脚本 BOM 与语法校验通过。
- **遗留 / 下一步**：两份使用文档仍待首个面向用户的任务产出；真实业务端到端流程未跑。

## 2026-12-15 | Agent: WorkBuddy | 版本号规则覆盖全部 main 提交
- **改动摘要**：① `AGENTS.md` 第四节第 3 条改为「每次改动必递增，主干单一来源」：主会话直接提交到 `main` 的规范、文档、配置、脚本改动，提交成功后同样取主干最高 `vX.Y.Z` 的 patch 加一打新 tag，不同内容禁止复用同一版本号，未打 tag 视为未收尾；② 角色 A 收尾步骤新增第 4 步打/核对版本 tag；③ `docs/WORKFLOW_REF.md` 版本 tag 规则同步；④ 决策账本追加 D-14（边界：只约束入库的 `main` 提交，忽略文件不升版；当前为规范约束，未加脚本门禁）；⑤ 上游技能模板同步升 v1.1.3。
- **验证结果**：模板与项目的 `AGENTS.md`、`docs/WORKFLOW_REF.md` 逐项 diff 同源；`AGENTS.md` 约 16.1 KB，未逼近 24 KB 上限；`doctor` 8 项 PASS。
- **遗留 / 下一步**：两份使用文档仍待首个面向用户的任务产出；真实业务端到端流程未跑。

## 2026-12-15 | Agent: WorkBuddy | 配套文档改为开发同步编写规范
- **改动摘要**：① `AGENTS.md` 第四节第 6 条由一句话改为硬规则：改动用户可见能力的任务卡必须把 `README.md` 或 `docs/小白操作手册.md` 写进 `whitelist` 并在同一任务内同步更新，不得集中补写；写明内容分工、触发与不触发情形、禁止项、当前业务功能为 0 时由首个面向用户的任务创建初始版本，校验由 S4 执行、暂不加脚本门禁；② `.ai/skills/verification-before-done/SKILL.md` 新增第 2.5 步配套文档核对，版本由 1.1 升至 1.2，`INDEX.md` 同步 S4 出口判据与变更记录；③ `context/DECISIONS.md` 追加 D-13；④ 上游技能 `cross-agent-doc-loop` 模板同步升 v1.1.2，模板决策账本追加 D-13。
- **验证结果**：模板与项目的 `AGENTS.md`、S4 技能、`INDEX.md` 逐项 diff 同源；`AGENTS.md` 15.7 KB 未逼近 24 KB 上限；`doctor` 8 项 PASS；`context/CURRENT.md` 在 100 行以内。本改动为规范层，未新增或修改脚本门禁。
- **遗留 / 下一步**：两份文档文件本身暂不创建，待首个面向用户的业务任务同步产出；真实业务端到端流程仍未跑。

## 2026-12-14 | Agent: WorkBuddy | 新增本地垃圾自动回收（gc）
- **改动摘要**：① `orchestrate.ps1` 新增 `gc` 命令与 `Invoke-GarbageCollection`：回收超期 `.ai/logs/*.log`（`skill-gap.log` 除外）、`backup-*`、失效 `.squash_allowlist`、孤儿与废弃沙盒、已合并且已归档分支、被 ignore 的构建缓存；新增 `$GcRetentionDays`（7 天）等 3 个可调配置；② `sync` 末尾自动执行回收（`-NoGC` 可关），空仓库 `HEAD` 视同 `main`；③ `AGENTS.md` 增加「本地垃圾回收」规程，`docs/WORKFLOW_REF.md` 增加命令行、回收规则表与配置表，`docs/PROJECT_MAP.md` 更新 `.ai/logs` 回收策略；④ 技能模板同步并升 `v1.1.1`（`SKILL.md`、`protocol-details.md`、`ENV.md`、`DECISIONS.md` D-12、`CURRENT.md`）。
- **验证结果**：临时仓库造齐六类垃圾后实测：`gc` 预览列出 6 项且不删除；`gc -Apply` 删除 6 项、失败 0 项；活跃任务沙盒 `T01`、未合并分支 `feat/T07-unmerged`、`skill-gap.log` 均保留；`feat/T08-merged` 与孤儿沙盒被回收；二次 `gc` 报「无需回收」；`sync` 静默回收无多余输出。全新项目 `init-project` 后 `doctor` 8 项 PASS，空仓库 `gc` 正常输出「工程干净」。冒烟目录与分支已清理。
- **遗留 / 下一步**：真实业务端到端与 `README.md`、`docs/小白操作手册.md` 两份文档仍待完成。

## 2026-12-12 | Agent: WorkBuddy | 把项目演进回灌进 loop 技能模板
- **改动摘要**：用户指出本项目骨架来自 `cross-agent-doc-loop` 技能，骨架级改动必须回到技能里，否则新项目初始化出来还是旧骨架。① 把本项目已验证的 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`docs/PROJECT_MAP.md`、`.ai/scripts/orchestrate.ps1`、`.ai/scripts/research-probe.ps1` 与 `.ai/skills/`（5 个技能 + 索引）整体回灌到技能 `templates/`；② 新增模板版 `docs/03_RESEARCH.md`，含登记表、复制用模板段与 `RC-00` 工程脚本运行基线课题（PowerShell 5.1 原生 / PowerShell 7.4 / Python 3.11 三方对比），保证新项目开箱即过 `doctor` 第 7 项；③ 技能 `SKILL.md` 升 `v1.1.0`，`description` 与小白速查表补调研阶段、技能库、8 项体检；④ `references/protocol-details.md` 补目录职责、8 项 doctor、`dispatch` 调研门禁、技能库接力规则与调研 8 维速查；⑤ `init-project.ps1` 增加 9 个必备产物校验与两个脚本 AST 校验，占位符替换扩到全部 `.md`；⑥ 修正 `diagnosing-flow` 中硬编码的 `<仓库根目录>`，改为 `<主仓库根>`。
- **验证结果**：在 `<临时冒烟目录>` 真实跑了一次 `init-project.ps1`：部署 35 个文件，`doctor` 8 项全 PASS（技能库识别 5 个技能），占位符全部替换成功。调研门禁双向实测：任务卡挂 `RC-99` 输出 `[BLOCKED] RC-99 未在 docs/03_RESEARCH.md 中找到` 退出码 1；改挂 `RC-00` 后自动分波建沙盒、输出会话名 `T01-调研门禁冒烟`、退出码 0。冒烟目录、Worktree 与分支已全部清理。
- **遗留 / 下一步**：技能内的行为测试仍缺（`INDEX.md` 缺口表已记）；真实业务端到端与两份使用文档待做。

## 2026-12-12 | Agent: WorkBuddy | 技能库升级为接力结构并加固调研门禁
- **改动摘要**：① 四个顺序技能补齐 `stage` / `version` / `next` 元数据，`INDEX.md` 增加「S1 到 S4 接力图 + 出口判据 + 变更记录 + 缺口记录」；② 新增 `diagnosing-flow`（S0 横切）技能，含 `dispatch` / `collect` / `pre-commit` 真实报错文案对照表与 `STALLED`、`BLOCKED` 的差异化处置；③ `research-open-source` 增加证据采集脚本用法、对比表横排硬约束、S 级豁免规则；④ 新增 `.ai/scripts/research-probe.ps1`，双路径取数（先绕代理直连，失败回退系统代理），输出可粘贴的横排对比表；⑤ `orchestrate.ps1` 新增 `Test-ResearchSection`，`dispatch` 校验候选数量 2 到 3 个、表横排、含选用结论，`doctor` 扩为 8 项并新增技能库一致性检查；⑥ 按最新采集数据回写 `RC-01`（336,457 / 155,186 / 240,126，采集时间 2026-12-12）。
- **验证结果**：`doctor` 8 项全 PASS（技能库识别 5 个技能）。`dispatch` 结构门禁双向实测：`RC-02` 单候选时输出「对比表候选不足 2 个（当前 1 个）」退出码 1；改挂 `RC-01`（三候选）后放行建沙盒、退出码 0。`research-probe.ps1` 首次实测因本地代理返回 403 全部失败，改为 `Proxy = $null` 直连后三个仓库全部成功。测试沙盒、分支、临时任务卡与 `RC-02` 段落均已清理。
- **遗留 / 下一步**：技能缺自动化行为测试，已记入 `INDEX.md` 缺口表；真实业务端到端与两份使用文档仍待完成。

## 2026-12-11 | Agent: WorkBuddy | 新增开源调研阶段与流程技能库
- **改动摘要**：按用户要求把「业务需求阶段必须调研成熟开源实现、对比 2 到 3 个方案给取舍」写入流程，并参照热门仓库结构改造项目分层。① 新建 `.ai/skills/`（`INDEX.md` + `research-open-source`、`grillme`、`writing-task-cards`、`verification-before-done` 四个 `SKILL.md`），结构借鉴 `obra/superpowers` 的技能目录与 `description` 触发条件；② 新建 `docs/03_RESEARCH.md` 调研冻结区并落 `RC-01`（superpowers / spec-kit / andrej-karpathy-skills 三方 8 维对比与取舍）；③ `AGENTS.md` 新增红线 7（非业务能力必须复用，禁止手搓）、第五节编码行为底线（吸收 Karpathy 四条）、第六节流程技能库，新需求启动流由三步改为四步串行；④ `orchestrate.ps1` 的 `dispatch` 新增调研门禁，`doctor` 扩为 7 项；⑤ 同步 `docs/WORKFLOW_REF.md`（任务卡模板加 `research_id`、新增第三节调研规范速查）与 `docs/PROJECT_MAP.md`。
- **验证结果**：`doctor` 7 项全 PASS（含新第 7 项「03_RESEARCH.md 含 RC 课题与取舍结论」）。`dispatch` 门禁双向实测：`research_id: RC-99` 不存在时输出 `[BLOCKED] 调研门禁未通过` 且退出码 1；改为 `RC-01` 后放行并正常建沙盒输出会话名 `T99-调研门禁自测`、退出码 0。测试沙盒、分支与临时任务卡均已清理。
- **遗留 / 下一步**：仍需用真实业务任务跑通 dispatch→自动合并→collect 全流程；`README.md` 与 `docs/小白操作手册.md` 待随首个业务需求产出。

## 2026-12-11 | Agent: WorkBuddy | 并行机制落地到调度脚本
- **改动摘要**：经 GrillMe 拷问与大白话复述确认后，改造 `orchestrate.ps1` 落地三项机制。① 新增 `Get-TaskFiles`/`Get-ParallelGroups`，`dispatch` 按白名单重叠与 `depends_on` 贪心分波，同波并行建沙盒并输出 `T<编号>-<任务目标>` 会话名；② `sync` 巡检发现 `READY_FOR_MERGE` 且主仓库干净时自动 `collect`，`collect`/`drop` 末尾 `sync` 带 `-NoAutoMerge` 防递归；③ `collect` 提交成功后 `New-VersionTag` 取主干最高 tag 的 patch 加一。新增 `NoAutoMerge` 开关与 `Invoke-AutoMergeReady`。同步更新 `docs/WORKFLOW_REF.md` 命令表与健壮性约定。
- **验证结果**：脚本 UTF-8 BOM 与语法通过；分组算法自检（T01/T02 重叠错波、T03 依赖 T01 错波、循环依赖告警不重复不死循环）；tag 递增在隔离仓库验证混排取最高 v2.3.4→v2.3.5；help/sync/dispatch/doctor 退出码均 0。按用户要求只验逻辑，未造真实任务端到端。版本升至 v1.0.2。
- **遗留 / 下一步**：尚未用真实任务卡端到端验证 dispatch→自动合并→collect 全流程；`README.md` 与 `docs/小白操作手册.md` 待随开发产出。

## 2026-12-11 | Agent: WorkBuddy | 会话命名格式精简与版本升级
- **改动摘要**：按用户要求，会话命名格式由 `session-T<编号>-<任务目标>` 精简为 `T<编号>-<任务目标>`（去掉 `session-` 前缀），示例同步改为 `T01-并行派发引擎`、`T02-小白操作手册`。同步更新 `AGENTS.md` 第四节与 `context/DECISIONS.md` D-07。版本 tag 由 `v1.0.0` 升至 `v1.0.1`。
- **验证结果**：命名格式在规范源头与决策账本两处一致，无残留旧格式。
- **遗留 / 下一步**：用户已选 B 方向，下一步就「把自动并行拉起、自动打 tag、检测即自动合并落地到脚本」启动 GrillMe 拷问。

## 2026-12-10 | Agent: WorkBuddy | 写入多会话并行开发规范至项目宪法
- **改动摘要**：经 4 轮 GrillMe 拷问（含动手前大白话复述确认）后，在 `AGENTS.md` 新增第四节「多会话并行开发规范（全局强制）」，定义六项规矩：会话命名 `session-T<编号>-<任务目标>`、无冲突任务并行派发与冲突判定、版本号只认 main 主干（git tag 从 v1.0.0 起、每次合并自动递增）、巡检检测即自动合并、GrillMe 拷问与执行前复述、两份使用文档随开发产出。原收尾复盘章节顺延为第五节。同步刷新 `context/CURRENT.md`。
- **验证结果**：`AGENTS.md` 由 7525 字节增至 9736 字节，仍在宪法 10 KB 上限内；无中文破折号；新章节完整。
- **遗留 / 下一步**：本次按用户要求只写规范、不改调度脚本。并行拉起、自动打 tag、检测即自动合并三项机制尚未在 `orchestrate.ps1` 落地，待后续另立需求实现。

## 2026-11-27 | Agent: Antigravity | 新增 DeepSeek Harness (`dsh`) 与 OpenCode 入口
- **改动摘要**：新增 `.dsh/rules/00-context.md`（DeepSeek Harness）与 `opencode.json`（OpenCode 自动注入 `context/CURRENT.md`），同步更新 `pre-commit`、`doctor` 与 `cross-agent-doc-loop` Skill（并挂载至 `.dsh/skills` 与 `.config/opencode/skills`）。
- **验证结果**：`doctor` 全项通过，`pre-commit` 放行与隔离初始化测试通过。
- **遗留 / 下一步**：等待用户提出首个业务需求，启动 `docs/01_INTENT.md` GrillMe 拷问。

## 2026-11-27 | Agent: Antigravity | 补齐国内主流 AI 编程工具多端入口
- **改动摘要**：新增 `CODEBUDDY.md`（CodeBuddy）、`QWEN.md`（Qwen Code）、`.trae/rules/project_rules.md`（Trae）、`.lingma/rules/project_rule.md`（通义灵码 / Qoder）与 `.comate/rules/project_rules.md`（文心快码 Comate），同步更新 `pre-commit`、`doctor` 与 `cross-agent-doc-loop` Skill。
- **验证结果**：`doctor` 全项通过，`pre-commit` 放行校验与隔离初始化测试通过。
- **遗留 / 下一步**：等待用户提出首个业务需求，启动 `docs/01_INTENT.md` GrillMe 拷问。

## 2026-11-27 | Agent: Antigravity | 全量 P0/P1 精修加固（防截断、表格锚点、归档防篡改、`doctor` 体检）
- **改动摘要**：
  - 将 `AGENTS.md` 瘦身并拆出按需手册 `docs/WORKFLOW_REF.md`，消除触及 24 KB 规则上限风险，并统一 `fix/*` 小 Bug 经轻量卡走 `collect` 门禁。
  - 修复 `docs/PROJECT_MAP.md` 缺少表头与尾部追加错位问题（引入 `<!-- MAP-TABLE-START/END -->` 锚点）；清理 `docs/STATE.md` 旧版 V1/V2 遗留说明。
  - 升级 `.ai/scripts/orchestrate.ps1`：新增第 6 个只读命令 `doctor`；修复 `collect` 归档任务卡改用 `main` 冻结原文 + 沙盒 `HANDOVER`；`Update-SessionLog` / `Update-ProjectMap` 统一无 BOM UTF-8。
- **验证结果**：`doctor` 6 项通过、`sync`/`help` 正常、隔离沙盒覆盖新旧项目初始化及 `PROJECT_MAP` 插表与归档防篡改全通过。
- **遗留 / 下一步**：等待用户提出首个业务需求，启动 `docs/01_INTENT.md` GrillMe 拷问。

## 2026-11-27 | Agent: Antigravity | 建立跨 Agent `context/` 体系与 5 段式汇报规范
- **改动摘要**：
  - 新增 `context/CURRENT.md`、`context/DECISIONS.md`、`context/SESSION_LOG.md`、`context/ENV.md`，从 `.workbuddy/memory/2026-11-25.md` 迁移关键决策与坑点。
  - 在根目录新增多 Agent 入口指针：`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`.cursor/rules/00-context.mdc`，统一指向 `AGENTS.md` 与 `context/CURRENT.md`。
  - 更新 `AGENTS.md`：增加“5 段式小白友好输出规范”、开工必读 `context/` 流程、子会话 `HANDOVER.context_notes` 字段约定。
  - 更新 `.ai/hooks/pre-commit`：放行 `context/*` 与多 Agent 入口文件；在 `main` 提交 `docs/`（非仅归档场景）或 Squash 合并时，若未附带 `context/CURRENT.md` 则给出黄色提醒（软提醒放行）。
  - 更新 `.ai/scripts/orchestrate.ps1`：在 `dispatch` 口令中提示读取 `context/DECISIONS.md` / `context/ENV.md` 并填写 `context_notes`；在 `collect` 归档时自动将任务摘要与 `context_notes` 追加到 `context/SESSION_LOG.md` 并提醒更新 `context/CURRENT.md`。
- **验证结果**：见本轮提交前回归结果（`pre-commit` 钩子测试、`orchestrate.ps1` 语法与 `help`/`sync`/`dispatch` 实测）。
- **遗留 / 下一步**：等待用户提出首个业务需求，启动 `docs/01_INTENT.md` GrillMe 拷问。

## 2026-11-25 | Agent: WorkBuddy | 建立 V3 文档总线与全量门禁加固（历史摘要）
- **改动摘要**：
  - 初始化 Git 仓库与文档总线骨架（`6ced549`、`d264509`），升级调度引擎至 V3（`90e74e3`）并对齐 `AGENTS.md`（`759e71e`）。
  - 解除 `docs/STATE.md` 跟踪并把 `.workbuddy/` 加入 `.gitignore`（`7784346`），打通 `collect` + `.ai/logs/.squash_allowlist` + `pre-commit` 双向契约（`6c36593`）。
  - 完成角色 B 分支拆分与防呆修正（`99dd021`、`4e177ed`），完成 P0/P1 加固与 `.gitattributes` LF 锁定（`c2f65fa`、`f57d871`），统一大小写联动与 `collect` 信任边界（`c9d6dbe`、`1dffa92`）。
- **验证结果**：`orchestrate.ps1` 语法、PowerShell `help`/`sync`/`dispatch` 退出码及隔离仓库钩子多场景实测通过；工作区干净。
- **遗留 / 下一步**：尚未用真实业务任务卡端到端验证 `dispatch` → `collect`。

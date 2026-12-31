# DECISIONS — 关键技术决策与踩坑账本

> 只记录已实测验证的架构决策、不可违背的边界约束与历史踩坑根因，禁止粘贴大段实现代码。新增决策按时间倒序或编号追加。

## D-01：Windows PowerShell 5.1 编码与外部命令错误处理
- **结论**：`.ai/scripts/orchestrate.ps1` 必须保存为 **UTF-8 with BOM**；本机禁止直接运行 `.ps1`，统一使用 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...` 调用。
- **原因**：PowerShell 5.1 会把无 BOM 的 UTF-8 脚本按 ANSI 解析导致中文语法错乱；且在 `$ErrorActionPreference = "Stop"` 下，外部命令输出到 stderr（即使带 `2>$null`）也会被升级为终止异常，因此外部命令必须通过 `Invoke-QuietNative` 临时降级 `Continue` 执行。

## D-02：`docs/STATE.md` 与 `.workbuddy/` 不纳入 Git，跨 Agent 数据统一放 `context/`
- **结论**：`docs/STATE.md`（已通过 `git rm --cached` 解除跟踪）与 `.workbuddy/` 保留在 `.gitignore` 中；所有需要跨 Agent 共享的状态、决策、交接日志与环境速查统一放入受 Git 跟踪的 `context/`。
- **原因**：`sync` 每次刷新都会改写 `STATE.md` 时间戳，若纳入 Git 会导致 `collect` 门禁 0/1 因工作区不干净而自锁；`.workbuddy/` 则是特定工具私有目录，其他 Agent 无法读取。

## D-03：`pre-commit` 与 `collect` Squash 合并的双向契约
- **结论**：`main` 分支默认拦截所有业务代码提交；仅当 `AI_SQUASH_MERGE=1` 且 `.ai/logs/.squash_allowlist` 同时存在、且暂存路径逐行严格匹配时才放行。`.ai/hooks/pre-commit` 在 `.gitattributes` 中锁定 `eol=lf`。
- **细节约束**：
  - `orchestrate.ps1` 写 `.squash_allowlist` 时必须使用纯 LF（`WriteAllText` + `` `n ``），来源必须是门禁 3 核验过的 `git -c core.quotepath=false diff --name-only --no-renames` 真实路径（`pre-commit` 侧用 `tr -d '\r'` 兜底）。
  - 钩子用 `-z` NUL 分隔与 `--no-renames` 读取暂存区，防止空格/中文/百分号路径或重命名绕过检查；删除误提交密钥走独立放行分支，新增/修改密钥全分支拦截。

## D-04：`collect` 信任边界与任务卡交接防呆
- **结论**：`branch`、`whitelist`、`verify_cmd`、`title` 一律以 `main` 上冻结的任务卡为准，Worktree 沙盒任务卡仅允许提供 `HANDOVER` JSON。
- **细节约束**：
  - 子会话遇阻（连续 3 次失败或契约矛盾）走分支 B：`status` 设 `BLOCKED`、`mve_passed` 保持 `false`、`delivered_files` 保持数组 `[]`，**保存文件后直接退出，严禁 `git commit`**。
  - `Format-MarkdownCell` 转义竖线只能写单反斜杠 `\|`，不能写双反斜杠。

## D-05：多 Worktree 并发防冲突：`context/` 仅允许主会话或 `collect` 在 `main` 写入
- **结论**：子会话（`feat/Txx-*`）**严禁直接修改 `context/` 文件**，必须把要沉淀的经验/注意事项填在任务卡 `HANDOVER` JSON 的 `"context_notes"` 字段中；由 `orchestrate.ps1 collect` 在 `main` 合并归档时自动追加到 `context/SESSION_LOG.md`，再由主会话同步刷新 `context/CURRENT.md`。
- **原因**：若多个并行 Worktree 同时修改 `context/CURRENT.md` 或 `SESSION_LOG.md`，`collect` 合并必然冲突且会触犯文件白名单拦截。

## D-12：本地垃圾回收（gc）与自动回收策略
- **结论**：新增 `gc` 命令（默认预览、`-Apply` 执行），由 `sync` 每次巡检末尾自动执行，保留期默认 7 天；回收对象限「可再生成」或「已合并且已归档」的本地文件。活跃任务（`READY` / `WAITING` / `RUNNING` / `READY_FOR_MERGE` / `BLOCKED`）的沙盒与分支、未合并分支、`docs/`、`context/`、`docs/archive/`、`skill-gap.log` 永久保留。
- **原因**：骨架的运行产物只落在本地（日志、备份、沙盒、缓存），不清理会持续占用磁盘与系统资源；只给删除命令无法防误删，必须同时具备「保留期 + 活跃资源判定 + 预览开关 + 失败不中断」四道约束。
- **细节约束**：
  - 只在 `main` 主仓库执行，沙盒内（`.git` 为文件）拒绝运行；空仓库首次提交前 `HEAD` 视同 `main`。删除沙盒走 `git worktree remove --force` 并补 `git worktree prune`，删除分支走 `git branch -d`。
  - 构建缓存仅当已被 `.gitignore` 忽略时才回收，tracked 目录一律不碰；未注册的 `../<repo>-wt-Txx` 目录必须含 `.ai/scripts/orchestrate.ps1` 才认定为本骨架产物。
  - `sync -NoGC` 可关闭当次自动回收；`gc` 与 `gc -Apply` 的语义在所有文档、`help` 与提示中保持一致。

## D-11：loop 技能是项目骨架的上游单一来源，骨架改动先改模板再回灌
- **结论**：`cross-agent-doc-loop` 技能（`~/.agents/skills/cross-agent-doc-loop`，经 `~/.workbuddy/skills/` 软链加载）是本项目骨架的上游来源。凡是骨架级改动（`AGENTS.md`、`.ai/scripts`、`.ai/hooks`、`.ai/skills`、`docs` 模板、`init-project.ps1`），必须先在技能 `templates/` 内改完，用临时目录跑通 `init-project.ps1` 与 `doctor`，再回灌到项目；禁止只改项目单侧。
- **原因**：只改项目会让新项目初始化出来仍是旧骨架，形成「本项目有调研门禁，新项目没有」的分裂。本次已按此路径完成回灌并端到端实测。
- **细节约束**：
  - 技能 `templates/docs/03_RESEARCH.md` 内置 `RC-00` 工程脚本运行基线课题，保证新项目开箱即过 `doctor` 第 7 项；课题写的是「PowerShell 5.1 原生 vs PowerShell 7.4 vs Python 3.11」的真实取舍。
  - `init-project.ps1` 增加部署完整性校验（9 个必备产物）与 `orchestrate.ps1`、`research-probe.ps1` 的 AST 语法校验，占位符替换范围由 `context/*.md` 扩到全部 `.md`。
  - 模板与项目内的技能文档禁止出现具体项目绝对路径，统一写 `<主仓库根>`。
  - 技能版本独立演进（当前 `v1.1.0`），与项目 tag 各自独立；每次回灌要在 `SKILL.md` 文末变更记录追加一行。

## D-10：技能库接力契约、调研结构门禁与证据采集脚本
- **结论**：技能从「扁平清单」升级为「按 `stage` 接力的流水线」，新增 `diagnosing-flow` 作为横切诊断技能；调研门禁从「编号能否命中」升级为「段落结构是否合规」；客观证据改由脚本采集。
- **原因**：
  1. 扁平静态清单只解决「有没有技能」，解决不了「下一步该读谁」。实测中读技能不读技能、中途跳步的根因，就是没有显式交接契约。
  2. 旧门禁只做子串匹配，写一句「见 RC-xx」即可通过，属于假门禁。用户的原始要求是对比 2 到 3 个方案，这条必须能被脚本判定。
  3. 手抄 Star 与 License 既慢又容易抄错，且仓库会改名迁移（本轮实测 `forrestchang/andrej-karpathy-skills` 已 301 迁移到 `multica-ai`），手工维护必然失准。
- **细节约束**：
  - `Test-ResearchSection` 用 `(?ms)^##\s+<RC>\b(.*?)(?=^##\s|\z)` 提取段落；候选数量按段内第一条含 `:---` 的表格行竖线数减 2 得出，因此对比表必须「维度在行、候选在列」。
  - 候选数量合法区间为 2 到 3。少于 2 或超过 3 都拦截，`- **调研深度**：S` 时豁免。
  - 缺 `Plan B` 只打 `[WARN]`，不阻断派发，避免把软要求做成硬摩擦。
  - `research-probe.ps1` 必须走「先 `Proxy = $null` 直连，失败回退 `Invoke-RestMethod`」的双路径：本机环境有 `HTTP_PROXY=http://127.0.0.1:xxxxx`，直连可用，走代理会被拦截返回 403。
  - `research-probe.ps1` 同样需要 UTF-8 BOM，否则 PowerShell 5.1 会把中文按 ANSI 解析。
  - `doctor` 第 8 项要求「INDEX 中 `](xxx/SKILL.md)` 链接数」等于「`.ai/skills/` 下目录数」，且每个 `SKILL.md` 必须有 `name`、`description`、`stage`、`version`、`next` 五个字段。

## D-09：流程分层加载（技能库）与开源调研硬门禁
- **结论**：执行细节从 `AGENTS.md` 拆到 `.ai/skills/`，采用「目录 + `SKILL.md` + YAML `description` 触发条件 + `INDEX.md` 索引」的结构（借鉴 `obra/superpowers`，MIT）；同时新增 `docs/03_RESEARCH.md` 作为调研冻结区，由 `dispatch` 与 `doctor` 双重校验。
- **原因**：`AGENTS.md` 持续加条款会逼近 24 KB 截断上限，一旦截断所有 Agent 都读不到后半段规则。按需加载让主宪法只保留红线，细节在命中触发条件时才读全文。调研门禁的动因是「非业务通用能力被手搓」，这类返工无法靠提醒解决，只能靠脚本物理拦截。
- **三方对比依据（RC-01）**：`obra/superpowers`（336,173 Star / MIT / 当日活跃）仅借鉴技能结构；`github/spec-kit`（155,055 Star / MIT / 需 Python 3.11 + PowerShell 7）仅借鉴阶段产物固化；`multica-ai/andrej-karpathy-skills`（原 `forrestchang`，239,996 Star / **无 License** / 2026-04-20 后无更新）仅吸收其四条行为约束，不复制原文。三者均不整体安装，原因是宿主绑定与运行环境冲突。
- **细节约束**：
  - `dispatch` 门禁三种豁免：`branch` 为 `fix/*`、`research_id` 显式填 `"N/A"`、任务卡 `status` 非 `READY`。
  - `research_id` 命中判定用 `[regex]::Escape` 转义后做子串匹配，避免编号中的特殊字符破坏正则。
  - `doctor` 第 7 项判定式为「存在 `## RC-\d+` 标题」且「存在 `**选用：**` 结论」，两项同时成立才 PASS。
  - 技能库缺口记录在 `.ai/logs/skill-gap.log`，该目录已被 `.gitignore` 忽略，不进主干。

## D-08：并行机制的脚本落地方案（自动分波、自动合并、自动打 tag）
- **结论**：`dispatch` 用贪心分波算法（白名单零重叠 + `depends_on` 满足）自动算并行波次；`sync` 巡检发现 `READY_FOR_MERGE` 且主仓库干净时自动 `collect`；`collect` 提交成功后按主干最高 tag 的 patch 加一打版本 tag。分发形态为在当前智能体项目下为每个任务新建任务对话。
- **细节约束**：
  - `collect` 与 `drop` 末尾的 `sync` 必须带 `-NoAutoMerge`，否则 `sync` 自动合并会与 `collect` 形成递归回环。
  - PowerShell 返回数组时禁止对已用 `return $array` 的函数结果再套 `@()`，否则多一层嵌套会让遍历退化；`Get-ParallelGroups` 用 `return ,$groups` 保留波次结构，调用处直接赋值不再 `@()`。
  - 循环依赖分支必须同时清空 `$nextRound`，否则会产出重复波次导致重复建沙盒。

## D-07：多会话并行的版本号单一来源与会话命名
- **结论**：版本号只认 `main` 主干一处，任何会话严禁自行指定版本号或 git tag；采用 git tag 从 `v1.0.0` 起步，每次任务合并回 `main` 成功后由合并动作读取主干最高 tag 自动递增打新 tag。会话命名格式 `T<编号>-<任务目标>`，名称必须写清任务目标，编号与任务卡 `Txx` 一一对应。
- **原因**：多个会话并发时若各自持有版本号，会出现「两个任务都从 v1 起步，各自做完都以为自己是 v2，合并时互相认不出对方版本」的丢失更新问题。把版本号收归主干单一事实来源，配合独立沙盒、白名单零重叠、开工先 `sync`、合并过六道门禁四层兜底，从根上消除版本互相忽略。
- **状态**：规范已写入 `AGENTS.md` 第四节；脚本层自动打 tag 与自动合并机制尚未实现（本次用户明确只写规范）。

## D-06：`AGENTS.md` 规则瘦身、归档防篡改与 `fix/*` 通道统一
- **结论**：`AGENTS.md` 精简保留核心红线/输出规范/角色流程（控制在 10 KB 内，远离 Antigravity `24,000` 字节单文件截断线），详细模板与调度表拆至 `docs/WORKFLOW_REF.md`；`collect` 归档任务卡始终取 `main` 冻结正文 + 沙盒 `HANDOVER` 回执；2 文件以内小 Bug 跳过 `01_INTENT`/`02_SPEC` 后仍走极简 `Txx` 任务卡与 `collect` 门禁。
- **原因**：避免主规则触及 24 KB 截断线导致底部模板失效，修复 `merge --squash` 覆盖任务卡正文导致的归档污染，同时消除 `fix/*` 分支与 `pre-commit` 之间的合入矛盾。

## D-13：README.md 与 docs/小白操作手册.md 随开发同步编写
- **结论**：两份面向用户的文档属于功能交付的一部分，随任务同步编写。任务卡改动任何用户可见能力（命令、入口、配置项、依赖安装、对外行为、报错文案）时，必须把对应文档写进 `whitelist` 并在同一任务内更新；当前业务功能为 0，两份文件允许暂不存在，由首个面向用户的任务创建初始版本。
- **约束**：纯内部重构、补测试、脚手架整理不强制改文档；禁止把未实现功能写成已实现；命令示例必须整段可复制，不留占位符；`verification-before-done` 第 2.5 步核对，`HANDOVER.context_notes` 写明是否触发及更新了哪份文档。
- **状态**：当前只落规范，不加脚本门禁（用户明确要求目前仅增加项目规范规则）。

## D-14：每次改动落 main 必升版本 tag（覆盖 collect 与主会话直提）
- **结论**：版本号规则覆盖全部落到 `main` 的提交。`collect` 合并成功后仍由脚本自动递增；主会话直接提交的规范、文档、配置、脚本改动在提交成功后，同样读取主干最高 `vX.Y.Z` 的 patch 加一打新 tag，并在 `context/CURRENT.md` 写明当前版本。不同内容禁止复用同一版本号，未打 tag 视为未收尾。
- **原因**：此前规范只写 `collect` 自动打 tag，主会话直接提交的规范改动依赖人工自觉，漏打不会报错，版本号会与主干状态脱节。
- **边界**：只约束落到 `main` 的 Git 提交；`sync` 刷新的忽略文件（`docs/STATE.md` 等）不入库、不升版。当前为规范约束，由角色 A 收尾第 4 步执行，未新增脚本门禁。

## D-15：上下文压缩后的恢复规程与 doctor 第 9 项版本号一致性校验
- **结论**：上下文压缩或新会话重启后，禁止仅凭摘要继续动手；必须按「`sync` → `CURRENT.md` → `SESSION_LOG.md` 最近 2 条 → 当前任务卡 `HANDOVER` → 有分歧查 `DECISIONS.md` → 命中阶段重读 `SKILL.md` 全文」的顺序恢复。同时 `doctor` 增加第 9 项：`context/CURRENT.md` 写明的版本号必须等于主干最高 `vX.Y.Z` tag；尚无 tag 的新项目跳过该项并 PASS。
- **原因**：压缩会丢失临时推理、文件细节和口头约定，摘要可能失真或沿用过期热状态；只靠规范提醒容易跳过重读。把版本号与主干 tag 的一致性做成脚本检查，可以直接发现 `CURRENT.md` 过期或漏打 tag。
- **边界**：doctor 只读，不修复文件；无 `vX.Y.Z` tag 时跳过第 9 项，保证 `init-project.ps1` 新建项目开箱即可通过体检。

## D-16：流程闭环加固（版本自动化闭环、依赖与配置门禁、契约冻结技能、缺口回收）
- **结论**：
  1. `collect` 在合并提交内同提交更新 `context/CURRENT.md` 版本行并打同号 tag，tag 失败即报错退出且禁止打印 `[DONE]`；新增 `orchestrate.ps1 tag` 供主会话直接提交后补写 `CURRENT.md` 并打 tag，消除「打 tag 后 CURRENT 过期、改完 CURRENT 又产生未打 tag 提交」的互锁。
  2. `dispatch` 新增任务卡配置门禁（编号唯一、branch 匹配、whitelist 非空且禁通配、verify_cmd 非空、depends_on 全部已归档）、契约门禁（非 `fix/*` 要求 `02_SPEC.md` 无「待填写」且三节有内容）；`Get-ParallelGroups` 遇到循环依赖直接 `BLOCKED`，不再降级并行。
  3. 新增 S3 技能 `freezing-spec` 填补契约冻结阶段，阶段顺延为 S1 到 S5；`02_SPEC.md` 模板删除与 `03_RESEARCH.md` 重复的调研对比段，改为依赖与许可清单。
  4. 主会话收尾必须读取 `.ai/logs/skill-gap.log`，转入 `INDEX.md` 缺口表或补技能后清空，缺口记录不再只写不读。
- **原因**：collect 打 tag 不更新 CURRENT 与 doctor 第 9 项形成死循环；依赖未满足或成环时原逻辑把整批当同组派发，实际并行执行且与文案矛盾；契约冻结是唯一没有可执行标准与门禁的阶段；缺口日志只写不读等于没记。
- **边界**：`fix/*` 快速通道豁免契约与调研门禁，但仍受配置门禁约束；doctor 仍为 9 项，未新增体检项；模板内禁止写具体项目绝对路径。

## D-17：GitHub 公开发布的仓库布局与脱敏边界
- **结论**：公开仓库 `JiaYuan-Wu/cross-agent-doc-loop` 采用单仓库结构：根目录是当前项目骨架，`docs/skills/cross-agent-doc-loop/` 是技能包完整副本（`SKILL.md`、`references/`、`scripts/`、`templates/`）。`context/` 中的本机绝对路径与用户名统一脱敏为通用占位（`<仓库根目录>`、`<临时冒烟目录>`、`~/.agents/skills/cross-agent-doc-loop`）；技能副本 `SKILL.md` 的初始化示例改用 `$env:USERPROFILE` 通用路径。
- **配套修订**：`README.md` 纳入 `main` 可直接提交的文档放行名单，`.ai/hooks/pre-commit` 的 `is_doc` 白名单与 `AGENTS.md` 红线 1 同步补入 `README.md`，上游技能模板同步修改并升 `v1.2.1`。技能包放在 `docs/skills/` 下，属于既有 `docs/*` 放行范围，无需为了入库技能改动门禁。
- **原因**：公开仓库不能暴露本机用户名与目录结构；原规范要求 README 随开发同步编写，但钩子白名单不含 `README.md`，主会话直接补写 README 会被门禁拦截。
- **边界**：门禁只对 `README.md` 放行，未放宽业务代码与密钥限制；`.ai/logs/`、`.workbuddy/`、`docs/STATE.md` 继续由 `.gitignore` 排除；仓库保持公开，暂未添加 LICENSE 文件。

## D-18：用户文档分片与 collect 自动汇总（解除并行白名单冲突）
- **结论**：`README.md` 与 `docs/小白操作手册.md` 定性为共享汇总文档，禁止写进任务 `whitelist`，`dispatch` 与 `collect` 双向拦截；任务卡 `TASK-CONFIG` 新增必填字段 `user_doc`，用户可见改动填 `docs/user-docs/<slug>.md` 且该分片必须同时出现在 `whitelist`，纯内部改动填 `"N/A"`。每张任务只写自己的功能分片，`collect` 在 Squash 合并后扫描全部分片，重写两份共享文档的自动标记区块并随同一次提交落 `main`。
- **原因**：原规则要求每个用户可见任务都改 `README.md` 与 `docs/小白操作手册.md`，导致所有此类任务 `whitelist` 重叠，`Get-ParallelGroups` 按白名单零重叠分波时只能串行派发，并行机制形同虚设。分片按功能隔离，白名单天然不重叠，同时保留「文档随任务同提交」的约束。
- **细节约束**：
  - 分片路径正则 `^docs/user-docs/[a-z0-9][a-z0-9-]*\.md$`；分片必须含一级标题 `# <功能名>` 与 `## README 摘要`、`## 小白操作手册` 两节且内容非空。
  - `README.md` 使用 `<!-- AUTO-USER-DOCS-README-START -->...<!-- AUTO-USER-DOCS-README-END -->`，`docs/小白操作手册.md` 使用 `<!-- AUTO-USER-DOCS-GUIDE-START -->...<!-- AUTO-USER-DOCS-GUIDE-END -->`，区块内禁止手改；无分片时显示「（暂无用户功能）」。
  - `dispatch` 配置门禁新增：白名单含共享文档拦截、`user_doc` 缺失 / 路径不合规 / 未写入 `whitelist` 拦截；`collect` 门禁 3 拒绝共享文档，合并前预检全部分片格式与两处标记区块存在性，失败直接 `exit 1` 防半归档。
  - `Get-TaskUserDoc` 对缺失字段返回空串，`collect` 侧把空值按 `"N/A"` 兼容旧任务卡，不阻断历史任务合并。
  - 上游技能同步改造：模板新增 `README.md`、`docs/小白操作手册.md`、`docs/user-docs/.gitkeep`（模板 36 变 39 文件），`writing-task-cards` 升 1.3、`verification-before-done` 升 1.4、`diagnosing-flow` 升 1.3、`INDEX.md` 升 1.5，技能升 `v1.3.0`（对应项目 `v1.0.12`）。

## D-19：门禁与健壮性收敛（空串绕过、doctor 用户文档预检、外部命令统一包裹）
- **结论**：
  1. `Get-TaskUserDoc` 对缺失字段与显式空串/空白一视同仁返回 `""`，由 `dispatch` 按「缺少 user_doc 字段」拦截，不再把空串当 `"N/A"` 放行。
  2. `doctor` 第 6 项纳入 `README.md` 与 `docs/小白操作手册.md`，并预检两份共享文档的 `AUTO-USER-DOCS-*` 标记区块与 `docs/user-docs/` 现存分片格式（复用 `Test-UserDocFragment`），提前暴露问题，不改变 9 项体检数量。
  3. `orchestrate.ps1` 内全部外部命令（`git`、`cmd /c`）统一经 `Invoke-QuietNative` 执行，`git status`/`rev-parse` 等需要文本结果的一律 `Out-String` 收敛类型。
  4. 模板 `context/CURRENT.md` 版本行说明改为「首次 `tag` 后由脚本自动改写」；项目 `README.md` 命令数改为八个（补 `help`）；`docs/小白操作手册.md` 报错示例改为 `<旧版本>`/`<新版本>` 占位，避免每次升版本后示例过期；`context/CURRENT.md` 清理过期版本号、「36 文件」与重复「本轮」。
- **原因**：`user_doc: ""` 能绕过必填门禁；共享文档或分片损坏时 `doctor` 全 PASS 直到 `collect` 才被拦，反馈太晚；PowerShell 5.1 `Stop` 模式下外部命令写 stderr 会升级为终止异常，未包裹的 `git worktree add`/`git merge`/`cmd /c verify_cmd` 等在正常流程中存在中途炸停隐患；文档里硬编码的旧版本号会造成事实漂移。
- **边界**：`collect` 侧继续保持空 `user_doc` 与 `N/A` 等价的历史兼容（白名单含分片仍被预检拦截）；doctor 仍为 9 项；LICENSE、`SESSION_LOG.md` 归档上限、`.gitattributes` 通用换行规则与拆分脚本属观察项，本轮不改；上游技能升 `v1.4.0`（对应项目 `v1.0.13`）。

## D-20：最终收尾优化（04_REVIEW 模板、版本防漂移、技能索引深度校验、SESSION_LOG 软提醒、LF 统一）
- **结论**：
  1. 新增 `docs/04_REVIEW.md` 验收复盘模板并纳入 `init-project.ps1` 必检产物与 `doctor` 第 6 项必备路径，模板文件数由 39 变为 40，补上 `AGENTS.md` 第七节与 `sync` 提示一直引用却缺失的文件。
  2. 版本防漂移：`Update-CurrentVersionFile` 写 `context/CURRENT.md` 时同步用正则改写 `README.md` 的「当前版本：`vX.Y.Z`」行；`collect` 与 `tag` 的收尾提交一并暂存 `README.md`；`doctor` 第 9 项追加校验 `README.md` 当前版本与主干最高 tag 一致。
  3. `doctor` 第 8 项解析 `.ai/skills/INDEX.md` 技能清单表，逐项校验 `SKILL.md` frontmatter `version` 与登记版本一致、每个技能必须登记、`next` 指向的技能必须存在。
  4. `doctor` 第 5 项在 `context/SESSION_LOG.md` 超过 300 行时输出黄色 `[WARN]` 建议归档，不参与 PASS/FAIL 判定。
  5. `.gitattributes` 统一 `* text=auto`，`.ai/hooks/pre-commit` 仍单独 `eol=lf`；`init-project.ps1` 对老项目增量补齐这两条。
  6. 同步修正门面事实：`README.md` 当前版本与技能包版本、`docs/小白操作手册.md` 与 `context/CURRENT.md` 的模板文件数（39 → 40），并补齐 doctor 第 5、8、9 项新增报错对照行。
  7. `init-project.ps1` 对已存在的 `README.md` 与 `docs/小白操作手册.md`，若缺少 `AUTO-USER-DOCS-*` 标记区块则只追加标记区块、不改原有内容，修复老项目增量升级后 `doctor` 第 6 项直接失败的问题。
- **原因**：发版只改 `CURRENT.md` 必然让 `README.md` 版本号长期漂移，靠人工记忆同步不可靠；技能版本与索引登记脱节、`next` 指向已改名技能时，问题要到真正读该技能才暴露，反馈太晚；`SESSION_LOG.md` 无上限增长会持续消耗后续会话上下文预算；文档写错文件数会误导新用户。
- **边界**：`README.md` 未写「当前版本：`vX.Y.Z`」行时同步静默跳过；`SESSION_LOG.md` 超长只提醒不阻断；`doctor` 仍为 9 项；`.gitattributes` 的 `* text=auto` 不改变已入库文件内容，只约束后续新增与规范化；上游技能升 `v1.5.0`（对应项目 `v1.0.14`）。

## D-21：破坏性操作安全边界（drop 二次确认、清理去强制、孤儿沙盒先核验）
- **结论**：
  1. `drop` 销毁前盘点沙盒未提交改动（`git status --porcelain`）、沙盒未合并提交（`main..HEAD`）与分支未合并提交（`main..分支`，覆盖 `feat/*` 与 `fix/*`）。存在任一风险或沙盒无法核验时，打印清单并要求输入完整指令 `DROP <Txx>`（大小写敏感）才继续；无风险时保留一次 `y` 确认；输入不匹配直接退出且不做任何删除。
  2. `Remove-WorktreeSafely` 拆出 `Remove-JunctionLinks` 并默认走不带 `--force` 的 `git worktree remove`，返回是否真正移除；只有 `collect`（已过脏检查）与二次确认后的 `drop` 才传 `-Force`。`collect` 中移除失败只告警，不撤销已完成的提交与 tag。
  3. `gc` 回收孤儿沙盒前必须核验 `.git` 可解析且 `git status --porcelain` 为空；无法核验或有改动的一律进入 `[KEEP]` 跳过清单并打印原因。`gc -Apply` 的 worktree 回收改走 `Remove-WorktreeSafely -Force`，孤儿目录先解除 Junction 再删除；无目标时也打印跳过项明细。
  4. 修复分支名解析：`git branch --list` 输出中的 `*`、`+` 前缀统一用正则剥离，避免 worktree 尚存时分支名带 `+ ` 导致 `git branch -D` 静默失败。
  5. `tag` 命令抽出 `Update-ReadmeVersion`，`CURRENT.md` 被手动预写成新版本时也会单独核对 `README.md` 版本行，不一致就同步改写并与 `CURRENT.md` 一起暂存提交，修复 `README.md` 遗留未提交改动导致下一次 `tag` 被脏工作区阻断的问题。
- **原因**：原 `drop` 一次 `y` 就强制销毁沙盒并 `git branch -D`，未提交改动与未合并提交会静默丢失；原 `gc` 对未注册目录直接删除，无法确认其中是否有未保存内容；`gc` 回收 worktree 直接强制删除且未解除 `node_modules` 等 Junction，可能误伤主仓库依赖。
- **边界**：确认字符串大小写敏感；无风险路径仍只需 `y`；`drop` 中无法通过 `git worktree remove` 移除的目录会报错并保留分支，不做递归强删；`gc` 只回收核验干净的孤儿目录；`doctor` 仍为 9 项；上游技能升 `v1.6.0`（对应项目 `v1.0.15`）。

## D-22：审查闭环与流程分级（review_required 门禁、两阶段审查、系统化调试、规模分级）
- **结论**：
  1. 任务卡 `TASK-CONFIG` 新增可选布尔字段 `review_required`（默认 `false`）；`dispatch` 校验必须是布尔值，并在 `true` 时的派发口令追加审查提示。
  2. `collect` 新增门禁 2.5：`review_required: true` 时要求 `HANDOVER` 的 `review_spec` 与 `review_quality` 均为 `PASS` 且 `review_notes` 非空，否则 `BLOCKED` 并给出补写指引；`false` 时不拦。
  3. `verification-before-done` 升 1.5：新增第 0 步 TDD 最小循环与第 4 步两阶段审查（规格符合度 + 代码质量），`HANDOVER` 增加 `review_spec`、`review_quality`、`review_notes` 字段。
  4. `diagnosing-flow` 升 1.4：新增实现层 bug 系统化四阶段（复现、假设、单变量验证、收敛）与「同一问题连续修复 3 次失败必须停下回契约层复查」上限，并补两条新门禁报错对照。
  5. `writing-task-cards` 升 1.4（`review_required` 判断标准），`INDEX` 升 1.6 同步三个技能版本与 S4/S5 出口判据。
  6. 规模分级：`AGENTS.md` 与 `WORKFLOW_REF.md` 增加 L/M、S、XS 三级分流，S 级小功能用 `01_INTENT` 三问清单，XS 级小 Bug 走 `fix/*` 极简任务卡，拿不准按高一级执行。
- **原因**：机械门禁能验证命令跑过，无法验证实现符合规格且质量达标，缺少审查记录时问题要到集成阶段才暴露；先失败测试再实现能防止测试永远不失败；调试连续试错会累积无效改动，三次上限倒逼回到契约层；小改动走满流程摩擦过大，用户容易绕过流程。
- **边界**：`review_required` 缺省按 `false` 处理，兼容旧任务卡；审查由子会话自审并填写，`collect` 只校验字段取值与 `review_notes` 非空，不做语义判断，套话仍可能漏过，由主会话收尾复盘抽查；`doctor` 仍为 9 项；上游技能升 `v1.7.0`（对应项目 `v1.0.16`）。

## D-23：外部参考资料落盘（docs/references 目录、按需查阅、缺资料禁止猜接口）
- **结论**：
  1. 新增 `docs/references/` 目录与模板 `docs/references/INDEX.md`（含存放规则与「文件 | 来源 | 记录日期 | 用途 / 关联任务」索引表），用户给的 API 文档、字段说明、样例报文、错误码表、外部网页摘录、截图、PDF 与链接统一按「一份资料一个文件」保存；文件名只用小写字母、数字、连字符；原文关键字段保持原样；调研结论与冻结契约不写进本目录。
  2. `AGENTS.md` 新增核心红线 8「参考资料必须落盘」；主会话新需求启动流新增「第 0 步 参考资料落盘」与「按需查阅参考资料（贯穿各阶段）」，角色 A 唤醒补读 `docs/references/INDEX.md`，角色 B 状态声明补读索引并回到原文核对，缺资料设 `BLOCKED`；需求、调研、契约、实现与审查涉及外部接口时先查索引再读原文，产物注明资料文件名。
  3. `doctor` 第 6 项纳入 `docs/references/INDEX.md` 并校验索引表头存在，`init-project.ps1` 必检产物同步，模板 40 → 41 文件；`doctor` 仍为 9 项。
  4. `grillme` 升 1.2（收到资料先落盘再拷问）、`freezing-spec` 升 1.1（外部字段以落盘资料为准，禁项补「禁止凭空编写第三方接口」）、`INDEX` 升 1.7；`WORKFLOW_REF.md` 增第四节，`01_INTENT.md` 增「参考资料」行，`02_SPEC.md` 头部加外部资料指向，`protocol-details.md` 同步；`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md` 与模板决策同步。
- **原因**：用户提供的接口文档只留在聊天记录里，上下文压缩或换会话后即丢失，不同子会话各自凭记忆转述会出现字段名、错误码不一致；`docs/` 是唯一事实来源，外部原始资料必须与需求、契约分开存放并建立可检索的索引，后续按需查阅原文才能保证实现与外部接口一致。
- **边界**：`doctor` 只校验索引文件存在与「文件 | 来源」表头，不校验每份资料是否完整、准确或已全部登记；资料原文准确性由提供方负责；参考资料默认由主会话在 `main` 落盘，子会话新增资料须列入任务卡 `whitelist`；上游技能升 `v1.8.0`（对应项目 `v1.0.17`）。

## D-24：开发测试过期文件清理增强（扩大回收范围、自动触发、体检预警、联接保护）
- **结论**：
  1. `$GcCacheNames` 由 18 项扩到 31 项：新增 `htmlcov`、`test-results`、`test-output`、`playwright-report`、`blob-report`、`.vite`、`.svelte-kit`、`.angular`、`.cache`、`tmp`、`temp`、`.tmp`、`.temp`、`target` 等测试报告、覆盖率、前端缓存与临时目录；新增 `$GcFilePatterns` 15 个临时/测试文件通配符（`*.tmp`、`*.temp`、`*.bak`、`*.orig`、`*.rej`、`*.log`、`*.swp`、`*.swo`、`*~`、`*.tsbuildinfo`、`.coverage`、`.eslintcache`、`.stylelintcache`、`.DS_Store`、`Thumbs.db`）；新增 `$GcProtectedRelPaths` 保护 `.git`、`.workbuddy`、`docs`、`context`、`.ai\scripts`、`.ai\skills`、`.ai\hooks`。
  2. 自动触发补齐：`sync` 与 `collect` 收尾原有自动清理，本轮为 `dispatch` 末尾追加自动清理；`doctor` 在 9 项检查后调用 `Invoke-GarbageCollection -SummaryOnly`，发现可回收残留时打印 `[WARN]`（数量、体积、可直接复制的 `gc -Apply` 命令），不参与 PASS/FAIL 判定，仍为 9 项。
  3. 判定与删除更稳：目录残留按内部最新修改时间（跳过联接）判断是否过期；扫描与删除均跳过或拒绝目录联接与符号链接，发现即保留并在 `[KEEP]` 说明；删除缓存/临时目录前仍先解除已知 Junction；所有残留必须同时满足「被 `.gitignore` 忽略」「未被 Git 跟踪」「早于保留期」。
  4. 模板 `.gitignore` 补充常见开发测试临时产物与构建输出忽略规则（`/tmp/`、`/temp/`、`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage`、`htmlcov/`、`test-results/`、`playwright-report/`、`node_modules/`、`dist/`、`build/`、`coverage/`、`.cache/` 等），`init-project.ps1` 对老项目增量补齐同一组缺失行；`node_modules/` 只忽略不回收。
  5. 文档与技能同步：`AGENTS.md` 垃圾回收段、`WORKFLOW_REF.md` 配置表与回收规则表、`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md` 更新；上游技能升 `v1.9.0`，模板决策追加 D-23。
- **原因**：原 GC 只识别少数固定缓存目录与 `.ai/logs` 日志，测试报告、覆盖率、前端缓存、临时目录与 `*.tmp` 类文件不在回收范围，开发中仍会持续堆积；自动清理只在 `sync` 触发，`dispatch` 后与日常体检看不到垃圾状态；目录 `LastWriteTime` 在文件原位修改时不更新，且递归遍历联接有误删外部目录的风险。
- **边界**：tracked 文件永不删除；`node_modules`、`.venv`、`venv` 等昂贵依赖不在回收名单；保留期仍默认 7 天，可在 `orchestrate.ps1` 顶部 `$GcRetentionDays` 调整；`doctor` 的 `[WARN]` 不改变 9 项 PASS/FAIL 计数；含联接/符号链接的目录会保留并提示人工确认；上游技能升 `v1.9.0`（对应项目 `v1.0.18`）。

## D-25：定位提速与轻量化护栏（缩小范围顺序、修复根因留痕、体量预算提醒）
- **结论**：
  1. `diagnosing-flow` 升 1.5：实现层 bug 新增第 0 步「先缩小范围」，固定顺序为读报错原文与栈顶行号、查 `docs/PROJECT_MAP.md` 定位模块与最近改动、只在命中文件内搜索并读命中附近约 40 行、查最近提交与任务回执、稳定复现后再进入四阶段；新增反例「禁止一上来全仓通读」。
  2. `HANDOVER` 新增 `repro_cmd`（复现命令）与 `root_cause`（一句话根因）字段；`collect` 新增门禁 2.6，`fix/*` 修复任务缺任一字段直接 `BLOCKED`；归档时根因自动写入 `docs/PROJECT_MAP.md` 摘要列，根因与复现命令写入 `context/SESSION_LOG.md`，供后续按关键词检索；`verification-before-done` 升 1.6 要求保留回归用例、失败输出保留首尾各 20 行，报错信息含文件函数、关键输入、期望与实际且不吞堆栈。
  3. 轻量化：`research-open-source` 升 1.3 固化依赖选择顺序（原生能力 > 标准库 > 小型专用库 > 重型框架）并要求体积与传递依赖数据；`freezing-spec` 升 1.2 在 `02_SPEC.md` 依赖清单增「安装体积 / 传递依赖」列；`writing-task-cards` 升 1.5 增修复任务默认不新增依赖与轻量化边界。
  4. 体量预算：`orchestrate.ps1` 顶部新增 `$BudgetAgentsLines`（200）、`$BudgetSkillLines`（150）、`$BudgetScriptLines`（2500）、`$BudgetDiffLines`（400）、`$BudgetDiffFiles`（8）；`doctor` 对 `AGENTS.md`、单个 `SKILL.md`、`orchestrate.ps1` 超预算打印 `[WARN]`，`collect` 对单任务改动超预算打印 `[BUDGET]`，均不参与 PASS/FAIL 且不阻断合并。
  5. `AGENTS.md` 红线 4 补依赖体积与修 Bug 默认不新增依赖，编码底线增第 5 条「报错可定位」；`WORKFLOW_REF.md` 增轻量化约定、修复任务要求与预算配置表；`02_SPEC.md` 模板依赖清单增列；`INDEX` 升 1.8；新增文件 0 个、新增技能 0 个、模板文件数保持 41 个；上游技能升 `v1.10.0`（对应项目 `v1.0.19`）。
- **原因**：定位慢通常源于一上来通读大量无关代码；修复根因不留痕会让同类问题反复从头排查；依赖与文档无上限增长会让轻量框架反过来变成负担。固定缩小范围顺序、把根因沉淀到可检索位置、用软预算提醒膨胀，成本低且不引入任何第三方依赖。
- **边界**：体量 `[WARN]` 与 `[BUDGET]` 只提醒不阻断，阈值可在 `orchestrate.ps1` 顶部调整；`repro_cmd` 与 `root_cause` 非空拦截只针对 `fix/*`，普通任务可留空；根因是否实质正确、任务是否真的保持轻量无法用脚本判断，由主会话收尾复盘抽查；本次已在临时仓库实测缺根因拦截、补齐后合并归档与根因写入项目地图/会话日志、超预算 WARN 不改变 9 项 PASS，测试目录与沙盒已清理。

## D-26：项目地图任务号写入归档链接（一键回看归档任务卡）
- **结论**：
  1. `orchestrate.ps1` 的 `Update-ProjectMap` 新增 `$ArchiveRelPath` 参数；`collect` 写出归档任务卡时记录 `archive/<YYYY-MM>/<归档文件名>`，模块登记表的任务号单元格输出为 `[`T01`](archive/<YYYY-MM>/<文件名>)` 相对链接；路径各段用 `EscapeDataString` 编码并额外把括号编码为 `%28`/`%29`，避免 Markdown 链接被截断；归档文件未写出时退回纯文本 `T01`。
  2. 模板与项目 `docs/PROJECT_MAP.md`、`docs/WORKFLOW_REF.md`、`docs/小白操作手册.md`、`references/protocol-details.md`、`README.md` 同步说明；模板决策追加 D-25，项目决策追加 D-26，上游技能升 `v1.11.0`（对应项目 `v1.0.20`）。
- **原因**：项目地图原先只显示任务号文本，回看归档回执需要手工到 `docs/archive/` 按月查找；改为相对链接后点击任务号即可打开归档任务卡，排障与复盘更直接。
- **边界**：仅对之后新归档的任务生效，历史行保持原样；链接指向 `docs/archive/<YYYY-MM>/` 下的归档文件，文件被手工删除时链接失效；不改变归档路径、目录结构、门禁与 9 项体检；未新增文件、技能或第三方依赖，模板文件数保持 41 个。已用临时仓库端到端实测：普通文件名 `archive/2026-12/T01-demo.md` 与带空格括号的 `archive/2026-12/T01-demo%20%281%29.md` 均生成可解析链接，目标文件状态为 `ARCHIVED` 且包含根因；测试目录已清理。

## D-27：初始化脚本新增流程规则升级模式（`-UpgradeRules`）
- **结论**：
  1. `scripts/init-project.ps1` 新增 `-UpgradeRules` 开关：对已存在且与最新模板内容不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下脚本/钩子/技能库、`docs/WORKFLOW_REF.md`）先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖；内容一致的打印 `[LATEST]` 跳过；`-Force` 仍为全量重置且优先。
  2. 升级不覆盖业务与用户数据：`context/`、`docs/01_INTENT.md`、`docs/02_SPEC.md`、`docs/03_RESEARCH.md`、`docs/PROJECT_MAP.md`、`docs/04_REVIEW.md`、`docs/references/INDEX.md`、两份共享文档与已有用户文档保持原样；`.gitignore`、`.gitattributes` 继续无损增量补齐；缺失文件仍自动补齐。
  3. 文档同步：上游 `SKILL.md` 升级说明与大白话指令、模板决策 D-26、项目 `README.md` 与 `docs/小白操作手册.md` 补充新项目与老项目升级两种命令；上游技能升 `v1.12.0`（对应项目 `v1.0.21`）。
- **原因**：默认模式会跳过已存在的规则文件，存量项目无法获得后续新增的红线与门禁；全量覆盖又可能丢项目定制规则。升级模式把「规则统一」与「业务数据保留」分开处理，并提供可回滚备份。
- **边界**：被覆盖的规则文件中如含项目自定义补充，需要从备份手工合并；升级不会改动 `context/` 决策记录与业务文档；备份位于 `.ai/logs/` 下，会被 `gc` 按 7 天保留期回收，需要长期保留时手工转存。已用临时仓库端到端实测：默认模式保留旧规则；升级模式只更新 5 个被修改的规则文件并生成 5 份备份，业务文档、参考资料索引、`CURRENT.md` 与 `.gitignore` 自定义行均保留，脚本 BOM 与 `doctor` 9 项通过；第二次执行输出 23 个 `[LATEST]`、0 个 `[UPGRADE]` 且不新增备份；测试目录已清理。

## D-28：垃圾回收扩展旧构建、旧安装包、根目录测试产物与系统临时区
- **结论**：
  1. 参照 `F:\workbuddy-workspace\电商总控工作台` 的 GC 实践做通用化，`orchestrate.ps1` 顶部新增 5 个配置：`$GcLegacyBuildPatterns`（默认 `@("dist-*", "build-*")`，支持通配符，不含通配符时目录自身作为候选）、`$GcKeepBuildPaths`（默认空，始终保留的当前构建路径）、`$GcReleaseDirPrefix`（默认 `release-v`）、`$GcTempWorkspaceDir`（默认空）、`$GcRootTestFilePatterns`（默认空）。
  2. 旧构建与旧安装包：只回收被 `.gitignore` 忽略、无 tracked 文件且超期的目录；旧安装包始终保留「版本号最高/最新修改 + `package.json` 的 `build.directories.output` + 前缀加当前版本号」；与 `$GcKeepBuildPaths` 存在父子包含关系的路径整项跳过（同时保护缓存回收与旧构建回收），避免父目录（如 `backend\dist`）被当作缓存连带删除；精确路径模式修复为匹配目录自身。
  3. 系统临时区：只回收 `$GcTempWorkspaceDir` 下超期且不含 `.git` 的旧目录，以及 `git worktree list --porcelain` 确认注册在该区内的本仓库 worktree；后者必须 `git status --porcelain` 干净且超期，删除走 `Remove-WorktreeSafely -Force` 与 `git worktree prune`；脏或无法核验的外部沙盒进 `[KEEP]`，含 `.git` 的其他仓库目录与目录联接跳过。
  4. 根目录测试产物只匹配仓库根目录文件（路径不含分隔符），子目录同名文件不回收；所有新增目标按规范化全路径去重，加入前仍校验 ignored 与无 tracked 文件。
  5. 文档同步：模板 `AGENTS.md`、`WORKFLOW_REF.md` 配置表与回收规则表、`references/protocol-details.md`、模板 `context/CURRENT.md` 与决策 D-27 同步；项目 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`README.md`、`docs/小白操作手册.md` 更新；技能副本整体重建并脱敏；上游技能升 `v1.13.0`（对应项目 `v1.0.22`）。
- **原因**：长期迭代项目会堆积旧构建、旧安装包、系统临时区旧沙盒会话与仓库根目录测试文件；直接扩大 `$GcCacheNames` 会扩大误删面。把项目特有的路径规则提升为顶部配置，并统一复用「ignored + 无 tracked + 超期」与保留白名单，可以在不牺牲安全边界的前提下回收数 GB 级冗余。
- **边界**：模板默认只启用通用低风险项（`dist-*`、`build-*`、`release-v`）；`$GcTempWorkspaceDir` 与 `$GcRootTestFilePatterns` 默认空需项目按需配置，`$GcTempWorkspaceDir` 只应指向本项目专用临时区；`$GcLegacyBuildPatterns` 默认模式若项目有被忽略且超期的同名目录（如 `dist-old`）会被回收，可清空或调整该变量关闭；`-UpgradeRules` 覆盖规则文件会覆盖项目在顶部做的 GC 定制，需从备份合并。已用临时仓库端到端实测：14 项目标（外部旧沙盒、6 个旧构建、2 个旧安装包、旧临时目录、3 个根目录测试产物、根目录临时文件）全部按类回收；保留项（保留期内构建与测试产物、含 tracked 文件的忽略目录、非忽略目录、当前构建 `workbench-backend`、`release-v1.0.3`/`v1.0.5`、子目录同名文件、`docs/old.tmp`、含 `.git` 的临时目录、目录联接、脏与最近使用的外部 worktree）全部留存；`wt-dirty` 进入 `[KEEP]` 并提示；缓存规则不再整项回收 `backend\dist`；`sync` 自动回收新增旧构建、`doctor` 保持 9 项 PASS；测试目录与脚本已清理。

## D-29：合并后分支彻底清理、派发并行校验与老项目偏离自检
- **结论**：
  1. `orchestrate.ps1` 新增 `Remove-TaskBranchArtifacts`：先移除沙盒（解除 Junction 后 `git worktree remove --force`），再 `git worktree prune`，删除本地分支并 `git show-ref` 复核确已删除，`origin` 存在且 `git ls-remote --heads origin <branch>` 命中时执行 `git push origin --delete`；返回沙盒、本地分支、远端分支与告警清单。`collect` 第 `[6/6]` 步与 `drop` 共用，输出 `[CLEAN] 合并后已清理: ...` 或 `[WARN]`，清理失败不阻断已完成的提交与 tag。`dispatch` 遇「分支存在但无沙盒」直接 `BLOCKED` 并提示先 `drop <Txx>`，沙盒已存在打印复用提示。
  2. 新增 `Get-WhitelistOverlap` 与 `Write-ParallelPlanReport`：`dispatch` 分波后输出 `[PARALLEL]` 可并行任务数与波次，或 `[SERIAL]` 逐波列出串行任务、与之重叠白名单文件的前序任务及拆分建议；仅 1 个 READY 任务时也提示拆卡提速；`sync` 待派发提示写清 READY 数量与并行校验入口。
  3. `doctor` 新增多端入口指针漂移 `[WARN]`：`CLAUDE.md` 等 10 个入口指针未同时指向 `AGENTS.md` 与 `context/CURRENT.md`（或 `opencode.json` 未含 `context/CURRENT.md`）时告警，不参与 9 项 PASS/FAIL 计数。
  4. `init-project.ps1` 新增第 `[3/6]` 步老项目偏离自检：初始化前快照仓库，检查已有 `AGENTS.md`/入口指针未含本流程规则（默认模式跳过已有文件，会提示加 `-UpgradeRules`）、`main` 历史直接提交业务文件、非 `feat/Txx-*` 或 `fix/Txx-*` 命名分支与残留任务分支、原 `core.hooksPath` 被替换、旧版规则文件（`.cursorrules`、`.windsurfrules`、`.clinerules`、`.github/copilot-instructions.md`）残留、初始化前未提交改动；逐项给出可执行建议，只提示不删除不改历史；结尾打印按 loop 规范开发的 4 步固定闭环。
  5. 文档同步：上游 `SKILL.md` 升 `v1.14.0`（对应项目 `v1.0.23`），`AGENTS.md`、`templates/docs/WORKFLOW_REF.md`、`references/protocol-details.md`、模板 `CURRENT.md`、模板决策 D-28 同步；项目 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`README.md`、`docs/小白操作手册.md`、`docs/PROJECT_MAP.md`、`context/CURRENT.md` 更新；技能副本整体重建并脱敏 `SKILL.md`（`10319` → `$env:USERPROFILE`）。
- **原因**：合并后残留的沙盒目录、分支与 worktree 元数据会占磁盘并干扰下一轮派发；一轮只跑一个子任务会线性拉长总时长，需在派发时显式校验并行机会并指出串行原因与拆分方向；老项目原有规则文件、main 直提历史与旧分支会让新流程形同摆设，需在初始化时体检并给出迁移指引。
- **边界**：远端分支仅在 `origin` 存在且远端确有同名分支时删除，推送失败只告警不阻断；`doctor` 指针漂移只告警；老项目自检只提示不自动删除旧文件/旧分支或改写历史；`-UpgradeRules` 覆盖规则文件前会备份到 `.ai/logs/backup-*`。已用临时仓库端到端实测 24 项断言全过：① 老项目偏离识别 8 项（历史直提业务文件、非规范分支、旧规则文件、旧 AGENTS.md 提示 `-UpgradeRules`、loop 闭环打印）；② 并行校验 7 项（2 个不重叠任务输出 `[PARALLEL]` 并建 2 个沙盒、2 个共享 `src/shared.txt` 任务输出 `[SERIAL]` 与重叠原因、重复派发提示复用）；③ `collect` 清理 6 项（输出 `[CLEAN]` 含沙盒目录/本地分支/远端分支，沙盒目录、本地分支与远端分支均已删除，`collect` 正常 `[DONE]`，`doctor` 9 项 PASS）。`doctor` 在项目仓库保持 9 项 PASS。
## D-30：吸收 ponytail 的编码节俭与审查纪律
- **结论**：
  1. `AGENTS.md` 编码底线标题补入 ponytail；第 2 条扩写为「对方案偷懒，对阅读不偷懒」：动手前读清调用链、相关文件与约束，交付汇报写明本次跳过的优化项与仍存在的风险；有意简化处写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释；第七节收尾复盘用 `git grep -n "SHORTCUT:"` 汇总进 `docs/04_REVIEW.md` 新增的第五节技术债台账。
  2. `verification-before-done` 升 1.7：核心原则补「少写代码不等于少读代码」；第 4 步 `review_notes` 必须按四要素书写（`做什么` / `哪里错` / `怎么修` / `不修会怎样`）；上一轮提出但本轮决定不修的问题写明「发现 + 不修理由 + 后续建议」，供下一轮审查者先读；代码质量检查纳入 `SHORTCUT` 注释核对。
  3. `writing-task-cards` 升 1.6：`review_required` 说明补四要素；`collect` 门禁 2.5 仍硬校验 `review_notes` 非空，缺四要素标签时打印 `[WARN]` 不阻断；`dispatch` 口令提示四要素写法。
  4. 文档同步：上游 `SKILL.md` 升 `v1.15.0`（对应项目 `v1.0.24`），`templates/AGENTS.md`、`templates/docs/WORKFLOW_REF.md`、`templates/docs/04_REVIEW.md`、`references/protocol-details.md`、`.ai/skills/INDEX.md`（升 1.9）、模板决策 D-29 同步；项目 `AGENTS.md`、`docs/WORKFLOW_REF.md`、`docs/04_REVIEW.md`、`.ai/skills/` 三文件、`docs/skills/` 副本（重建并脱敏）、`README.md`、`docs/小白操作手册.md`、`context/CURRENT.md` 更新并追加本决策；模板保持 41 个文件，未新增技能或依赖。
- **原因**：ponytail 的减法阶梯与本项目编码底线「简洁第一」一致，但它的编排能力无法替代本流程；可补的三点纪律是审查意见四要素、被拒发现连理由传给下一轮审查、有意简化用注释留痕并汇总成技术债台账，避免审查记录退化成「已审查」、简化变成无人知晓的暗坑。
- **边界**：四要素只做 `[WARN]` 软校验，不新增合并阻断面；`SHORTCUT` 注释靠子会话自觉与审查抽查，不做强制门禁；多端入口指针漂移 `[WARN]` 已在 D-29 落地。已用临时仓库端到端实测：`review_required: true` 任务 `review_notes` 仅写「已审查」时 `collect` 正常合并并打印 `[WARN] 缺少四要素中的: 做什么、哪里错、怎么修、不修会怎样`；按四要素填写后无该告警，`doctor` 9 项 PASS。
## D-31：修复 Update-SessionLog 反引号转义缺陷（SESSION_LOG 出现 VT 控制字符）
- **结论**：`.ai/scripts/orchestrate.ps1` 的 `Update-SessionLog` 在双引号 here-string（`@" ... "@`）中给 Markdown 行内代码 `verify_cmd` 只用了单个反引号，PowerShell 把反引号加字母 v 解释为垂直制表符（VT，0x0B），导致 `collect` 追加到 `context/SESSION_LOG.md` 的「验证结果」行变成 `门禁 4 <VT>erify_cmd`，每次 `collect` 后需手工修正。现已改为双反引号转义（与同行 `main` 的写法一致，`SKILL.md` 模板与副本同步），输出恢复为正常的 Markdown 行内代码；已扫描脚本全部双引号 here-string，仅此一处漏转义。上游 `SKILL.md` 升 `v1.15.1`（对应项目 `v1.0.25`），模板决策追加 D-30，项目 `docs/skills/` 副本重建并脱敏；模板仍为 41 个文件，未新增技能或依赖。
- **原因**：PowerShell 双引号字符串与 here-string 中反引号是转义符，Markdown 行内代码的反引号必须双写；单反引号后跟字母会被吞为控制字符（v 为 VT、n 为换行、t 为制表符）。
- **边界**：只修复日志行的 Markdown 反引号转义，不改动日志字段与归档格式；历史已手工修正的日志行不会自动重写；项目内 `context/` 与 `docs/` 文档已扫描控制字符为 0。已用临时仓库端到端实测：`collect T01` 成功，`context/SESSION_LOG.md` 控制字符计数 0、`` `verify_cmd` `` 与 `` `main` `` 反引号完整、无垂直制表符，`doctor` 9 项 PASS。

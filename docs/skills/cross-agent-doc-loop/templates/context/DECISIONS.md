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

## D-06：`AGENTS.md` 规则瘦身、归档防篡改与 `fix/*` 通道统一
- **结论**：`AGENTS.md` 精简保留核心红线/输出规范/角色流程（控制在 10 KB 内，远离 Antigravity `24,000` 字节单文件截断线），详细模板与调度表拆至 `docs/WORKFLOW_REF.md`；`collect` 归档任务卡始终取 `main` 冻结正文 + 沙盒 `HANDOVER` 回执；2 文件以内小 Bug 跳过 `01_INTENT`/`02_SPEC` 后仍走极简 `Txx` 任务卡与 `collect` 门禁。
- **原因**：避免主规则触及 24 KB 截断线导致底部模板失效，修复 `merge --squash` 覆盖任务卡正文导致的归档污染，同时消除 `fix/*` 分支与 `pre-commit` 之间的合入矛盾。

## D-07：多会话并行的版本号单一来源与会话命名
- **结论**：版本号只认 `main` 主干一处，任何会话严禁自行指定版本号或 git tag；采用 git tag 从 `v1.0.0` 起步，每次合并回 `main` 成功后由合并动作读取主干最高 tag 自动递增。会话命名格式 `T<编号>-<任务目标>`，编号与任务卡 `Txx` 一一对应。
- **原因**：多个会话并发时若各自持有版本号，会出现「两个任务都从 v1 起步，各自做完都以为自己是 v2，合并时互相认不出对方版本」的丢失更新问题。

## D-08：并行机制的脚本落地方案（自动分波、自动合并、自动打 tag）
- **结论**：`dispatch` 用贪心分波算法（白名单零重叠 + `depends_on` 满足）自动算并行波次；`sync` 巡检发现 `READY_FOR_MERGE` 且主仓库干净时自动 `collect`；`collect` 提交成功后按主干最高 tag 的 patch 加一打版本 tag。
- **细节约束**：
  - `collect` 与 `drop` 末尾的 `sync` 必须带 `-NoAutoMerge`，否则会与 `sync` 自动合并形成递归回环。
  - PowerShell 函数返回数组时禁止对结果再套 `@()`，否则多一层嵌套让遍历退化；循环依赖分支必须清空 `$nextRound`，否则产出重复波次。

## D-09：流程分层加载（技能库）与开源调研硬门禁
- **结论**：`AGENTS.md` 只保留红线与协议骨架，执行细节拆到 `.ai/skills/`（`INDEX.md` + 各 `SKILL.md`，YAML `description` 写触发条件）；非业务核心能力必须先调研并冻结 `RC-xx` 到 `docs/03_RESEARCH.md`，否则 `dispatch` 拒绝派发。
- **原因**：主宪法堆满执行细节会触及 24 KB 截断线；手搓通用能力（ini 解析、重试退避、日志轮转）是返工与漏洞的主要来源。

## D-10：技能库接力契约、调研结构门禁与证据采集脚本
- **结论**：技能按 S1 到 S4 顺序接力（S0 横切诊断），每个技能写 `stage` / `version` / `next`，出口判据不满足不得进入下一阶段；`dispatch` 对 `RC` 段落做结构校验（候选 2 到 3 个、表横排、含「选用」结论），`doctor` 第 8 项校验技能库索引与元数据一致。
- **原因**：只做子串匹配的门禁等于假门禁，写一句「见 RC-01」就能过；技能之间没有串联则跳步无痕迹。

## D-11：loop 技能是项目骨架的上游单一来源
- **结论**：骨架级改动（`AGENTS.md`、`.ai/`、`docs` 模板、`init-project.ps1`）必须先在 `cross-agent-doc-loop` 的 `templates/` 内改完，用临时目录跑通 `init-project.ps1` 与 `doctor`，再回灌项目；禁止只改项目单侧。
- **原因**：只改项目会让新项目初始化仍是旧骨架，形成「本项目有门禁、新项目没有」的分裂。模板内禁止写具体项目绝对路径，统一用 `<主仓库根>` 占位。

## D-12：本地垃圾回收（gc）与自动回收策略
- **结论**：新增 `gc` 命令（默认预览、`-Apply` 执行），由 `sync` 每次巡检末尾自动执行，保留期默认 7 天；回收对象限「可再生成」或「已合并且已归档」的本地文件。活跃任务（`READY` / `WAITING` / `RUNNING` / `READY_FOR_MERGE` / `BLOCKED`）的沙盒与分支、未合并分支、`docs/`、`context/`、`docs/archive/`、`skill-gap.log` 永久保留。
- **原因**：骨架的运行产物只落在本地（日志、备份、沙盒、缓存），不清理会持续占用磁盘；直接给删除命令又不能防误删，必须同时具备「保留期 + 活跃资源判定 + 预览开关 + 失败不中断」四道约束。
- **细节约束**：
  - 只在 `main` 主仓库执行，沙盒内（`.git` 为文件）拒绝运行；删除沙盒走 `git worktree remove --force` 并补 `prune`，删除分支走 `git branch -d`。
  - 构建缓存仅当已被 `.gitignore` 忽略时才回收，tracked 目录一律不碰；未注册的 `../<repo>-wt-Txx` 目录必须含 `.ai/scripts/orchestrate.ps1` 才认定为本骨架产物。
  - `sync -NoGC` 可关闭当次自动回收；`gc` 与 `gc -Apply` 的语义必须在所有文档、`help` 与 `doctor` 提示中保持一致。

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

## D-17：用户文档分片与自动汇总（修复共享文档导致并行任务冲突）
- **结论**：`README.md` 与 `docs/小白操作手册.md` 是共享汇总文档，禁止写进任务 `whitelist`。改动用户可见能力的任务在 `docs/user-docs/<slug>.md` 写功能分片（一级标题 + `## README 摘要` + `## 小白操作手册` 两个非空章节），并把分片路径同时写入 `whitelist` 与 `TASK-CONFIG.user_doc`；纯内部改动 `user_doc` 填 `"N/A"`。`dispatch` 配置门禁校验 `user_doc` 必填、路径规范、已入白名单，并拒绝白名单包含共享汇总文档；`collect` 合并前校验分片与自动汇总标记，合并后扫描全部分片重写两处自动标记区块并随同一次提交落 `main`。
- **原因**：若每个用户可见任务都修改 `README.md` 与 `docs/小白操作手册.md` 并把它们写进白名单，所有任务的白名单必然重叠，`dispatch` 只能把它们串行派发，并行能力失效。分片文件天然按功能隔离，汇总由 `collect` 串行执行，文档随任务同提交更新，同时恢复并行。
- **边界**：`collect` 对 `user_doc` 缺失的旧任务卡按 `"N/A"` 兼容跳过；模板自带两份共享文档与自动汇总标记；标记区块内容由 `collect` 生成，禁止手改。

## D-18：门禁与健壮性收敛（空串绕过、doctor 用户文档预检、外部命令统一包裹）
- **结论**：
  1. `Get-TaskUserDoc` 对缺失字段与显式空串/空白统一返回 `""`，由 `dispatch` 按「缺少 user_doc 字段」拦截，不再把空串当 `"N/A"` 放行。
  2. `doctor` 第 6 项纳入 `README.md` 与 `docs/小白操作手册.md`，并预检两份共享文档的 `AUTO-USER-DOCS-*` 标记区块与 `docs/user-docs/` 现存分片格式，问题提前暴露，仍保持 9 项体检。
  3. `orchestrate.ps1` 内全部外部命令（`git`、`cmd /c`）统一经 `Invoke-QuietNative` 执行，需要文本结果的一律 `Out-String` 收敛类型。
  4. 模板 `context/CURRENT.md` 版本行说明改为「首次 `tag` 后由脚本自动改写」，不再暗示初始化后已存在 `v1.0.0` 基线。
- **原因**：`user_doc: ""` 能绕过必填门禁；共享文档或分片损坏时 `doctor` 全 PASS 直到 `collect` 才被拦，反馈太晚；PowerShell 5.1 `Stop` 模式下外部命令写 stderr 会升级为终止异常，未包裹的 `git`/`cmd /c` 调用在正常流程中存在中途炸停隐患。
- **边界**：`collect` 侧保持空 `user_doc` 与 `"N/A"` 等价的历史兼容（白名单含分片仍被预检拦截）；本改动对应技能 `v1.4.0`。

## D-19：最终收尾优化（04_REVIEW 模板、版本防漂移、技能索引深度校验、SESSION_LOG 软提醒）
- **结论**：
  1. 新增 `docs/04_REVIEW.md` 验收复盘模板并纳入 `init-project.ps1` 必检产物（模板共 40 个文件），补上 `AGENTS.md` 与 `sync` 提示一直引用但仓库缺失的文件。
  2. `Update-CurrentVersionFile` 在写入 `context/CURRENT.md` 新版本的同时，用正则同步改写 `README.md` 的「当前版本：`vX.Y.Z`」行；`collect` 与 `tag` 的 `chore(release)` 提交一并暂存 `README.md`；`doctor` 第 9 项同步校验 `README.md` 版本与主干最高 tag 一致。
  3. `doctor` 第 8 项解析 `INDEX.md` 技能清单表，逐项校验 `SKILL.md` frontmatter `version` 与登记版本一致、每个技能必须登记、`next` 指向的技能必须存在。
  4. `doctor` 第 5 项对 `context/SESSION_LOG.md` 超过 300 行输出黄色 `[WARN]` 建议归档，不参与 PASS/FAIL 判定。
  5. `.gitattributes` 统一 `* text=auto`，老项目由 `init-project.ps1` 增量补齐；`.ai/hooks/pre-commit` 仍由 `eol=lf` 单独锁定。
  6. `init-project.ps1` 对已存在的 `README.md` 与 `docs/小白操作手册.md`，若缺少 `AUTO-USER-DOCS-*` 标记区块则只追加标记区块、不改动原有内容，保证老项目增量升级后 `doctor` 第 6 项直接通过。
- **原因**：发版只改 `CURRENT.md` 会让 `README.md` 门面版本长期漂移，靠人工记忆同步必然遗漏；技能版本与索引登记脱节、`next` 指向已改名技能时，只有读到那一步才会暴露；`SESSION_LOG.md` 无上限增长会持续消耗后续会话上下文；文件真实数量与文档描述不一致会误导新用户。
- **边界**：`README.md` 未写「当前版本：`vX.Y.Z`」行时自动同步静默跳过；`SESSION_LOG.md` 超长只提醒不阻断；`doctor` 仍为 9 项，未新增体检项；本改动对应技能 `v1.5.0`。

## D-20：破坏性操作安全边界（drop 二次确认、清理不留强制后门、孤儿沙盒先核验）
- **结论**：
  1. `drop` 在执行前盘点沙盒 `git status --porcelain` 与 `main..HEAD`、以及 `feat/*` 和 `fix/*` 分支 `main..分支` 的未合并提交；存在未提交改动、未合并提交或沙盒状态无法核验时，打印清单并要求输入完整指令 `DROP <Txx>` 才继续；无风险时保留一次 `y` 确认。分支匹配补上 `fix/Txx*`，分支名统一剥离 `git branch --list` 的 `*`、`+` 前缀，避免 worktree 尚存时带 `+ ` 导致 `git branch -D` 静默失败。
  2. `Remove-WorktreeSafely` 拆出 `Remove-JunctionLinks` 并新增 `-Force` 开关：默认走不带 `--force` 的 `git worktree remove`，有未跟踪内容时 Git 会拒绝移除；`collect`（已过脏检查）与二次确认后的 `drop` 才传 `-Force`，并返回是否真正移除成功。
  3. `gc` 回收孤儿沙盒前必须核验 `.git` 存在、`git status --porcelain` 可执行且为空；无法核验或有未提交改动的一律进入 `[KEEP]` 跳过清单并写明原因。`gc -Apply` 中 worktree 类型也改走 `Remove-WorktreeSafely -Force`，孤儿目录先解除 Junction 再删。
- **原因**：原 `drop` 只问一次 `y` 就 `git worktree remove --force` 并 `git branch -D`，未提交改动与未合并提交会静默丢失；原 `gc` 对未注册目录直接删除，无法核验其中是否有未提交内容；`gc` 回收 worktree 时直接强制删除，未解除 `node_modules` 等 Junction，可能误伤主仓库依赖。
- **补充**：`tag` 命令抽出 `Update-ReadmeVersion`，无论 `CURRENT.md` 是脚本改写还是主会话手动预写，只要 `README.md` 的「当前版本」行与新 tag 不一致就同步改写并一同暂存提交，修复手动改 `CURRENT.md` 后 `tag` 只打标签、留下 `README.md` 未提交改动导致下一次 `tag` 被脏工作区阻断的问题。
- **边界**：输入不匹配时直接退出且不做任何删除；`drop` 中无法通过 `git worktree remove` 移除的目录会报错退出并保留分支，不做递归强删；`gc` 孤儿目录仅在核验干净后才删；本改动对应技能 `v1.6.0`。

## D-21：审查闭环与流程分级（review_required 门禁、两阶段审查、系统化调试、规模分级）
- **结论**：
  1. 任务卡 `TASK-CONFIG` 新增可选布尔字段 `review_required`（默认 `false`）；`dispatch` 校验其必须为布尔值，并在 `true` 时的派发口令追加审查要求提示。
  2. `collect` 新增门禁 2.5：`review_required: true` 时要求 `HANDOVER` 的 `review_spec` 与 `review_quality` 均为 `PASS` 且 `review_notes` 非空，否则 `BLOCKED` 并给出补写指引；`false` 时不拦。
  3. `verification-before-done` 升 1.5：新增第 0 步 TDD 最小循环（先失败测试再最小实现，非测试类任务须说明理由）与第 4 步两阶段审查（规格符合度 + 代码质量），`HANDOVER` 增加 `review_spec`/`review_quality`/`review_notes` 字段。
  4. `diagnosing-flow` 升 1.4：新增实现层 bug 系统化四阶段（复现、假设、单变量验证、收敛）与「同一问题连续修复 3 次失败必须停下回契约层复查」上限，补充两条新门禁报错对照。
  5. `writing-task-cards` 升 1.4：必填字段表增 `review_required` 判断标准；`INDEX` 升 1.6 同步三个技能版本与 S4/S5 出口判据。
  6. 规模分级：`AGENTS.md` 与 `WORKFLOW_REF.md` 增 L/M、S、XS 三级分流表，S 级小功能用 `01_INTENT` 三问清单、XS 级小 Bug 走 `fix/*` 极简任务卡，拿不准按高一级执行。
- **原因**：机械门禁能验证「命令跑了」，却无法验证「实现符合规格且质量达标」，缺少审查记录时问题要到集成或上线才暴露；TDD 先失败再通过的顺序能防止测试永远写不出失败场景；调试连续试错会不断累积无效改动，设三次上限倒逼回到契约层；小改动走满 S1 到 S5 摩擦过大，用户容易绕过流程。
- **边界**：`review_required` 缺省按 `false` 处理，不破坏旧任务卡；审查结论由子会话自审填写，`collect` 只校验字段取值与非空，不做语义判断；`review_notes` 为空或以套话充数仍可能漏过，由主会话收尾复盘抽查；`doctor` 仍为 9 项；本改动对应技能 `v1.7.0`。

## D-22：外部参考资料落盘（docs/references 目录、索引登记、缺资料禁止猜接口）
- **结论**：
  1. 新增 `docs/references/INDEX.md` 模板作为参考资料唯一入口，内含存放规则与「文件 | 来源 | 记录日期 | 用途 / 关联任务」索引表；目录下按「一份资料一个文件」保存，文件名只用小写字母、数字与连字符。
  2. `AGENTS.md` 新增核心红线 8：用户在对话中提供的 API 文档、字段说明、样例报文与外部链接，必须先存入 `docs/references/` 并登记索引，再用于需求、契约与实现；主会话启动流增加第 0 步，角色 A 唤醒与角色 B 状态声明补读索引，子会话缺资料设 `BLOCKED`。
  3. `doctor` 第 6 项纳入 `docs/references/INDEX.md` 并校验「文件 | 来源」索引表头；`init-project.ps1` 必检产物增加该文件，模板共 41 个文件。
  4. `grillme` 升 1.2、`freezing-spec` 升 1.1：收到资料先落盘再拷问；外部接口字段以落盘资料为准，禁止凭空编写第三方接口；`INDEX` 升 1.7；`01_INTENT.md` 增「参考资料」行，`02_SPEC.md` 头部增加外部资料指向。
- **原因**：用户提供的接口文档只留在聊天记录里，上下文压缩或换会话后即丢失，不同子会话各自凭记忆转述会出现字段名、错误码不一致；`docs/` 是唯一事实来源，外部原始资料必须与需求、契约分开存放并建立可检索的索引。
- **边界**：`doctor` 只校验索引文件存在与表头存在，不校验每份资料的真实性或是否登记完整；资料原文的准确性由提供方负责，会话只做保存与要点摘录；并行任务默认由主会话在 `main` 落盘，子会话新增资料须列入任务卡 `whitelist`；`doctor` 仍为 9 项；本改动对应技能 `v1.8.0`。

## D-23：开发测试过期文件清理增强（扩大回收范围、自动触发、体检预警）
- **结论**：
  1. GC 覆盖面扩大：`$GcCacheNames` 由 18 项扩到 31 项，新增测试报告/覆盖率/前端缓存与临时目录（`htmlcov`、`test-results`、`test-output`、`playwright-report`、`blob-report`、`.vite`、`.svelte-kit`、`.angular`、`.cache`、`tmp`、`temp`、`.tmp`、`.temp`、`target` 等）；新增 `$GcFilePatterns` 15 个临时/测试文件通配符（`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.swp`、`*.tsbuildinfo`、`.coverage`、`.eslintcache`、`.DS_Store` 等）；新增 `$GcProtectedRelPaths` 保护 `.git`、`.workbuddy`、`docs`、`context`、`.ai\scripts`、`.ai\skills`、`.ai\hooks`。
  2. 自动触发补齐：原 `sync` 与 `collect` 收尾已自动清理，本轮新增 `dispatch` 末尾自动清理；`doctor` 第 9 项之后以 `[WARN]` 提示可回收残留数量、体积与 `gc -Apply` 命令（不参与 PASS/FAIL，仍为 9 项）。
  3. 判定更稳：目录类残留用内部最新文件时间判断是否过期；删除目录前检查联接与符号链接，发现即保留并 `[KEEP]`；所有残留仍必须同时满足「被 `.gitignore` 忽略」「未被 Git 跟踪」「早于保留期」。
  4. 模板 `.gitignore` 补充 `/tmp/`、`/temp/`、`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage`、`htmlcov/`、`test-results/`、`playwright-report/` 等忽略规则，`init-project.ps1` 对老项目增量补齐同一组缺失行。
- **原因**：原 GC 只识别少数固定缓存目录与 `.ai/logs` 日志，测试报告、覆盖率、临时目录与 `*.tmp` 类文件不在回收范围，项目开发中仍会持续堆积；自动清理只在 `sync` 触发，`dispatch` 与日常体检看不到垃圾预警；目录 `LastWriteTime` 在文件原位修改时不会更新，可能误删仍在使用的缓存。
- **边界**：tracked 文件永不删除；`node_modules`、`.venv`、`venv` 等昂贵依赖不在回收名单，避免长期依赖被清；保留期仍默认 7 天，可在 `orchestrate.ps1` 顶部 `$GcRetentionDays` 调整；`doctor` 的 `[WARN]` 不改变 9 项 PASS/FAIL 计数；本改动对应技能 `v1.9.0`。

## D-24：定位提速与轻量化护栏（缩小范围顺序、修复根因留痕、体量预算提醒）
- **结论**：
  1. `diagnosing-flow` 升 1.5：实现层 bug 新增第 0 步「先缩小范围」，固定顺序为读报错原文与栈顶行号、查 `docs/PROJECT_MAP.md` 找模块与最近改动、只在命中文件内搜索并读命中附近约 40 行、查最近提交与任务回执、稳定复现后再进四阶段；新增反例「禁止一上来全仓通读」。
  2. `HANDOVER` 新增 `repro_cmd`（复现命令）与 `root_cause`（一句话根因）字段；`collect` 新增门禁 2.6，`fix/*` 修复任务缺任一字段直接 `BLOCKED`；归档时根因自动写入 `docs/PROJECT_MAP.md` 摘要列与 `context/SESSION_LOG.md`，供后续按关键词检索；`verification-before-done` 升 1.6 要求保留回归用例与可定位报错信息（含文件函数、关键输入、期望与实际，不吞堆栈）。
  3. 轻量化：`research-open-source` 升 1.3 固化依赖选择顺序（原生能力 > 标准库 > 小型专用库 > 重型框架）并要求体积与传递依赖数据；`freezing-spec` 升 1.2 在 `02_SPEC.md` 依赖清单增「安装体积 / 传递依赖」列；`writing-task-cards` 升 1.5 增修复任务默认不新增依赖与轻量化边界。
  4. 体量预算：`orchestrate.ps1` 顶部新增 `$BudgetAgentsLines`（200）、`$BudgetSkillLines`（150）、`$BudgetScriptLines`（2500）、`$BudgetDiffLines`（400）、`$BudgetDiffFiles`（8）；`doctor` 对文档与技能超预算打印 `[WARN]`，`collect` 对单任务改动超预算打印 `[BUDGET]`，均不参与 PASS/FAIL 且不阻断合并。
  5. `AGENTS.md` 红线 4 补依赖体积与修 Bug 不新增依赖，编码底线增第 5 条「报错可定位」；`WORKFLOW_REF.md` 增轻量化约定与预算配置表；`INDEX` 升 1.8；本改动对应技能 `v1.10.0`（项目 `v1.0.19`）。
- **原因**：定位慢通常源于一上来通读大量无关代码；修复根因不留痕会让同类问题反复从头排查；依赖与文档无上限增长会让轻量框架反过来变成负担。固定缩小范围顺序、把根因沉淀到可检索位置、用软预算提醒膨胀，成本低且不引入任何第三方依赖。
- **边界**：体量 WARN 与 BUDGET 只提醒不阻断，阈值可在脚本顶部调整；`repro_cmd` 与 `root_cause` 缺失拦截只针对 `fix/*`，普通任务可留空；根因是否实质正确无法用脚本判断，依赖审查与收尾复盘抽查；本次未新增文件、未新增技能、未引入第三方依赖，模板文件数保持 41 个。

## D-25：项目地图任务号写入归档链接（一键回看归档任务卡）
- **结论**：
  1. `orchestrate.ps1` 的 `Update-ProjectMap` 新增 `$ArchiveRelPath` 参数；`collect` 写归档任务卡时同步记录 `archive/<YYYY-MM>/<归档文件名>`，模块登记表的任务号单元格输出为 `[`T01`](archive/YYYY-MM/文件名)` 相对链接，路径各段做 URL 编码；归档文件未写出时退回纯文本 `T01`。
  2. 模板 `docs/PROJECT_MAP.md`、`docs/WORKFLOW_REF.md`、`docs/小白操作手册.md`、`references/protocol-details.md` 同步说明；归档文件位置仍在 `docs/archive/<YYYY-MM>/`，链接为相对 `docs/` 的路径，在 GitHub 与本地 Markdown 预览中均可点击。
- **原因**：项目地图原本只显示任务号文本，查看归档回执需要手工到 `docs/archive/` 按月查找；任务号改为相对链接后可直接点开归档任务卡，排障与复盘更方便。
- **边界**：仅对之后新归档的任务生效，历史行保持原样；任务号链接依赖归档文件存在，文件被手工删除时链接失效；不改变归档路径、目录结构与 9 项体检；本次未新增文件、未新增技能、未引入第三方依赖，模板文件数保持 41 个；本改动对应技能 `v1.11.0`。

## D-26：初始化脚本新增流程规则升级模式（`-UpgradeRules`）
- **结论**：
  1. `scripts/init-project.ps1` 新增 `-UpgradeRules` 开关：对已存在且与最新模板内容不一致的流程约束文件（`AGENTS.md`、多端入口指针、`.ai/` 下脚本/钩子/技能库、`docs/WORKFLOW_REF.md`）先按相对路径备份到 `.ai/logs/backup-<时间戳>/` 再覆盖；内容一致的打印 `[LATEST]` 跳过；`-Force` 仍为全量重置且优先。
  2. 升级不覆盖业务与用户数据：`context/`、`docs/01_INTENT.md`、`docs/02_SPEC.md`、`docs/03_RESEARCH.md`、`docs/PROJECT_MAP.md`、`docs/04_REVIEW.md`、`docs/references/INDEX.md`、两份共享文档与已有用户文档保持原样；`.gitignore`、`.gitattributes` 继续无损增量补齐；缺失文件仍自动补齐。
  3. 备份位于 `.ai/logs/` 下，已被 `.gitignore` 忽略并由 `gc` 按 7 天保留期回收；需要长期保存时手工转存。
- **原因**：默认模式会跳过已存在的规则文件，存量项目无法获得后续新增的红线与门禁；全量覆盖又可能丢项目定制规则。升级模式把「规则统一」与「业务数据保留」分开处理，并提供可回滚备份。
- **边界**：被覆盖的规则文件中如含项目自定义补充，需要从备份手工合并；升级不会改动 `context/` 决策记录与业务文档；本改动对应技能 `v1.12.0`。

## D-27：垃圾回收扩展旧构建、旧安装包、根目录测试产物与系统临时区
- **结论**：
  1. `orchestrate.ps1` 顶部新增 5 个 GC 配置：`$GcLegacyBuildPatterns`（默认 `@("dist-*", "build-*")`，支持通配符，不含通配符时目录自身作为候选）、`$GcKeepBuildPaths`（默认空，始终保留的当前构建路径）、`$GcReleaseDirPrefix`（默认 `release-v`，留空关闭）、`$GcTempWorkspaceDir`（默认空，留空关闭）、`$GcRootTestFilePatterns`（默认空，留空关闭）。
  2. 旧构建与旧安装包回收：仅处理被 `.gitignore` 忽略、无 tracked 文件且超期的目录；旧安装包始终保留「版本号最高/最新修改 + `package.json` 的 `build.directories.output` + 前缀加当前版本号」；与 `$GcKeepBuildPaths` 存在父子包含关系的路径整项跳过，避免父目录（如 `backend\dist`）被缓存规则当作整目录回收。
  3. 系统临时区：只处理 `$GcTempWorkspaceDir` 下超期且不含 `.git` 的旧目录，以及通过 `git worktree list --porcelain` 确认注册在该区内的本仓库 worktree；后者必须 `git status --porcelain` 干净且超期，删除走 `Remove-WorktreeSafely -Force` 与 `git worktree prune`；有改动或无法核验的外部沙盒进入 `[KEEP]`，含 `.git` 或目录联接的目录跳过。
  4. 根目录测试产物只匹配仓库根目录（路径不含分隔符）的文件；所有新增目标统一按规范化全路径去重，加入目标前仍做 ignored 与无 tracked 校验。
  5. 文档同步：`AGENTS.md`、`docs/WORKFLOW_REF.md` 配置表与回收规则表、`references/protocol-details.md` 与模板 `CURRENT.md` 同步。
- **原因**：长期迭代项目会堆积旧构建目录、旧安装包、系统临时区旧沙盒会话与仓库根目录测试文件；直接扩大 `$GcCacheNames` 会扩大误删面。把项目特有的路径规则提升为顶部配置，并统一复用「ignored + 无 tracked + 超期」与保留白名单，可以在不牺牲安全边界的前提下回收数 GB 级冗余。
- **边界**：模板默认只启用通用低风险项（`dist-*`、`build-*` 与 `release-v`）；`$GcTempWorkspaceDir` 与 `$GcRootTestFilePatterns` 默认空，由项目按需配置，`$GcTempWorkspaceDir` 若指向多项目共享目录会回收其中超期的非 Git 目录，文档要求只配置本项目专用临时区；`-UpgradeRules` 覆盖规则文件时会覆盖项目在顶部做的 GC 定制，需从备份手工合并；本改动对应技能 `v1.13.0`。

## D-28：合并后分支彻底清理、派发并行校验与老项目偏离自检
- **结论**：
  1. `orchestrate.ps1` 新增 `Remove-TaskBranchArtifacts`：统一移除沙盒 -> `git worktree prune` -> 删除本地分支并复核 -> 存在 `origin` 且远端有同名分支时 `git push origin --delete`，返回 `[CLEAN]`/`[WARN]` 摘要；`collect` 第 `[6/6]` 步与 `drop` 共用；清理失败只告警不阻断已完成的提交与 tag，`dispatch` 遇到分支存在但缺沙盒直接 `BLOCKED` 并提示先 `drop <Txx>`。
  2. `orchestrate.ps1` 新增 `Write-ParallelPlanReport` 与 `Get-WhitelistOverlap`：`dispatch` 分波后输出 `[PARALLEL]` 可并行任务数与波次，或 `[SERIAL]` 逐波列出串行任务、重叠文件与拆分建议；仅 1 个 READY 任务时也提示拆卡提速；沙盒已存在时提示复用，不重复开会话；`sync` 待派发提示写清 READY 数量与并行校验入口。
  3. `doctor` 新增多端入口指针漂移 `[WARN]`（只告警，9 项 PASS/FAIL 计数不变）；`init-project.ps1` 新增第 `[3/6]` 步老项目偏离自检：已有 `AGENTS.md`/入口指针未含本流程规则、`main` 历史直接提交业务文件、非规范分支与残留任务分支、`core.hooksPath` 被替换、旧版规则文件残留、初始化前未提交改动，逐项给出可执行建议；结尾输出按 loop 规范开发的固定闭环。
  4. 文档同步：`AGENTS.md` 第四节并行派发与自动合并、`docs/WORKFLOW_REF.md` 命令表与健壮性约定、`references/protocol-details.md`、`SKILL.md`（升 `v1.14.0`，对应项目 `v1.0.23`）、模板 `CURRENT.md`；模板仍为 41 个文件，未新增技能或依赖。
- **原因**：合并后残留的沙盒目录与分支会占磁盘并干扰下一轮派发；一轮只跑一个子任务会线性拉长交付时间，需要在派发时就把并行机会与串行原因显式打印出来；老项目原有习惯（旧规则文件、main 直提、旧分支）会让新流程形同摆设，需要初始化时体检并给出迁移指引。
- **边界**：远端分支只在 `origin` 存在且远端确有同名分支时才删除，推送失败仅告警；`doctor` 指针漂移只告警不阻断；老项目自检只提示不自动删除任何旧文件、旧分支或改写历史。
## D-29：吸收 ponytail 的编码节俭与审查纪律
- **结论**：
  1. `AGENTS.md` 编码底线第 2 条扩写为「对方案偷懒，对阅读不偷懒」：动手前读清调用链与约束，交付汇报写明跳过的优化项与仍存在的风险；有意简化在代码处写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释，主会话复盘时用 `git grep -n "SHORTCUT:"` 登记到 `docs/04_REVIEW.md` 新增的第五节技术债台账。
  2. `verification-before-done` 升 1.7：核心原则补「少写代码不等于少读代码」；第 4 步 `review_notes` 必须按四要素书写（`做什么` / `哪里错` / `怎么修` / `不修会怎样`）；上一轮提出但本轮决定不修的问题写明「发现 + 不修理由 + 后续建议」，供下一轮审查者先读；代码质量检查纳入 `SHORTCUT` 注释核对。
  3. `writing-task-cards` 升 1.6：`review_required` 说明补四要素要求；`collect` 门禁 2.5 仍硬校验 `review_notes` 非空，缺四要素标签时打印 `[WARN]` 不阻断；`dispatch` 派发口令提示四要素写法。
  4. 文档同步：`docs/WORKFLOW_REF.md`、`references/protocol-details.md`、`.ai/skills/INDEX.md`（升 1.9）、`SKILL.md`（升 `v1.15.0`，对应项目 `v1.0.24`）；模板仍为 41 个文件，未新增技能或依赖。
- **原因**：ponytail 的「减法阶梯」与本项目编码底线「简洁第一」一致，但它的编排能力无法替代本流程；真正可补的是三点纪律：审查意见说清「做什么 / 哪里错 / 怎么修 / 不修会怎样」、被拒发现连理由传给下一轮审查、有意简化用注释留痕并汇总成技术债台账。缺少这些，审查记录会退化成「已审查」，简化会变成无人知晓的暗坑。
- **边界**：四要素只做 `[WARN]` 软校验，不增加合并阻断面；`SHORTCUT` 注释靠子会话自觉与审查抽查，不做强制门禁；多端入口指针漂移 `[WARN]` 已在 D-28 落地，本轮不重复改动。

## D-30：修复 Update-SessionLog 反引号转义导致 SESSION_LOG 出现 VT 控制字符
- **结论**：`.ai/scripts/orchestrate.ps1` 的 `Update-SessionLog` 在双引号 here-string（`@" ... "@`）中给 Markdown 行内代码 `verify_cmd` 只用了单个反引号，PowerShell 把反引号 + 字母 v 解释为垂直制表符（VT，0x0B），导致 `collect` 追加到 `context/SESSION_LOG.md` 的「验证结果」行变成 `门禁 4 <VT>erify_cmd`。现已改为双反引号转义（与同行 main 的转义写法一致），输出恢复为正常的 Markdown 行内代码；`SKILL.md` 升 `v1.15.1`（对应项目 `v1.0.25`），模板仍为 41 个文件。
- **原因**：PowerShell 双引号字符串与 here-string 中反引号是转义符，Markdown 行内代码的反引号必须双写，或改用单引号字符串拼接；单反引号后跟字母会被吞为控制字符（v = VT、n = 换行、t = 制表符等）。
- **边界**：只修复日志行的 Markdown 反引号转义，不改动日志字段与归档格式；修复后已用最新模板初始化临时项目并执行 fix 任务 `dispatch` → `collect` 端到端验证，`context/SESSION_LOG.md` 不含 VT 控制字符且正确显示 `verify_cmd` 行内代码。

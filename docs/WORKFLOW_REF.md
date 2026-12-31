# WORKFLOW_REF — 标准任务单模板与调度引擎 V3 详表

> 本文件为 `AGENTS.md` 的按需查阅手册（拆分放置以防主规则文件体积触及 24 KB 截断上限）。拆解任务卡或排查调度引擎细节时阅读本文件。

---

## 一、 标准任务单模板（`docs/tasks/Txx-<slug>.md` 严禁擅自删改标记）

外层围栏使用 4 个反引号，内部两个 JSON 块保持 3 个反引号，避免 Markdown 解析器提前截断。

````markdown
---
task_id: T01
title: <任务简明标题>
wave: 1
status: READY
branch: feat/T01-slug
---

# [T01] <任务名称>

## 1. 需求切片与防跑偏边界
- **核心目标**：<2 句话明确范围>
- **严禁事项**：<明确禁止顺手重构或改动的内容>

## 2. 机器可读配置锁（脚本硬校验依据，严禁破坏 JSON 格式）
<!-- TASK-CONFIG-START -->
```json
{
  "depends_on": [],
  "whitelist": [
    "src/example/module.py",
    "tests/test_module.py",
    "docs/user-docs/example-module.md"
  ],
  "verify_cmd": "pytest tests/test_module.py",
  "research_id": "RC-01",
  "user_doc": "docs/user-docs/example-module.md",
  "review_required": false
}
```
<!-- TASK-CONFIG-END -->

`research_id` 取值规则：指向 `docs/03_RESEARCH.md` 中已冻结的 `RC-xx`；纯业务逻辑任务填 `"N/A"`；`fix/*` 快速通道可留空。`dispatch` 会校验该编号能否在调研报告中命中，命中失败直接 `BLOCKED`。

`user_doc` 为必填字段：用户可见改动填功能分片路径（必须同时在 `whitelist` 中），纯内部改动填 `"N/A"`。`README.md` 与 `docs/小白操作手册.md` 是共享汇总文档，严禁写进 `whitelist`；`dispatch` 会直接拦截，`collect` 会拒绝合并。用户可见的功能说明按下方分片模板写。

`review_required` 为可选布尔值，默认 `false`：跨文件接口变化、新增或改动公共命令、数据结构变化、并发与删除逻辑填 `true`，其余填 `false`。填 `true` 时，子会话必须完成 `verification-before-done` 第 4 步两阶段审查，`HANDOVER` 的 `review_spec` 与 `review_quality` 均为 `"PASS"` 且 `review_notes` 按四要素（`做什么` / `哪里错` / `怎么修` / `不修会怎样`）书写且非空，否则 `collect` 拒绝合并；缺少四要素标签时只打印 `[WARN]` 不阻断。写成字符串或数字会被 `dispatch` 拦截。

## 3. 交付形式与必过测试案例
- **对外接口/命令**：`<精确签名或 CLI 用法>`
- **测试案例**：
  - `TC-01`（正常主路径）：输入 `<X>` -> 期望 `<Y>`
  - `TC-02`（边界/空值）：输入 `<边界值>` -> 期望 `<Z>`
  - `TC-03`（异常容错）：模拟 `<异常>` -> 不崩溃，返回明确错误提示

## 4. 最小可用期望 (MVE 人类 1 分钟验收底线)
- **验收标准**：<用大白话写清跑完 verify_cmd 后应看到什么结果>

---

## 5. 交付回执与主进程交接指令（子会话完成后严格填写下方 JSON）
<!-- HANDOVER-START -->
```json
{
  "status": "PENDING",
  "mve_passed": false,
  "delivered_files": [],
  "public_interface": "",
  "mve_evidence": "",
  "blockers": "",
  "next_action": "",
  "context_notes": "",
  "repro_cmd": "",
  "root_cause": "",
  "review_spec": "",
  "review_quality": "",
  "review_notes": ""
}
```
<!-- HANDOVER-END -->
````

`review_notes` 四要素写法：`做什么：<改动与审查范围>`；`哪里错：<文件:行号 与问题，没有写未发现问题>`；`怎么修：<修复方式，无需修复写无需修复>`；`不修会怎样：<后果与影响范围，没有写不适用>`。上一轮审查提出但本轮决定不修的问题，必须写明「发现 + 不修理由 + 后续建议」，供下一轮审查者先读。

有意做的简化在代码处写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>`，主会话收尾复盘时运行 `git grep -n "SHORTCUT:"` 汇总进 `docs/04_REVIEW.md` 的技术债台账。

`repro_cmd` 与 `root_cause` 是修复任务必填字段：`fix/*` 任务必须填写「最短稳定复现命令或测试命令」与「一句话根因」，`collect` 门禁 2.6 校验非空，归档时根因自动写入 `docs/PROJECT_MAP.md` 摘要列与 `context/SESSION_LOG.md`，便于后续按关键词检索；普通 `feat/*` 任务可留空。

### 用户文档分片模板（`docs/user-docs/<slug>.md`）

改动用户可见能力的任务把分片写在本任务专属文件里，不直接改 `README.md` 与 `docs/小白操作手册.md`。文件名只用小写字母、数字与连字符（例如 `docs/user-docs/login-command.md`）。分片保留在仓库中作为功能文档原件，`collect` 自动把它汇总进两份共享文档的自动标记区块。

````markdown
# 登录命令

## README 摘要

提供登录命令，支持账号密码登录并返回会话令牌。

## 小白操作手册

1. 打开 PowerShell 并进入项目目录。
2. 执行下面的命令并按提示输入账号密码：

   ```powershell
   powershell.exe -NoProfile -File .\login.ps1 -User demo
   ```

3. 看到「登录成功」即完成。
````

规则：

1. 一级标题、`## README 摘要`、`## 小白操作手册` 三处都必须存在且内容非空，否则 `collect` 直接 `BLOCKED`。
2. 分片正文内不要使用 `#`、`##`、`###` 级标题，可用列表、粗体与代码块，避免汇总后标题层级错乱。
3. 多个任务各自新建或修改不同 slug 的分片即可并行；两个任务写同一个分片时白名单重叠，`dispatch` 会自动把它们排到不同波次，与同一功能串行修改的语义一致。
4. 共享文档中 `<!-- AUTO-USER-DOCS-README-START -->` 与 `<!-- AUTO-USER-DOCS-GUIDE-START -->` 标记区块内的内容由 `collect` 自动生成，任何任务与主会话不要手改。

---

## 二、 调度引擎 V3 接口规范（`orchestrate.ps1`）

**引擎共 8 个命令：`dispatch`、`sync`、`collect`、`drop`、`doctor`、`gc`、`tag`、`help`。**

### 1. 调用方式

本机 PowerShell 执行策略会拦截直接运行的 `.ps1`，统一使用完整前缀调用：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 help
```

### 2. 命令清单

| 命令 | 可直接运行的完整命令 | 作用 | 前置条件 |
| --- | --- | --- | --- |
| `help` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 help` | 打印全部命令的简明用法 | 无 |
| `doctor` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor` | 只读体检 9 项工程环境健康度（钩子路径、LF、BOM、`STATE.md` 忽略、`CURRENT.md`（含 `SESSION_LOG.md` 超 300 行与文档/脚本体量超预算的 `[WARN]`）、入口与用户文档汇总、`03_RESEARCH.md` 冻结区、技能库索引与元数据（`SKILL.md` 版本须与 `INDEX.md` 登记一致、`next` 目标须存在）、`CURRENT.md` 与 `README.md` 版本号同主干最高 tag 一致；尚无 tag 时跳过第 9 项） | 无 |
| `dispatch` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 dispatch` | 扫描 `docs/tasks/` 中 `status: READY` 的任务，依次过任务卡配置门禁（编号唯一、分支匹配、白名单非空且无通配、禁止包含共享汇总文档、`verify_cmd` 非空、`user_doc` 必填且路径规范并写入白名单、`review_required` 若出现须为布尔值、`depends_on` 已归档）、契约门禁与调研门禁，再按白名单重叠与 `depends_on` 自动分波，并输出并行校验报告：`[PARALLEL]` 可并行任务数与波次，或 `[SERIAL]` 逐波列出串行原因（重叠文件）与拆分建议；同波并行建沙盒并打印会话名与一键口令（`review_required: true` 时在口令中提示审查要求）；沙盒已存在打印复用提示，分支存在但无沙盒直接 `BLOCKED` 并提示先 `drop Txx` | 主仓库在 `main`，`docs/` 无未提交改动，非 `fix/*` 任务要求 `docs/02_SPEC.md` 已冻结 |
| `sync` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync` | 穿透各沙盒读取实时状态、统计提交数、检测日志停滞，局部刷新 `docs/STATE.md` 的 `AUTO-BOARD`；发现 `READY_FOR_MERGE` 任务时在主仓库干净的前提下自动 `collect`（可用 `-NoAutoMerge` 关闭） | 无 |
| `collect` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 collect T01` | 执行六道硬门禁（含修复任务门禁 2.6：`fix/*` 的 `HANDOVER` 必须填 `repro_cmd` 与 `root_cause`） -> 改动面超预算时打印 `[BUDGET]` 提醒 -> Squash 合并 -> 冒烟 -> 预检并自动汇总用户文档分片到 `README.md` 与 `docs/小白操作手册.md` -> 归档任务卡 -> 追加 `PROJECT_MAP.md`（含根因，任务号链接到归档任务卡）与 `context/SESSION_LOG.md` -> 解锁下游 -> **同提交写入 `context/CURRENT.md` 新版本号并打主干版本 tag**（失败即阻断收尾） -> 清理沙盒、本地分支、远端同名分支并 `git worktree prune`（输出 `[CLEAN]`/`[WARN]`） -> 重跑 `sync`（带 `-NoAutoMerge` 防递归） | 主仓库在 `main` 且干净，沙盒无未提交改动 |
| `drop` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 drop T01` | 先盘点未提交改动与未合并到 main 的提交：有风险时列出文件清单与提交列表，要求输入完整指令 `DROP T01` 才继续；无风险时输入 `y`。确认后解除 Junction 映射并销毁指定任务沙盒、临时分支（同时覆盖 `feat/*` 与 `fix/*`）与远端同名分支，刷新 worktree 元数据后自动 `sync` | 无风险输入 `y`；存在未提交改动或未合并提交时必须输入 `DROP <Txx>` |
| `tag` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 tag` | 主会话直接提交到 `main` 后收尾：当前提交未带版本 tag 时，按主干最高 `vX.Y.Z` 取 patch 加一；若 `CURRENT.md` 版本行尚未改成新版本，自动补写并同步 `README.md` 的「当前版本」行（`CURRENT.md` 已手动预写时也会单独核对并同步 `README.md`），生成一条 `chore(release)` 收尾提交，再打新 tag | 主仓库在 `main` 且干净；当前提交已带 tag 则跳过 |
| `gc` | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 gc` | 扫描并列出可回收垃圾（超期日志、旧备份、孤儿沙盒、已合并分支、构建缓存、旧构建产物、旧安装包目录、根目录测试产物、系统临时区旧目录与外部旧沙盒）；孤儿与外部沙盒须先核验干净才能回收，无法核验或有改动的一律保留；加 `-Apply` 才真正删除 | 无。`gc` 默认只预览，`gc -Apply` 才删除 |

### 3. `collect` 的六道门禁

全部通过才会合并；源码注释用「门禁 0 到 4」标记前置校验，终端用 `[1/6]` 到 `[6/6]` 标记整体步骤：

1. **主仓库状态核验**（门禁 0）：必须在 `main` 分支且 `git status --porcelain` 为空。
2. **沙盒漏提交检查**（门禁 1）：沙盒有未提交改动则拒绝合并。
3. **交接回执完整性**（门禁 2、门禁 2.5 与门禁 2.6）：`HANDOVER` JSON 缺失、`status` 不为 `READY_FOR_MERGE` 或 `mve_passed` 不为 `true` 则拒绝合并，且要求 `branch` 非空；任务卡 `TASK-CONFIG.review_required` 为 `true` 时，`review_spec` 与 `review_quality` 不为 `PASS` 或 `review_notes` 为空同样拒绝合并（`review_notes` 缺四要素标签只打印 `[WARN]`）；`fix/*` 修复任务的 `repro_cmd` 或 `root_cause` 为空也拒绝合并。
4. **文件白名单物理核查**（门禁 3，`[1/6]`）：校对沙盒当前分支与任务卡一致，比对 `git -c core.quotepath=false diff --name-only --no-renames main...<branch>` 与 `TASK-CONFIG.whitelist`，越界文件一律拦截；任务卡 `whitelist` 含 `README.md` 或 `docs/小白操作手册.md` 时直接拒绝合并。
5. **验收命令实测**（门禁 4，`[2/6]`）：在沙盒内亲自重跑 `verify_cmd`，退出码非 0 则拦截。
6. **主干集成冒烟与防篡改归档**（`[3/6]`~`[6/6]`）：Squash 合并后、Commit 前在 `main` 跑 `$SmokeTestCmd`；归档任务卡保留 `main` 冻结的规则/白名单区，仅拼入沙盒 `HANDOVER` 回执，防止归档文档被篡改。合并前先确认 `context/CURRENT.md` 存在可更新的版本行；提交时同提交把版本号写成下一个 tag，提交成功后打该 tag；tag 失败直接报错退出并提示修复命令，不打印 `[DONE]`、不清理沙盒。清理阶段由 `Remove-TaskBranchArtifacts` 统一完成：移除沙盒目录 -> `git worktree prune` -> 删除本地分支并复核确实已删除 -> 若存在 `origin` 远程且远端有同名分支则 `git push origin --delete`；逐项输出 `[CLEAN]`，失败打印 `[WARN]` 与手动修复命令，不阻断 `[DONE]`。

合并方式为 `git merge --squash`，提交信息为 `feat(<Txx>): <标题> [门禁通过并已归档]`。

**用户文档分片与自动汇总**（属于门禁 3 与门禁 4 之间的配套校验）：

- `TASK-CONFIG.user_doc` 非 `"N/A"` 时，合并前校验路径规范、已写入 `whitelist`、沙盒分片包含一级标题与 `## README 摘要`、`## 小白操作手册` 两节且非空，现存分片均可解析，`README.md` 与 `docs/小白操作手册.md` 均含自动汇总标记；任一失败拒绝合并。
- Squash 合并后、提交前扫描 `docs/user-docs/*.md` 重写两处自动标记区块（`AUTO-USER-DOCS-README-START/END` 与 `AUTO-USER-DOCS-GUIDE-START/END`），随同一提交落 `main`。
- `user_doc` 为 `"N/A"` 时跳过汇总；缺失或为空串会被 `dispatch` 拦截，禁止把空串当作 `"N/A"` 放行；白名单包含 `docs/user-docs/` 分片但未填 `user_doc` 会被拦截。

**提交与 `pre-commit` 钩子的协作机制**：脚本在 Commit 前设置 `AI_SQUASH_MERGE=1`，并将门禁 3 核验的真实 Git 路径以纯 LF 写入 `.ai/logs/.squash_allowlist`。钩子同时校验变量与白名单才放行。任何分支统一拦截新增/修改密钥文件（`.env`、`*.key`、`*.pem` 等），删除密钥清理予以放行；在 `main` 用 `--no-renames -z` NUL 分隔读取暂存路径，并在提交 `docs/` 或 Squash 合并未含 `context/CURRENT.md` 时打印黄色软提醒。

### 4. 引擎顶部可调配置（`orchestrate.ps1`）

| 变量 | 默认值 | 作用 |
| --- | --- | --- |
| `$SharedDepDirs` | `@("node_modules", ".venv", "venv")` | 派发时通过 Windows Junction 零拷贝映射到沙盒的依赖目录 |
| `$CopyEnvFiles` | `@(".env.test", ".env.example")` | 派发时复制到沙盒的测试环境文件，严禁把 `.env` 生产密钥加入 |
| `$SmokeTestCmd` | `""` | Squash 合并后、Commit 提交前的主干冒烟命令，留空跳过 |
| `$HeadlessAgentCmd` | `""` | 无头子会话命令模板，留空只建沙盒打印口令 |
| `$StallMinutes` | `10` | `RUNNING` 日志超过该分钟数无更新则标记 `STALLED` |
| `$GcRetentionDays` | `7` | 垃圾回收保留期，早于该天数的日志、备份、孤儿沙盒、开发测试残留与构建缓存才会被清理 |
| `$GcCacheNames` | `__pycache__`、`.pytest_cache`、`dist`、`build`、`.cache`、`tmp`、`temp` 等 31 项 | 允许回收的缓存/测试报告/临时目录名，仅当已被 `.gitignore` 忽略且未被跟踪时才生效；`node_modules`、`.venv` 等昂贵依赖不在列表内，永不回收 |
| `$GcFilePatterns` | `*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.swp`、`*.tsbuildinfo`、`.coverage`、`.DS_Store` 等 15 项 | 允许回收的临时/测试文件通配符，仅当已被 `.gitignore` 忽略且未被跟踪时才生效 |
| `$GcProtectedRelPaths` | `.git`、`.workbuddy`、`docs`、`context`、`.ai\scripts`、`.ai\skills`、`.ai\hooks` | 受保护路径前缀，即使被忽略也绝不进入回收清单 |
| `$GcBranchPrefixes` | `feat`、`fix` | 允许按「已合并且任务卡已归档」回收的分支前缀 |
| `$GcLegacyBuildPatterns` | `@("dist-*", "build-*")` | 旧的、可再生成的构建产物目录模式（相对仓库根目录，支持通配符；不含通配符时该目录自身作为候选）；仅回收被 `.gitignore` 忽略、无 tracked 文件且超期的目录，默认 `dist-*` / `build-*` 可按项目需要改为 `backend\dist\*`、`backend\build` 等，留空关闭 |
| `$GcKeepBuildPaths` | `@()` | 始终保留的构建路径（相对仓库根目录，精确或父子包含关系，例如当前构建输出 `backend\dist\workbench-backend`）；与旧构建回收或缓存回收存在父子包含关系时整项跳过，避免父目录被连带删除 |
| `$GcReleaseDirPrefix` | `release-v` | 仓库根目录旧安装包目录前缀；留空关闭。始终保留版本号最高与最新修改的目录、`package.json` 的 `build.directories.output` 指向目录、以及「前缀 + 当前版本号」目录，其余超期且被忽略的目录才回收 |
| `$GcTempWorkspaceDir` | `""` | 工作流系统临时区（留空关闭，示例 `Join-Path ([IO.Path]::GetTempPath()) "opencode"`）；只回收其中超期且不含 `.git` 的旧目录，以及本仓库注册在该区内、干净且超期的旧 worktree；有改动或无法核验的外部沙盒进 `[KEEP]`。只指向本工作流专用目录，避免误删其他项目的非 Git 临时文件 |
| `$GcRootTestFilePatterns` | `@()` | 仅匹配仓库根目录（不扫子目录）、已被 `.gitignore` 忽略且超期的旧测试产物通配符（留空关闭，示例 `".agent-browser-*.html"`、`"*.png"`） |
| `$BudgetAgentsLines` | `200` | `AGENTS.md` 行数提醒线，超过时 `doctor` 打印 `[WARN]`，不阻断 |
| `$BudgetSkillLines` | `150` | 单个 `SKILL.md` 行数提醒线，超过时 `doctor` 打印 `[WARN]` |
| `$BudgetScriptLines` | `2500` | `orchestrate.ps1` 行数提醒线，超过时 `doctor` 提示精简或按命令拆分 |
| `$BudgetDiffLines` | `400` | 单任务改动行数提醒线，超过时 `collect` 打印 `[BUDGET]`，不阻断 |
| `$BudgetDiffFiles` | `8` | 单任务改动文件数提醒线，超过时 `collect` 打印 `[BUDGET]`，不阻断 |

### 5. 垃圾回收规则（`gc`、`sync`、`dispatch` 自动执行）

| 类别 | 回收对象 | 判定条件 | 永久保留 |
| :--- | :--- | :--- | :--- |
| 运行时残留 | `.ai/logs/*.log`、`backup-*`、`.squash_allowlist` | 日志与备份早于保留期；allowlist 超过 1 天 | `skill-gap.log` |
| 沙盒残留 | `../<repo>-wt-Txx` | 任务卡不存在或已归档，且沙盒无未提交改动；未注册目录需含 `.ai/scripts/orchestrate.ps1`，且必须能核验 `.git` 可解析、`git status --porcelain` 为空 | 活跃任务沙盒（任何非归档状态）；无法核验状态或有未提交改动的孤儿沙盒 |
| 分支残留 | `feat/Txx-*`、`fix/Txx-*` | 已合并进 `main` 且任务卡已归档 | 未合并分支（只提示，不删除） |
| 开发测试残留 | 缓存/测试报告/临时目录（`__pycache__`、`.pytest_cache`、`coverage`、`htmlcov`、`test-results`、`playwright-report`、`dist`、`build`、`.cache`、`tmp`、`temp` 等）与临时文件（`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage`、`.DS_Store` 等） | 已被 `.gitignore` 忽略、未被 Git 跟踪，且最新修改时间早于保留期（目录按内部最新文件时间计算） | 受保护路径（`.workbuddy/`、`docs/`、`context/` 等）、所有 tracked 文件、`node_modules` / `.venv` 等昂贵依赖、`$GcKeepBuildPaths` 包含关系内的目录 |
| 旧构建产物 | 匹配 `$GcLegacyBuildPatterns` 的目录（默认根目录 `dist-*`、`build-*`） | 已被 `.gitignore` 忽略、无 tracked 文件、最新修改时间早于保留期，且不在 `$GcKeepBuildPaths` 的父子包含范围内 | 当前构建（`$GcKeepBuildPaths`）、保留期内目录、非忽略或含 tracked 文件的目录 |
| 旧安装包目录 | 根目录 `$GcReleaseDirPrefix*` 目录（默认 `release-v*`） | 已被 `.gitignore` 忽略、无 tracked 文件、早于保留期，且不是保留目录 | 版本号最高/最新修改的目录、`package.json` 的 `build.directories.output`、前缀加当前版本号目录 |
| 临时区残留 | `$GcTempWorkspaceDir` 下的旧目录，以及注册在该区内的本仓库外部 worktree | 旧目录：不含 `.git` 且最新修改时间早于保留期；外部 worktree：`git status --porcelain` 干净且早于保留期，删除走 `git worktree remove --force` 并 `prune` | 含 `.git` 的其他仓库目录、最近使用的目录与 worktree、有未提交改动或无法核验的外部沙盒、目录联接/符号链接 |
| 根目录测试产物 | 仓库根目录下文件名匹配 `$GcRootTestFilePatterns` 的文件 | 已被 `.gitignore` 忽略、未被跟踪、早于保留期，且只匹配根目录 | 子目录中的同名文件、保留期内文件与受保护路径 |

执行约束：
1. 只在 `main` 分支、主仓库根目录执行；脚本检测到 Worktree 沙盒（`.git` 为文件）会直接拒绝运行。
2. `gc` 默认只打印清单，不删除；`gc -Apply` 才执行。`sync` 与 `dispatch` 每次自动执行删除（可加 `-NoGC` 关闭），`collect` 收尾重跑 `sync` 时同样自动清理。`doctor` 为只读体检，发现可回收残留时打印 `[WARN]` 与 `gc -Apply` 命令，不参与 PASS/FAIL 判定。
3. 删除沙盒统一先解除 Junction 映射再走 `git worktree remove`：默认不带 `--force`，只有 `collect`（已过脏检查）与用户二次确认后的 `drop` 才带 `--force`；删除后补 `git worktree prune`。删除分支走 `git branch -d`，失败即保留并打印原因。删除缓存/临时目录前会解除已知 Junction，若目标本身是联接或目录内仍有联接、符号链接，则保留并在 `[KEEP]` 中提示。
4. 任何一步失败都只打印 `[KEEP]` 原因，不中断后续回收；`gc -Apply` 会在结尾追加 `worktree prune`。孤儿沙盒与外部沙盒如有未提交改动或无法核验，会出现在跳过清单并提示人工处理。
5. 模板 `.gitignore` 与 `init-project.ps1` 自带常见开发测试残留忽略规则（`/tmp/`、`/temp/`、`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage`、`htmlcov/`、`test-results/`、`playwright-report/`、`node_modules/`、`dist/`、`build/`、`coverage/`、`.cache/` 等），老项目增量升级时自动补齐缺失行，确保这些文件能被 Git 忽略并被 GC 纳入回收范围；`node_modules/` 仅忽略、不回收。
6. 旧构建、旧安装包、临时区目录、外部旧沙盒与根目录测试产物统一遵循「被 `.gitignore` 忽略 + 无 tracked 文件 + 超期」前置条件；新增目标按规范化全路径去重，目录联接与符号链接跳过；`$GcTempWorkspaceDir` 仅配置本工作流专用临时区，若指向多个项目共用的临时目录，其中超期的非 Git 目录也会被回收。

### 6. 规模分级与 `fix/*` 小 Bug 快速通道规则

**规模分级（先定级再选流程，强制项不得越级省略）**：

| 级别 | 判断标准 | 文档产出 |
| :---: | :--- | :--- |
| L / M | 新模块、跨文件接口、数据结构或外部依赖变化 | `01_INTENT`、`03_RESEARCH`、`02_SPEC` 与任务卡走满 S1 到 S5 |
| S（小功能） | 单文件或 2 到 3 个文件，不改数据结构与对外接口 | `01_INTENT` 只答三问（输入输出、异常兜底、不做什么），调研可填 `"N/A"`，`02_SPEC` 写对应小节后拆卡 |
| XS（小 Bug） | 2 个文件以内、行为明确可复现 | 无需前置文档，直接建 `fix/*` 极简任务卡 |

分级拿不准时按高一级执行；`review_required` 由 S4 按改动面判断，跨文件接口、公共命令、数据结构、并发与删除逻辑填 `true`。

2 文件以内小 Bug 可跳过 `01_INTENT.md`、`03_RESEARCH.md` 与 `02_SPEC.md` 的拷问与调研流程，但**禁止绕过 `pre-commit` 钩子强行向 `main` 提交业务代码**：仍需建一张极简 `Txx` 任务卡（`branch: fix/Txx-slug`）走 `dispatch` → 修复并跑通 `verify_cmd` → `collect` 白名单与测试门禁合回 `main`。此类任务的 `research_id` 可留空，调研门禁与契约门禁自动豁免；任务卡自身的 `whitelist`、`verify_cmd`、`user_doc`（填 `"N/A"` 或功能分片路径）等配置门禁仍然必须满足。任务卡第 4 节必须写清复现命令与期望/实际结果，`HANDOVER` 必须填写 `repro_cmd` 与 `root_cause`，缺失会被门禁 2.6 拦截；修复过程按 `diagnosing-flow` 第 0 步先缩小范围到文件与函数，修复后保留回归用例。

**轻量化约定**：依赖选择顺序固定为原生能力 > 标准库 > 小型专用库 > 重型框架，新增依赖必须在 `03_RESEARCH.md` 与 `02_SPEC.md` 写明安装体积与传递依赖数；修 Bug 默认不新增依赖。文档与脚本超过预算只在 `doctor` 打印 `[WARN]`，单任务改动超过预算只在 `collect` 打印 `[BUDGET]`，两者都不阻断正常流程。

### 7. 健壮性约定
- 归档区历史同号任务会被本轮 `docs/tasks/` 中仍活跃的同号任务剔除，防止跨迭代复用 `T01` 时提前解锁下游。
- `sync` 先用 `git show-ref` 校验分支存在；`orchestrate.ps1` 内全部外部命令（`git`、`cmd /c`）统一走 `Invoke-QuietNative`，防止 PowerShell 5.1 `Stop` 模式因 stderr 误炸停。
- `.gitattributes` 统一 `* text=auto` 并锁定 `.ai/hooks/pre-commit` 为 `eol=lf`。
- `Update-ProjectMap` 通过 `<!-- MAP-TABLE-START -->` / `<!-- MAP-TABLE-END -->` 锚点局部更新表格，单元格统一单反斜杠转义竖线并压平换行；归档成功时任务号写成 `[`T01`](archive/<YYYY-MM>/<归档文件名>)` 相对链接，路径分段做 URL 编码，归档文件缺失时退回纯文本任务号。
- **自动冲突分组与并行校验**：`dispatch` 调用 `Get-ParallelGroups`，贪心分波。同波内白名单文件零重叠且无相互 `depends_on` 依赖，可并行；冲突排到后续波次。`dispatch` 先校验所有 `depends_on` 目标必须已归档，未满足直接 `BLOCKED` 并提示改 `WAITING`；成环同样 `BLOCKED`，不存在降级并行。分波后由 `Write-ParallelPlanReport` 输出并行校验：`[PARALLEL]` 给出可并行任务数与波次；`[SERIAL]` 逐波列出无法并行的任务、与之重叠白名单文件的前序任务，以及拆分建议；仅 1 个 READY 任务时也给出拆分提速提示。并行任务不得把 `README.md` 或 `docs/小白操作手册.md` 写入白名单；用户可见改动写各自的 `docs/user-docs/` 分片，由 `collect` 自动汇总，所以共享文档不再导致并行任务互相冲突。`sync` 的待派发提示同时写清 READY 任务数量与并行校验入口。
- **自动合并**：`sync` 巡检发现 `READY_FOR_MERGE` 任务，且主仓库在 `main` 并干净时，自动逐个 `collect`。`collect` 与 `drop` 末尾的 `sync` 固定带 `-NoAutoMerge`，阻断递归回环；也可在手动 `sync -NoAutoMerge` 时关闭自动合并。
- **版本 tag（每次改动必递增）**：`collect` 在合并提交内同步写入 `context/CURRENT.md` 新版本号（并同步 `README.md` 的「当前版本」行）后打同号 tag，主会话直接提交到 `main` 后运行 `orchestrate.ps1 tag` 自动补写并打 tag。版本号只认 `main` 一处，会话不自定版本，不同内容禁止复用同一版本号，tag 失败禁止宣布完成。
- **分发形态**：`dispatch` 输出的会话名格式为 `T<编号>-<任务目标>`。分发子任务时，在当前智能体项目下为每个任务新建任务对话，同波次可同时开多个对话并行执行。
- **垃圾回收**：`sync` 与 `dispatch` 末尾自动调用 `Invoke-GarbageCollection`（保留期 7 天），`collect` 收尾重跑 `sync` 时同样清理，主仓库不在 `main` 时整体跳过；除日志/备份/沙盒/分支/缓存/临时文件外，还会回收超期旧构建、旧安装包目录、仓库根目录旧测试产物，以及配置后的系统临时区旧目录与外部旧沙盒；`$GcKeepBuildPaths` 与缓存回收有包含关系时整项跳过；`doctor` 发现可回收残留会输出 `[WARN]` 与 `gc -Apply` 命令；删除单个对象失败只打印 `[KEEP]` 原因并继续；`sync -NoGC` 可关闭当次回收。
- **定位与轻量化闭环**：`fix/*` 归档时 `root_cause` 与 `repro_cmd` 自动写入 `PROJECT_MAP.md` 摘要与 `SESSION_LOG.md`；`doctor` 对 `AGENTS.md`、单个 `SKILL.md` 与 `orchestrate.ps1` 超预算输出 `[WARN]`，`collect` 对单任务改动超预算输出 `[BUDGET]`，均不影响 9 项 PASS/FAIL 计数。
- **简化注释与技术债台账**：有意简化处按 `AGENTS.md` 编码底线第 2 条写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>` 注释；主会话收尾复盘运行 `git grep -n "SHORTCUT:"`，汇总登记到 `docs/04_REVIEW.md` 第五节技术债台账。
- **合并后分支清理**：`collect` 与 `drop` 共用 `Remove-TaskBranchArtifacts`：移除沙盒 -> `git worktree prune` -> `git branch -D` 后复核本地分支确已消失 -> `origin` 存在且远端有同名分支时 `git push origin --delete` -> 输出 `[CLEAN]` 或 `[WARN]` 摘要。`dispatch` 遇到「分支存在但无沙盒」直接 `BLOCKED` 并提示先 `drop Txx`；`doctor` 对多端入口指针未同时指向 `AGENTS.md` 与 `context/CURRENT.md` 的情况输出 `[WARN]`（不参与 9 项判定）。

---

## 三、 开源调研规范速查（`docs/03_RESEARCH.md`）

> 完整执行标准见 [.ai/skills/research-open-source/SKILL.md](../.ai/skills/research-open-source/SKILL.md)，本节省略细节只做速查。

### 1. 能力三分类（动手搜之前先分栏）

| 分类 | 判定标准 | 处理 |
| :--- | :--- | :--- |
| 业务核心 | 换一家公司必须重写 | 自研，不调研 |
| 非业务通用 | 换任何项目都要用，社区已有成熟实现 | 必须复用，禁止手搓 |
| 边界模糊 | 通用部分 + 业务定制部分 | 复用库 + 写薄适配层 |

### 2. 调研深度

| 级别 | 场景 | 产物 |
| :--- | :--- | :--- |
| S | 官方已明确推荐，无备选争议 | 一段话结论 + 链接 |
| M | 存在 2 个以上可选实现（默认） | 8 维对比表 + 取舍结论 |
| L | 高风险集成（协议、迁移、性能） | 对比表 + 最小原型验证 |

### 3. 8 维评分表

`维护活跃度` / `社区证据` / `License` / `依赖与体积` / `集成成本` / `平台兼容（Windows + PowerShell 5.1）` / `锁定风险` / `安全与权限`。

候选必须 2 到 3 个，且至少 1 个是官方或事实标准，至少 1 个是轻量替代。

### 4. 门禁联动

1. `doctor` 第 7 项校验 `docs/03_RESEARCH.md` 存在且至少一节含「**选用：**」结论。
2. `dispatch` 校验任务卡 `research_id` 能在此文件命中，并对命中课题做结构校验：候选数量必须在 2 到 3 个之间、表必须横排、必须含「**选用：**」结论，任一不满足即 `BLOCKED`；缺 Plan B 只提示不阻断。
3. 调研深度写 `S` 时豁免候选数量校验（官方已明确推荐、无备选争议的场景）。
4. 客观指标（仓库地址、Star、License、最近提交、归档状态）用脚本一次采集，禁止手抄：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 obra/superpowers github/spec-kit multica-ai/andrej-karpathy-skills
```

脚本输出可直接粘进对比表，人工只需补齐依赖体积、集成成本、平台兼容、锁定风险、安全权限五行。
5. 调研报告只写结论与依据，禁止粘贴大段源码。

### 5. 三条最容易踩的坑

1. 自己手写 `ini` 解析、重试退避、日志轮转这类通用能力，标准库或成熟库早已覆盖。
2. 只列 1 个候选就宣布「就用它」，把偏好包装成调研。
3. 候选没有写 License。GPL / AGPL 有传染风险，闭源项目直接使用会产生合规问题。

---

## 四、 参考资料落盘规范（`docs/references/`）

> 规则源头见 `AGENTS.md` 核心红线第 8 条；目录入口为 [docs/references/INDEX.md](../docs/references/INDEX.md)。

| 项 | 约定 |
| :--- | :--- |
| 什么算参考资料 | 用户在对话中提供的 API 文档、接口说明、字段字典、样例报文、错误码表、外部网页摘录、截图或 PDF，以及用户指定的外部文档链接 |
| 放哪里 | `docs/references/`，一份资料一个文件；网页或接口文档整理成 `.md`，PDF、图片等保留原扩展名 |
| 怎么命名 | 只用小写字母、数字与连字符，例如 `payment-api.md`、`sync-fields.json`；禁止空格与中文文件名 |
| 怎么登记 | 每存一份，就在 `docs/references/INDEX.md` 的「资料索引」表追加一行：文件、来源（URL 或「用户对话粘贴」）、记录日期、用途或关联任务 |
| 原文保真 | 字段名、错误码、示例报文保持原样；需要摘要时在文首另写「要点摘录」小节，不改动原文主体 |
| 与其它文档边界 | 调研对比与取舍写 `03_RESEARCH.md`；冻结的接口与字段写 `02_SPEC.md`；这里只放外部原始资料 |
| 缺失时怎么办 | 子会话发现任务需要但索引里没有的外部资料，设 `BLOCKED` 并在 `blockers` 写明缺哪份，禁止猜字段与错误码 |

- 主会话收到资料当场保存并登记，再进入需求拷问与契约冻结；`01_INTENT.md` 的「参考资料」行与 `02_SPEC.md` 的外部字段都要能指回具体文件。
- **按需查阅**：需求拷问、开源调研、契约冻结、任务实现与审查阶段凡涉及外部接口、字段、错误码或外部行为，先查 `docs/references/INDEX.md` 定位资料并全文读取对应文件，以原文为准；产物引用外部信息时注明资料文件名，禁止只凭摘要或记忆转述。
- 参考资料默认由主会话在 `main` 落盘；子会话如需新增资料文件，必须把 `docs/references/` 下对应文件列入任务卡 `whitelist`，并按上面的规则登记索引。
- `doctor` 第 6 项校验 `docs/references/INDEX.md` 存在且含「文件 | 来源」索引表头；`init-project.ps1` 必检产物同步包含该文件（模板共 41 个文件）。

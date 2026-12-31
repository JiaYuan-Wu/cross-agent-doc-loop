# Cross-Agent Doc Loop 详细协议与规范参考

## 1. 目录职责速查

| 路径 | Git 跟踪 | 职责 | 写入者 |
| :--- | :--- | :--- | :--- |
| `AGENTS.md` | 是 | 全局工程宪法（精简版，≤ 10 KB 防 24 KB 截断；Codex / OpenCode / DeepSeek Harness / Qoder 共用） | 主会话 |
| `CLAUDE.md` / `GEMINI.md` / `WORKBUDDY.md` / `CODEBUDDY.md` / `QWEN.md` / `opencode.json` | 是 | Claude / Antigravity / WorkBuddy / CodeBuddy / Qwen Code / OpenCode 根入口与上下文注入配置 | 初始化生成 |
| `.cursor/rules/` / `.trae/rules/` / `.lingma/rules/` / `.comate/rules/` / `.dsh/rules/` | 是 | Cursor / Trae / 通义灵码(Qoder) / 文心快码 Comate / DeepSeek Harness (`dsh`) 常驻规则指针 | 初始化生成 |
| `context/CURRENT.md` | 是 | 热状态唯一入口（≤ 100 行，5 段式结构） | 主会话收尾时刷新 |
| `context/DECISIONS.md` | 是 | 不可违背的架构决策与踩坑账本 | 主会话 |
| `context/SESSION_LOG.md` | 是 | 跨 Agent 开发交接流水账（时间倒序） | `collect` 自动追加 + 主会话追加 |
| `context/ENV.md` | 是 | 本机工具链与高频命令速查 | 主会话 |
| `docs/WORKFLOW_REF.md` | 是 | 按需读取手册：标准任务单模板、命令表、`fix/*` 规则与调研速查 | 主会话 |
| `docs/04_REVIEW.md` | 是 | 版本验收复盘模板：版本信息、任务归档清单、回归测试与体检结果、遗留问题与下一迭代建议 | 主会话 |
| `docs/03_RESEARCH.md` | 是 | 开源调研冻结区，按 `RC-xx` 记录 2 到 3 个候选的 8 维对比与取舍结论；`dispatch` 硬门禁的数据源 | 主会话 |
| `docs/references/`、`docs/references/INDEX.md` | 是 | 用户提供的 API 文档、字段说明、样例报文、外部链接等参考资料落盘目录与唯一索引；主会话收到资料先存这里再进入需求流程，子会话缺资料设 `BLOCKED` | 主会话（子任务新增需列入白名单） |
| `README.md`、`docs/小白操作手册.md` | 是 | 面向用户的共享汇总文档，自动标记区块由 `collect` 从 `docs/user-docs/*.md` 汇总；禁止写进任务白名单 | `collect` 自动汇总 / 主会话 |
| `docs/user-docs/*.md` | 是 | 用户可见功能的任务专属文档分片（一级标题 + `## README 摘要` + `## 小白操作手册`） | 子任务 |
| `.ai/skills/` | 是 | 流程技能库：`INDEX.md` 索引 + 6 个 `SKILL.md`（S1 grillme / S2 research-open-source / S3 freezing-spec / S4 writing-task-cards / S5 verification-before-done / S0 diagnosing-flow），按阶段接力 | 主会话 |
| `.ai/scripts/research-probe.ps1` | 是 | 调研证据采集器，一次拉全候选仓库的 Star、License、最近提交与归档状态，输出可粘贴的横排对比表 | 主会话 |
| `docs/01_INTENT.md` ~ `04_REVIEW.md`、`PROJECT_MAP.md`、`tasks/`、`archive/` | 是 | 需求、冻结契约、模块地图与任务卡流转总线 | 主会话 / `collect` |
| `docs/STATE.md` | **否**（`.gitignore`） | 本地实时看板，由 `sync` 随时刷新时间戳 | `orchestrate.ps1 sync` |
| `.ai/logs/`、`.workbuddy/` | **否**（`.gitignore`） | 无头子会话日志（含 `-Force` 备份）与单工具私有记忆 | 运行时生成 |

## 2. `orchestrate.ps1` 八个命令与门禁

统一调用前缀（Windows PowerShell 5.1）：
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 <help|doctor|sync|dispatch|collect <Txx>|drop <Txx>|gc|tag>
```

- **`doctor` 体检项（只读，全部通过退出码 `0`）**：
  1. `core.hooksPath` == `.ai/hooks`
  2. `.ai/hooks/pre-commit` 存在且无 CR (`0x0D`) 字节（纯 LF）
  3. `.ai/scripts/*.ps1` 具备 UTF-8 BOM 且 PowerShell AST 0 语法错误
  4. `docs/STATE.md` 已被 `.gitignore` 忽略且未被 Git 跟踪
  5. `context/CURRENT.md` 存在且行数 `≤ 100`；`context/SESSION_LOG.md` 超过 300 行、`AGENTS.md` 超过 200 行、单个 `SKILL.md` 超过 150 行或 `orchestrate.ps1` 超过 2500 行时输出 `[WARN]` 建议精简（不影响 PASS 判定）
  6. 多端入口指针与核心 `context/` / `docs/WORKFLOW_REF.md` / `docs/03_RESEARCH.md` / `docs/references/INDEX.md` / `.ai/skills/INDEX.md` / `research-probe.ps1` 齐全，且 `README.md`、`docs/小白操作手册.md` 存在并含 `AUTO-USER-DOCS-*` 自动汇总标记，现存 `docs/user-docs/*.md` 分片格式合法，`docs/references/INDEX.md` 含「文件 | 来源」索引表头；任一多端入口指针未同时指向 `AGENTS.md` 与 `context/CURRENT.md`（或 `opencode.json` 未含 `context/CURRENT.md`）时额外打印 `[WARN]`，不参与 9 项 PASS/FAIL 计数
  7. `docs/03_RESEARCH.md` 至少有一节 `RC-xx` 课题，且含「**选用：**」结论
  8. 技能库自洽：`INDEX.md` 登记 6 个技能，每个 `SKILL.md` 有 `name` / `description` / `stage` / `version` / `next`；技能必须登记在 `INDEX.md` 技能清单表且登记版本与 `SKILL.md` 的 `version` 一致；`next` 指向的技能必须存在
  9. `context/CURRENT.md` 与 `README.md` 写明的版本号等于主干最高 `vX.Y.Z` tag；尚无版本 tag 时跳过该项并 PASS

- **`dispatch` 前置门禁（任一不满足整批拒绝，退出码 `1`）**：
  1. 主仓库必须在 `main` 且 `git status --porcelain` 为空。
  2. **任务卡配置门禁**：`docs/tasks/` 中 READY 卡必须 `task_id` 唯一且为 `T<数字>`、`branch` 与编号匹配、`whitelist` 非空且无通配或目录、`whitelist` 不含共享汇总文档 `README.md` 与 `docs/小白操作手册.md`、`verify_cmd` 非空、`user_doc` 必填（用户可见改动填 `docs/user-docs/<slug>.md` 且必须已写入 `whitelist`，纯内部改动填 `N/A`）、`review_required` 若出现必须为布尔值 `true` 或 `false`、`depends_on` 全部已归档；未归档依赖提示改 `WAITING`。
  3. **契约门禁**：非 `fix/*` 任务的 `docs/02_SPEC.md` 不得含「待填写」，且「冻结的数据模型」「冻结的接口签名」「错误码约定」三节存在有内容。
  4. **调研门禁**：非 `fix/*` 分支的任务，`research_id` 必须命中 `docs/03_RESEARCH.md` 的课题；`"N/A"` 表示纯业务逻辑，留空仅限 `fix/*`。命中后还会做结构校验：候选 2 到 3 个、表必须横排、含「**选用：**」，`- **调研深度**：S` 豁免候选数量校验。
  5. 通过后按白名单重叠与 `depends_on` 贪心分波，并输出并行校验报告：`[PARALLEL]` 给出可并行任务数与波次，`[SERIAL]` 逐波说明串行原因（与哪个前序任务重叠了哪些文件）并给出拆分建议；仅 1 个 READY 任务时提示可拆卡提速。同波并行建沙盒；循环依赖或分波超过上限直接 `BLOCKED`，不会降级并行。沙盒已存在打印复用提示，分支存在但缺沙盒直接 `BLOCKED` 并提示先 `drop <Txx>`。

- **`collect <Txx>` 六道硬门禁**：
  1. **门禁 0**：主仓库必须在 `main` 且 `git status --porcelain` 为空。
  2. **门禁 1**：沙盒 Worktree 必须无未提交改动。
  3. **门禁 2、门禁 2.5 与门禁 2.6**：`HANDOVER` JSON 合法、`status == READY_FOR_MERGE`、`mve_passed == true`、`branch` 非空；`TASK-CONFIG.review_required == true` 时 `review_spec == PASS`、`review_quality == PASS` 且 `review_notes` 按四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）书写且非空，否则拒绝合并（缺四要素标签仅打印 `[WARN]`）；`fix/*` 修复任务必须填写 `repro_cmd`（复现命令）与 `root_cause`（一句话根因），缺一项即 `BLOCKED`。
  4. **门禁 3（`[1/6]`）**：校验沙盒当前分支与任务卡一致，物理核对 `git -c core.quotepath=false diff --name-only --no-renames main...<branch>` 全在 `TASK-CONFIG.whitelist` 内（配置取自 `main` 冻结卡，防篡改）；白名单含 `README.md` 或 `docs/小白操作手册.md` 直接拒绝合并；`user_doc` 非 `"N/A"` 时合并前校验分片路径规范、已入白名单、沙盒分片含一级标题与 `## README 摘要`、`## 小白操作手册` 两节且非空、现存分片均可解析、两份共享文档含自动汇总标记。
  5. **门禁 4（`[2/6]`）**：脚本在沙盒内亲自重跑 `verify_cmd`，退出码非 0 立即拦截。通过后统计 `git diff --numstat main...<branch>`，改动超过 8 个文件或约 400 行时打印 `[BUDGET]` 提醒（不阻断，由主会话复核范围与依赖）。
  6. **Squash + 冒烟 + 自动汇总 + 防篡改归档（`[3/6]`~`[6/6]`）**：合并前确认 `CURRENT.md` 有可更新版本行 → `git merge --squash` → 可选 `$SmokeTestCmd` → **扫描 `docs/user-docs/*.md` 重写 `README.md` 与 `docs/小白操作手册.md` 的自动标记区块** → **以 `main` 冻结原文 + 沙盒 `HANDOVER` 区块组合归档任务卡** → 通过 `<!-- MAP-TABLE-START/END -->` 局部更新 `docs/PROJECT_MAP.md`（任务号链接到归档任务卡，`root_cause` 写入摘要列）→ 追加 `context/SESSION_LOG.md`（含复现命令与根因）→ 解锁下游 `WAITING` 任务 → 同提交把 `context/CURRENT.md` 版本行改成下一个 tag → 写纯 LF `.ai/logs/.squash_allowlist` + `AI_SQUASH_MERGE=1` 提交 → **打同号主干版本 tag**（失败即报错退出，不打印 `[DONE]`、不清理沙盒） → `Remove-TaskBranchArtifacts` 清理：卸 Junction 移沙盒、`git worktree prune`、删除本地分支并复核、`origin` 存在且远端有同名分支时 `git push origin --delete`，输出 `[CLEAN]`/`[WARN]` → 重跑 `sync -NoAutoMerge`。

- **主会话第一步落盘参考资料**：用户给出 API 文档、字段说明、样例报文或外部链接时，先存入 `docs/references/` 并在 `docs/references/INDEX.md` 登记（文件、来源、日期、用途或关联任务），再进入拷问、调研与契约冻结；`AGENTS.md` 红线 8。
- **自动合并与版本号单一来源**：`sync` 巡检发现 `READY_FOR_MERGE` 且主仓库在 `main` 并干净时，自动逐个 `collect`；`collect` 与 `drop` 末尾的 `sync` 固定带 `-NoAutoMerge` 阻断递归。版本号只认 `main` 主干最高 `vX.Y.Z`，每次落 `main` 的提交都必须把 patch 加一打新 tag，会话严禁自行指定版本；`collect` 在同提交内同步写 `CURRENT.md`、同步改写 `README.md` 的「当前版本：`vX.Y.Z`」行并打 tag，主会话直接提交后运行 `orchestrate.ps1 tag` 自动补写并打 tag；`doctor` 第 9 项校验 `CURRENT.md`、`README.md` 与主干最高 tag 一致。

- **`gc` 垃圾回收（默认预览，`-Apply` 执行）**：
  1. 超期 `.ai/logs/*.log`（`skill-gap.log` 除外）与 `backup-*` 目录，早于 `$GcRetentionDays`（默认 7 天）。
  2. 超过 1 天的 `.squash_allowlist` 失效凭据。
  3. 孤儿与废弃 Worktree 沙盒 `../<repo>-wt-Txx`：任务卡不存在或已归档，且沙盒无未提交改动；未注册目录必须含 `.ai/scripts/orchestrate.ps1` 且能核验 `.git` 可解析、`git status --porcelain` 为空才回收，无法核验或有改动一律进入 `[KEEP]` 清单保留。
  4. 已合并进 `main` 且任务卡已归档的 `feat/Txx-*` / `fix/Txx-*` 分支；未合并分支只提示不删除。
  5. 被 `.gitignore` 忽略且早于保留期的构建/测试缓存（`__pycache__`、`.pytest_cache`、`dist`、`build` 等 31 项）与临时文件（`*.tmp`、`*.bak`、`*.orig`、`*.log`、`*.tsbuildinfo`、`.coverage` 等 15 项）。
  6. 仓库根目录被忽略且超期的旧测试产物（`$GcRootTestFilePatterns`，只匹配根目录，子目录同名文件不动）。
  7. 可再生成的旧构建产物（`$GcLegacyBuildPatterns`，默认 `dist-*`、`build-*`，支持通配符，不含通配符时匹配目录自身）与根目录旧安装包目录（`$GcReleaseDirPrefix`，默认 `release-v`，始终保留版本号最高/最新修改、`package.json` 的 `build.directories.output` 与「前缀 + 当前版本号」目录）；均要求被 `.gitignore` 忽略、无 tracked 文件且超期，`$GcKeepBuildPaths` 及其父目录不会被回收。
  8. 配置 `$GcTempWorkspaceDir` 后，回收该临时区内超期且不含 `.git` 的旧目录，以及注册在该区内、`git status --porcelain` 干净且超期的本仓库外部 worktree；有未提交改动或无法核验的外部沙盒进入 `[KEEP]`，含 `.git` 的其他仓库目录与目录联接跳过。
  9. 只在 `main` 主仓库执行；沙盒内（`.git` 为文件）直接拒绝。`sync` 每次巡检结束、`dispatch` 每次派发结束自动执行本回收（`-NoGC` 可关闭）。

- **`tag` 主会话收尾**：在 `main` 且工作区干净时运行；当前提交已带版本 tag 则跳过；否则按主干最高 `vX.Y.Z` 取 patch 加一，`CURRENT.md` 版本行未更新时补写，同时单独核对并同步 `README.md` 的「当前版本」行（`CURRENT.md` 已手动预写时也会同步 `README.md`），需要时生成 `chore(release)` 收尾提交，再打新 tag（失败退出码 1）。

- **`drop` 安全确认**：销毁沙盒前盘点未提交改动与 `main` 未合并提交（含 `feat/*`、`fix/*` 分支）；有风险或无法核验时列出清单并要求输入完整指令 `DROP <Txx>`，无风险保留一次 `y`；输入不匹配零删除退出。清理走 `Remove-TaskBranchArtifacts` 与 `Remove-WorktreeSafely`：先解除 Junction 移除沙盒并 `git worktree prune`，删除 `feat/*` 与 `fix/*` 本地分支，`origin` 存在且远端有同名分支时同步删除远端分支，逐项输出 `[DONE]`/`[WARN]`；沙盒目录不是有效工作树时中止删除并保留分支。

## 3. 流程技能库（`.ai/skills/`，按需加载）

结构借鉴 `obra/superpowers`：每个技能一个目录，核心文件固定 `SKILL.md`，顶部 YAML 的 `description` 写触发条件，靠命中而不是靠人记。

| 阶段 | 技能 | 进入条件 | 出口判据（不满足禁止进入下一阶段） |
| :---: | :--- | :--- | :--- |
| S1 | `grillme` | 用户提出 M / L 级需求 | `01_INTENT.md` 四要素有明确答案且用户确认，无「待定」残留 |
| S2 | `research-open-source` | S1 出口达成 | `03_RESEARCH.md` 每个课题含 2 到 3 个候选、8 维对比、版本号、取舍结论与 Plan B |
| S3 | `freezing-spec` | S2 出口达成 | `02_SPEC.md` 无「待填写」，数据模型、接口签名、错误码三节有可执行内容并获用户确认 |
| S4 | `writing-task-cards` | `02_SPEC.md` 已冻结 | 白名单零重叠且不含共享汇总文档、`user_doc` 规范且分片写入白名单、`research_id` 可命中、依赖已归档、`verify_cmd` 可独立跑通、`review_required` 按改动面判定 |
| S5 | `verification-before-done` | 子会话完成实现 | `verify_cmd` 全绿、MVE 实测有证据、用户可见改动的功能分片已按格式写入、`git status` 无副产物、`review_required: true` 时 `review_spec`/`review_quality` 为 `PASS` 且 `review_notes` 按四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）非空 |
| S0 | `diagnosing-flow` | 任意门禁拦截、日志停滞、技能未触发 | 已定位到具体根因并给出可执行修复命令 |

加载规则：
1. 触发条件命中必须完整读该技能全文，禁止只看标题凭印象执行。
2. 按 `stage` 接力，产物写进文档后才进下一步，禁止只在聊天里口头交接。
3. 找不到对应技能时往 `.ai/logs/skill-gap.log` 追加「时间 + 场景 + 缺什么」；主会话每次收尾必须读取并转入 `INDEX.md` 缺口表或补技能，然后清空该文件。
4. 技能里的硬禁项与 `AGENTS.md` 红线同级，冲突时以 `AGENTS.md` 为准。
5. 任何 `SKILL.md` 内容变化必须升 `version` 并追加索引变更记录。

## 4. 调研阶段与门禁联动（`docs/03_RESEARCH.md`）

能力先分三类：**业务核心自研**（换一家公司必须重写）、**非业务通用必须复用**（换任何项目都要用）、**边界模糊薄适配**（复用库 + 写适配层）。判定标准只有一条：这段代码换一家公司是否需要重写。

| 调研深度 | 场景 | 产物 |
| :--- | :--- | :--- |
| S | 官方已明确推荐，无备选争议 | 一段话结论 + 链接（豁免候选数量校验） |
| M | 存在 2 个以上可选实现（默认） | 8 维对比表 + 取舍结论 |
| L | 高风险集成（协议、迁移、性能） | 对比表 + 最小原型验证 |

8 维评分：维护活跃度 / 社区证据 / License / 依赖与体积 / 集成成本 / 平台兼容 / 锁定风险 / 安全与权限。候选必须 2 到 3 个，至少 1 个官方或事实标准，至少 1 个轻量替代。

客观指标用脚本一次采集，禁止手抄：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 owner/repo owner/repo2
```

脚本输出可直接粘进对比表；先绕过系统代理直连，失败再回退代理，兼容本机代理环境。

## 5. 编码节俭与技术债注释

- 对方案偷懒，对阅读不偷懒：编码底线要求先读清调用链与约束再动手，汇报写明跳过的优化项与仍存在的风险。
- 有意做的简化在代码处写 `SHORTCUT: <简化内容> | 代价: <风险或限制> | 替换时机: <何时必须改>`；主会话收尾复盘运行 `git grep -n "SHORTCUT:"` 汇总到 `docs/04_REVIEW.md` 技术债台账。
- `review_required: true` 的 `review_notes` 四要素：`做什么` / `哪里错` / `怎么修` / `不修会怎样`；上一轮被拒的发现连理由写入记录，交给下一轮审查者先读。

## 6. `pre-commit` 钩子行为

- 所有分支拦截新增/修改 `.env`、`*.key`、`*.pem`、`credentials.json` 等密钥文件（清理删除放行；`.env.test`、`.env.example` 放行）。
- `main` 分支仅放行：`docs/*`、`context/*`、`.ai/*`、`AGENTS.md`、`README.md`、`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`CODEBUDDY.md`、`QWEN.md`、`opencode.json`、`.cursor/rules/*`、`.trae/rules/*`、`.lingma/rules/*`、`.comate/rules/*`、`.dsh/rules/*`、`.gitignore`、`.gitattributes`，以及通过 `collect` 授权的白名单业务文件。
- **软提醒机制**：在 `main` 提交 `docs/*` 或 Squash 合并业务代码时，若暂存区未包含 `context/CURRENT.md`，输出黄色 `[pre-commit 提醒]`（不拦截提交），提醒收尾前刷新热状态。

## 7. 5 段式大白话汇报模板（主会话范例）

```markdown
### 1. 结论（实现了什么，采用什么方式）
用 2～3 句大白话说明做了什么、为什么这样做、实测结果如何。

### 2. 当前是否存在什么问题，待做什么
- 列出遗留问题、未验证项或下一步待办（没有写“暂无”）。

### 3. 需要我提供什么
- 明确说明需要用户提供的数据或 `[A 推荐 / B 备选]` 选择（没有写“暂无”）。

### 4. 下一步要做什么
- 给出立即可推进的命令或决策方向。

### 5. 当前距离完整实现的进度
- 用百分比或已完成阶段/总阶段说明进度与剩余步数。
```

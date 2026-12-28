---
name: diagnosing-flow
description: "出现 BLOCKED 或 ERROR 拦截、任务长时间 STALLED、collect 合并被拒、pre-commit 钩子拦截、或发现会话没读技能就直接开写时必须使用。用于按固定顺序定位根因，禁止凭猜测修复。"
stage: 0
version: "1.5"
next: verification-before-done
---

# 流程故障诊断

## 一、适用与不适用

**适用**：
1. `dispatch` 或 `collect` 打印 `[BLOCKED]`。
2. `sync` 把任务标为 `STALLED`，或任务卡处于 `BLOCKED`。
3. `pre-commit` 钩子拦截提交。
4. 会话明显跳步，例如没写调研就拆卡、没跑验证就报完成。
5. `doctor` 出现 `[FAIL]`。

**不适用**：
1. 代码本身逻辑错误（实现层的 bug），那属于写代码的问题。
2. 性能不达标，那属于契约与实现的问题。
这两类问题的排查顺序与本技能不同，不要套用本技能的四步。

## 二、诊断顺序（固定四步，禁止跳步）

1. **读脚本原始输出**：完整读完终端输出，锁定**第一条** `[BLOCKED]` 或 `[ERROR]`，后面打印的往往是前一条的连带结果。禁止凭印象替换成别的报错。
2. **读子会话日志**：`.ai\logs\<Txx>.log`，看最后 20 行与最早 20 行。最早几行能看出它是否读了契约，最后几行能看出卡在哪一步。
3. **读沙盒真实状态**：分支、提交数、工作区是否干净。命令见下方对照表。
4. **读契约文档**：任务卡 `TASK-CONFIG`、`HANDOVER`、`docs/03_RESEARCH.md`，核对三者是否一致。

前一步没有结论，不许进下一步。跳步会让结论建立在猜测上。

## 二点五、实现层 bug 的定位与系统化四阶段（适用于「不适用」第 1 类）

遇到代码逻辑错误或功能不通时，先缩小范围，再按四阶段定位，禁止直接试错改代码。

**第 0 步：先缩小范围（禁止一上来通读全仓或大面积搜索）**
1. **读报错原文**：锁定第一条错误与栈顶 `文件:行号`；没有堆栈先让程序把原始异常打出来。
2. **查项目地图**：打开 `docs/PROJECT_MAP.md`，按模块名、文件路径、任务号、接口或根因关键词找到所属模块与相关任务，确认入口文件与最近改动。
3. **只在命中文件内搜索**：在命中文件内按报错关键词或函数名搜索，读命中位置前后约 40 行；需要跨文件时沿调用链一次只追一层。
4. **查最近改动**：看该文件最近一次提交与对应 `docs/archive/` 任务回执，判断是本次引入还是历史遗留。
5. **稳定触发后再进四阶段**：能用一条命令或最小输入稳定复现后，再进入下方第 1 阶段。

搜索无命中时记录用过的关键词，再扩大一层调用链或按文件类型全仓搜索；禁止无目标地逐个通读文件。

**四阶段（每阶段有可核对产物）：**

1. **复现**：写出最短可重复触发命令或一个稳定失败的测试，确认每次都能失败；把复现命令记录到 `HANDOVER.repro_cmd`。
2. **假设**：用一句话写出根因假设，并指明是哪条观察支持它。
3. **单变量验证**：一次只改一个变量做实验，记录预期结果与实际结果；实验不成立就记下被证伪的结论，回到第 2 阶段。
4. **收敛**：确认根因后把一句话根因写入 `HANDOVER.root_cause`，先补一条回归测试，再做最小修复，最后重跑 `verify_cmd` 与 MVE。

`fix/*` 任务的 `collect` 会硬校验 `repro_cmd` 与 `root_cause` 非空，缺失直接 `BLOCKED`；根因与复现命令归档时自动写入 `docs/PROJECT_MAP.md` 与 `context/SESSION_LOG.md`，供后续排障检索。

**三次上限**：同一问题连续修复 3 次仍失败，必须停下，回到 `docs/02_SPEC.md` 与任务边界复查是否误读需求或接口，把复查结论写入 `HANDOVER.context_notes`（若仍无法定位则按 `BLOCKED` 退回）。禁止继续堆改动试错。

## 三、`dispatch`、`collect` 与 `doctor` 拦截对照表

| 报错原文（脚本真实输出） | 根因 | 修复动作 |
| :--- | :--- | :--- |
| `[BLOCKED] dispatch 必须在 main 分支执行` | 在沙盒里跑了主控命令 | `git -C <主仓库根> checkout main`，并回到主仓库目录执行 |
| `[BLOCKED] docs/ 存在未提交改动` | 任务卡或 SPEC 没提交 | 先提交 `docs/`，再 `dispatch` |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `缺少 task_id 或 branch` / `任务编号重复` / `branch ... 不匹配` / `whitelist 为空` / `whitelist 禁止通配或目录` / `缺少 TASK-CONFIG` / `verify_cmd 为空` | 任务卡字段不完整或格式不合规 | 按提示补齐或改正任务卡相应字段，重新提交 `main` 后再 `dispatch` |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `前置依赖 Txx 尚未归档（depends_on 未满足）` | 任务未等前置完成就标了 `READY`，或依赖编号写错 | 把该任务卡改为 `status: WAITING` 等前置归档自动解锁；编号写错就改为正确编号并提交 |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `契约未冻结：docs/02_SPEC.md ...` | `02_SPEC.md` 仍为占位模板或章节为空 | 按 `freezing-spec` 技能填完三节、删掉「待填写」并提交；只有 `fix/*` 快速通道豁免 |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `缺少 user_doc 字段` / `user_doc 路径不合规` / `user_doc ... 未写入 whitelist` | 没按用户文档分片规则填写 `user_doc` | 在 `TASK-CONFIG` 填 `"user_doc": "docs/user-docs/<slug>.md"`，并把同一路径加入 `whitelist`；纯内部改动填 `"N/A"` |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `whitelist 禁止包含共享汇总文档` | 仍把 `README.md` 或 `docs/小白操作手册.md` 写进白名单，会导致所有并行任务白名单重叠 | 从 `whitelist` 删除这两份共享文档；用户可见改动说明写进 `docs/user-docs/<slug>.md` 分片并加入 `whitelist`，由 `collect` 自动汇总 |
| `[BLOCKED] 任务白名单包含共享汇总文档 ... collect 拒绝合并` | 任务卡仍在旧规则下写成，白名单带共享汇总文档 | 从 `whitelist` 删除共享文档，改为用户文档分片并更新任务卡，重新派发与验收 |
| `[BLOCKED] 用户文档分片不合格：docs/user-docs/...（缺少...）` | 分片缺一级标题、`## README 摘要` 或 `## 小白操作手册`，或对应章节为空 | 按 `docs/WORKFLOW_REF.md` 第一节的分片模板补齐并提交，再执行 `collect` |
| `[BLOCKED] README.md 缺少自动汇总标记区块` 或 `docs/小白操作手册.md 缺少自动汇总标记区块` | 共享文档的自动汇总标记被删除或改名 | 恢复 `<!-- AUTO-USER-DOCS-README-START -->`/`END` 与 `<!-- AUTO-USER-DOCS-GUIDE-START -->`/`END` 标记区块后重试 |
| `[BLOCKED] 白名单包含 docs/user-docs/ 分片但 TASK-CONFIG 未填写 user_doc` | 白名单有功能分片却没挂 `user_doc` 字段，无法校验与汇总 | 给 `TASK-CONFIG` 补 `"user_doc": "docs/user-docs/<slug>.md"`，或把与任务无关的分片移出 `whitelist` |
| `[BLOCKED] 任务存在循环依赖，无法分波` 或 `[BLOCKED] 依赖分组失败` | `depends_on` 形成环或指向错误任务 | 检查各任务卡的 `depends_on`，消除环后重新提交 `main` 再 `dispatch` |
| `[BLOCKED] 调研门禁未通过` 且提示 `未填写 research_id` | 任务卡缺调研挂接 | 在 `TASK-CONFIG` 加 `"research_id"`；纯业务逻辑填 `"N/A"`；`fix/*` 可留空 |
| `[BLOCKED] 调研门禁未通过` 且提示 `未在 docs/03_RESEARCH.md 中找到` | 编号写了但文档里没有对应课题 | 到 `03_RESEARCH.md` 补该 `RC` 课题，或改成已存在的编号 |
| `[BLOCKED] 调研门禁未通过` 且提示 `候选不足 2 个` | 对比表写成竖排，或只列了 1 个候选 | 改成「维度在行、候选在列」横排表，补齐第 2 个候选；S 级调研写 `- **调研深度**：S` 走豁免 |
| `[BLOCKED] 主仓库不在 main 分支`（collect） | 主仓库切走了 | `git -C <主仓库根> checkout main` |
| `[BLOCKED] 主仓库 main 分支存在未提交改动` | 主仓库有脏文件 | 提交或 `git stash` 后重跑 `collect` |
| `[BLOCKED] 沙盒 '...' 有未提交改动，拒绝合并以防丢代码` | 子会话漏提交 | 进沙盒 `git add` 白名单文件与本任务卡后提交，再回主仓库 `collect` |
| `[BLOCKED] 任务卡配置门禁未通过` 且提示 `review_required 必须是布尔值 true 或 false` | 任务卡 `TASK-CONFIG.review_required` 写成了字符串或其他类型 | 改为 JSON 布尔值 `true` 或 `false`（不带引号），重新提交 `main` 后再 `dispatch` |
| `[BLOCKED] 任务 Txx 的 review_required 为 true，但 HANDOVER 审查记录不完整` | 任务卡要求两阶段审查，但 HANDOVER 缺少 `review_spec` / `review_quality` 的 `PASS` 或 `review_notes` 为空 | 按 `verification-before-done` 第 4 步完成规格符合度与代码质量审查，在沙盒任务卡 HANDOVER JSON 补写三个字段并提交，再重跑 `collect` |
| `[BLOCKED] 任务 Txx 的 HANDOVER JSON 缺失，或 status 不为 READY_FOR_MERGE，或 mve_passed 不为 true` | 回执没写全，或两处 `status` 不一致 | 在沙盒把 YAML `status` 与 JSON `"status"` 同时改为 `READY_FOR_MERGE`，`mve_passed` 置 `true`，提交后再 `collect` |
| `[BLOCKED] 任务 Txx 是 fix/* 修复任务，但 HANDOVER 缺少 repro_cmd 或 root_cause` | 修复任务没有记录复现命令或一句话根因 | 按本技能第 0 步与四阶段确认复现和根因，在沙盒任务卡 HANDOVER JSON 补写 `repro_cmd`、`root_cause` 并提交，再重跑 `collect` |
| `[BLOCKED] 沙盒当前分支为 '...'，与任务卡声明的 '...' 不一致` | 沙盒建错分支 | 核对任务卡 `branch` 与沙盒实际分支，二者必须完全一致 |
| `[BLOCKED] 检测到越界修改白名单之外的文件，已物理拦截合并` | 子会话改了白名单外的文件 | 在沙盒 `git checkout main -- <越界文件>` 还原；确需修改则回主仓库改任务卡 `whitelist` 并重新派发 |
| `[BLOCKED] 验收命令实测失败（退出码 N）` | `verify_cmd` 在 script 亲自重跑时不通过 | 回沙盒按原命令重跑，修到通过为止，不许改命令或跳过用例 |
| `[ERROR] 提交被 pre-commit 拦截` 且提示 `禁止向 main 直接提交业务代码` | 绕开 `collect` 直接推业务代码 | 撤销该提交，改为走 `dispatch` 到 `collect` 流程，禁止用 `--no-verify` |
| `[ERROR] 提交被 pre-commit 拦截` 且提示 `禁止提交密钥或凭据文件` | 暂存了 `.env`、`*.key`、`*.pem` | `git restore --staged <文件>` 移出暂存区，并把该文件加入 `.gitignore` |
| `[FAIL] context/CURRENT.md 版本号(v1.0.0)与主干 tag(v1.0.9) 一致` | `CURRENT.md` 热状态过期，或主会话提交后漏打 tag | 主会话直接提交后运行 `orchestrate.ps1 tag`，由脚本补写 `CURRENT.md` 并打新 tag；若刚合并完，可手动把 `CURRENT.md` 改为主干最高 tag 并按规范补打 tag 后重跑 `doctor` |
| `[FAIL] context/CURRENT.md 写明版本号且与主干 tag v1.0.9 一致` | `CURRENT.md` 缺少「当前版本 tag」行 | 在 `CURRENT.md` 补一行「- **当前版本 tag**：`v1.0.9`」，数字换成实际主干最高 tag；或提交后运行 `orchestrate.ps1 tag` |
| `[ERROR] 版本 tag vX.Y.Z 创建失败，未收尾` | `collect` 或 `tag` 打 tag 失败（如 tag 重名） | 按提示手动执行 `git tag -a <版本> -m "<说明>"`，再重跑 `doctor` 确认第 9 项 PASS |
| `[BLOCKED] 缺少 context/CURRENT.md` 或 `缺少「- **当前版本 tag**」行`（collect） | 热状态文件缺失或版本行被删 | 恢复 `CURRENT.md` 及版本行（当前主干最高 tag），再重跑 `collect` |

## 四、`STALLED` 与 `BLOCKED` 的处置差异

**STALLED**（日志超过 `$StallMinutes` 分钟无更新）：
1. 看日志最后 20 行，确认是「真卡住」还是「日志没刷新但仍在跑」。
2. 真卡住：先 `drop` 销毁沙盒再重新 `dispatch`，保留任务卡不动。
3. 日志没刷新：让 `sync` 再跑一次观察，不要立刻销毁。

**BLOCKED**（子会话主动声明遇阻）：
1. 先读 `HANDOVER.blockers`，那里写了卡点与已尝试的修复。
2. 按 `next_action` 处理，多数情况是补契约或补依赖，不需要销毁沙盒。
3. 只有确认沙盒已不可用时才 `drop`，销毁即丢失现场。

## 五、技能未触发的自查（流程跳步）

三种征象，出现任一即视为技能未生效：
1. 会话第一件事是写代码，没有读 `01_INTENT.md` 或 `03_RESEARCH.md`。
2. 任务卡出现了，但 `03_RESEARCH.md` 里没有对应 `RC` 编号。
3. `HANDOVER.mve_evidence` 写的是「已测试通过」而不是命令加输出。

根因通常是三种之一：`AGENTS.md` 没读、`.ai/skills/INDEX.md` 没读、派发口令里没提技能。修法是把派发口令补上这句：

```
开工前先读 .ai/skills/INDEX.md，按 S1 到 S5 顺序执行，命中即读全文。
```

## 六、硬禁项

1. 禁止不看原始输出就猜根因，包括「大概是权限问题」这类无依据判断。
2. 禁止删除或清空 `.ai/logs/` 掩盖问题。
3. 禁止用 `git reset --hard`、`git push --force`、`git commit --no-verify` 清除现场。
4. 禁止把 `BLOCKED` 直接改成 `READY_FOR_MERGE` 蒙混过关，`collect` 会重跑验收并再次拦截，且会污染交接记录。
5. 禁止修改 `verify_cmd` 或删测试用例来绕过门禁 4。
6. 禁止在同一问题未复现、未验证假设前连续堆修复；同一问题修复 3 次仍失败必须回到契约层复查或按 `BLOCKED` 退出。

## 七、反例

**反例 1**：`collect` 报越界修改，直接把文件追加进 `whitelist` 再 `collect`。正确做法是先判断这个文件该不该被改，不该改就还原，该改就回主仓库调整任务边界后重新派发。白名单是边界声明，改动它等于改动契约，必须留痕。

**反例 2**：看到 `STALLED` 立刻 `drop` 重建。正确做法是先看日志，确认是真卡死。有些任务在跑长时间测试，日志只在结束时写入，误判会白丢一轮工作。

**反例 3**：遇到报错先全仓搜索或从头通读模块。正确做法是先读报错第一条与栈顶行号，查 `docs/PROJECT_MAP.md` 锁定文件，再在命中文件内搜索，把范围缩小到单个函数后再分析。全仓扫描会把无关代码一起带进上下文，定位更慢也更容易改错位置。

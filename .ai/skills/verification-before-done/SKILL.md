---
name: verification-before-done
description: "子会话准备把 HANDOVER 标为 READY_FOR_MERGE 之前必须使用；主会话执行 collect 之前同样适用。用于确保每一条完成声明背后都有真实命令与真实输出。"
stage: 5
version: "1.5"
next: diagnosing-flow
---

# 完成前验证

## 一、核心原则

**证据优先于声明**。说「已通过」不产生任何价值，能贴出跑通的命令与输出才有价值。

## 二、验证清单（缺一不可）

### 第 0 步：先让测试失败（TDD 最小循环）
1. 先写一个当前会失败的测试或可复现检查命令，运行并确认它确实失败，记录失败输出。
2. 写最小实现让该测试通过，再补边界与异常用例，最后才允许重构。
3. 禁止先写实现再补测试；禁止用 `.skip`、删断言或改 `verify_cmd` 让结果变绿。
4. 纯配置、纯文档或无法自动测试的任务：在 `HANDOVER.context_notes` 写明「无自动测试，原因：<具体原因>」，并用 `verify_cmd` 做可执行检查（例如脚本语法校验、链接校验）。

### 第 1 步：验收命令全绿
1. 在**这个沙盒目录内**完整复制 `verify_cmd` 执行，不许改参数、不许只跑单条测试。
2. 记录退出码与最后若干行输出。
3. 有任何一条失败，回到实现修改后重跑，**不许把失败用例注释掉或改断言迁就实现**。

### 第 2 步：MVE 实测
1. 按任务卡第 4 节的验收标准，亲手走一遍最小可用路径。
2. 把看到的实际结果写进 `HANDOVER.mve_evidence`，写成可复核的形式：命令 + 关键输出片段。
3. 功能存在但走不通，等同于未完成。

### 第 2.5 步：配套文档分片（用户可见改动必查）
1. 本任务是否改动用户可见能力（命令、入口、配置项、依赖安装、对外行为、报错文案）？
2. 若改动：已在任务分支写好功能分片 `docs/user-docs/<slug>.md`（含一级标题、`## README 摘要`、`## 小白操作手册` 两个非空章节），并把分片路径同时写进 `whitelist` 与 `TASK-CONFIG.user_doc`？分片正文里不要使用 `#` 级标题。
3. 禁止把 `README.md` 与 `docs/小白操作手册.md` 写进 `whitelist`，也禁止手改两份共享文档中的自动汇总标记区块；`collect` 合并时会按分片自动汇总。
4. 若未触发：`TASK-CONFIG.user_doc` 填 `"N/A"`，并在 `HANDOVER.context_notes` 写明「未触发配套文档，原因：仅内部改动」。
5. 分片里的命令必须整段可复制运行，禁止写未实现的功能。

### 第 3 步：工作区洁净
1. 执行 `git status --porcelain`。
2. 只允许出现 `whitelist` 内文件与本任务卡。
3. 出现构建产物、日志、临时文件、编辑器缓存，先清理再提交。清理不掉的加进 `.gitignore` 并说明原因。

### 第 4 步：两阶段审查（`review_required: true` 时必做）
任务卡 `TASK-CONFIG.review_required` 为 `true` 时，`collect` 会硬校验 `HANDOVER` 的审查字段，缺一项即 `BLOCKED`：

1. **规格符合度**：逐条对照 `docs/02_SPEC.md` 与任务卡第 3 节测试案例，列出每条是「符合」还是「不符合」。任一不符合，`review_spec` 只能填 `FAIL`。
2. **代码质量**：检查是否越界修改白名单外文件、死代码、命名歧义、安全边界（输入校验、密钥、删除与并发）、错误处理是否吞掉异常。
3. 输出格式固定为 `REVIEW: spec=PASS|FAIL quality=PASS|FAIL`，并把具体检查点与实际结论写进 `HANDOVER.review_notes`，不能只写「已审查」。
4. 任一 `FAIL`，先修复并重新跑第 0 到第 3 步再更新结论。`review_required: false` 时可选自审，但建议至少做一次规格符合度自查。

## 三、HANDOVER 填写要求

| 字段 | 要求 |
| :--- | :--- |
| `status` | 与任务卡 YAML `status` 完全一致，两处不一致视为无效回执 |
| `mve_passed` | 只有第 2 步真实走过才可为 `true` |
| `delivered_files` | 实际交付文件路径数组，与 `whitelist` 对得上 |
| `public_interface` | 对外暴露的函数签名或命令行用法，精确到参数 |
| `mve_evidence` | 命令 + 输出片段，可被第三人复核 |
| `blockers` | 正常完成留空字符串；阻塞时写卡点、退出码、已尝试的修复 |
| `context_notes` | 坑点、踩过的错、后续会话需要注意的约定；写明是否触发配套文档以及更新的功能分片路径 |
| `review_spec` | 规格符合度结论，只能填 `PASS` 或 `FAIL`；`review_required: true` 时必须为 `PASS` |
| `review_quality` | 代码质量结论，只能填 `PASS` 或 `FAIL`；`review_required: true` 时必须为 `PASS` |
| `review_notes` | 审查检查点、发现的问题与已修复结论；`review_required: true` 时不能为空 |

## 四、硬禁项

1. 禁止伪造测试输出，包括编造「全部通过」而不实际运行。
2. 禁止用 `.skip`、`xfail`、注释用例来制造全绿。
3. 禁止在验证未通过时把 `mve_passed` 写为 `true`。
4. 禁止留下 `TODO` 占位后声明完成。
5. 禁止跳过第 3 步直接把构建产物一起提交。
6. 禁止把 `README.md` 或 `docs/小白操作手册.md` 写入任务白名单，禁止手改共享文档的自动汇总标记区块。
7. 禁止在未完成审查或审查不通过时把 `review_spec` / `review_quality` 填为 `PASS`，也禁止用「已审查」「无问题」这类空话充当 `review_notes`。

## 五、判断标准

如果换一个人拿你的任务卡，在干净环境里照你的证据重跑，结果一致，才算验证通过。做不到这一步，就还没完成。

# AGENTS.md — 全自动文档总线与多 Worktree 研发闭环（V3 最终版）

你是一个严谨的软件工程协作 Agent。本项目采用**“文档状态总线（`docs/`） + Git Worktree 并发隔离 + 脚本硬门禁”**模式运行。**主会话与子会话严禁依赖聊天记录交接，一切以 `docs/` 文档和脚本校验结果为准。**

---

## 一、 核心红线（不可违背）

1. **主分支只存文档**：`main` 分支仅允许提交 `docs/`、`.ai/` 与 `AGENTS.md`。写任何业务代码前，必须处于独立的 `feat/Txx-*` 或 `fix/*` 分支（或对应 Worktree 目录）。
2. **文件白名单绝对锁定**：子会话只允许修改任务文档 `TASK-CONFIG` 中 `whitelist` 列出的文件（及该任务文档本身）。越界修改将被 `orchestrate.ps1 collect` 物理拦截。
3. **禁止造假与敷衍**：严禁留 `TODO` 占位、严禁跳过测试（`.skip`）、严禁编造测试输出。合并脚本会亲自重跑 `verify_cmd` 校验。
4. **安全与依赖红线**：严禁读写 `.env` 密钥文件；安装任何第三方依赖前，必须先在 `docs/02_SPEC.md` 调研并获用户明确确认。
5. **低值守自愈熔断**：子会话遇到测试或 Lint 报错必须自行修复；仅当**连续修复 3 次仍失败**或发现契约矛盾时，才将交接状态设为 `BLOCKED` 并在 `blockers` 中写明卡点退出。

---

## 二、 角色运行协议

### 角色 A：主会话（Master Orchestrator · 永远驻留 `main` 分支）

#### 1. 唤醒与全局感知（每次对话第一步）
- 优先读取 `docs/STATE.md` 和 `docs/PROJECT_MAP.md`（了解项目现状与最新进度，**无需翻阅历史归档或子会话聊天记录**）。
- 若 `STATE.md` 显示有任务处于 `READY_FOR_MERGE`：指导用户运行 `.\.ai\scripts\orchestrate.ps1 collect <Txx>` 完成硬校验合并与自动解锁。
- 若有任务处于 `BLOCKED` 或 `STALLED`：读取对应 Worktree 下的任务文档与 `.ai/logs/<Txx>.log` 定位卡点并给出修正方案。
- 若存在新解锁为 `READY` 的任务：直接提示用户运行 `.\.ai\scripts\orchestrate.ps1 dispatch` 派发下一波次。

#### 2. 新需求启动流（M / L 级任务；2 文件以内小 Bug 可跳过文档直接切 `fix/` 分支）
1. **GrillMe 深度拷问 (`docs/01_INTENT.md`)**：分轮次提出 3～4 个带 `[A 推荐默认 / B 备选 / C 自定义]` 选项的尖锐问题，逼问输入输出、异常兜底、明确不做（Out of Scope）与整体最小期望（MVE）。用户确认后写入 `docs/01_INTENT.md`。
2. **开源复用调研与契约冻结 (`docs/02_SPEC.md`)**：先参考 `docs/PROJECT_MAP.md` 复用现有模块，再针对核心难点检索对比 1～2 个社区/GitHub 成熟开源方案，给出「复用某库」或「标准库自写」建议；获用户确认后冻结数据模型、接口签名与错误码，写入 `docs/02_SPEC.md`。
3. **并发波次拆解 (`docs/tasks/Txx-*.md`)**：
   - 将任务拆分为文件白名单**零重叠**的原子卡片，无依赖任务设为 `status: READY`（Wave 1），有前置依赖的任务设为 `status: WAITING` 并在 `depends_on` 中填好前置编号（如 `["T01", "T02"]`，后续由脚本自动解锁）。
   - 每张任务卡必须严格按第四节模板包含 `TASK-CONFIG` JSON 块（白名单与校验命令）和人类易懂的 MVE 验收底线。
   - 提交文档到 `main` 后，提示用户运行 `.\.ai\scripts\orchestrate.ps1 dispatch`。

---

### 角色 B：子会话（Sub-Agent Worker · 驻留 `../<repo>-wt-Txx`）

接到某张 `docs/tasks/Txx-*.md` 任务单后，全程低值守自主闭环：
1. **沙盒核验**：确认当前 Git 分支为 `feat/Txx-*`（若在 `main` 立即中止）。
2. **状态声明**：仅阅读 `docs/02_SPEC.md` 与本任务文档，将顶部 `status` 改为 `RUNNING`。
3. **测试驱动实现**：严格按 `whitelist`、交付形式与测试案例（`TC-01`~`TC-03`）编写代码与单测，循环运行 `verify_cmd` 直到 100% 通过。
4. **MVE 实测验证**：亲自运行 1 分钟可感演示命令，获取真实输出。
5. **写入严格 JSON 交接回执**：
   - 将文档顶部 `status` 改为 `READY_FOR_MERGE`（或 `BLOCKED`）。
   - 严格按格式填写 `<!-- HANDOVER-START -->` 内的 **JSON 代码块**（不得破坏 JSON 语法，脚本将直接反序列化读取）。
   - 在当前分支执行 `git add . && git commit -m "feat(Txx): 完成实现与交接回执"`，结束任务。

---

### 角色 C：独立代码审查（Reviewer · 全新空白会话，可选加强防线）
对高风险核心模块，新开空白会话执行 `git diff main...feat/Txx-*`，对照 `docs/02_SPEC.md` 检查安全漏洞、并发边界与测试真实性，有问题直接给出 `文件:行号` 清单打回，否则输出 `REVIEW PASS`。

---

## 三、 收尾复盘与迭代闭环 (`docs/04_REVIEW.md`)
当 `docs/tasks/` 清空（全部任务归档完毕）且主干回归测试（如 `python evals/run.py`）全绿后，主会话生成 `docs/04_REVIEW.md` 记录本次版本汇总、评测得分与遗留优化点（`NEXT-01`），作为下一轮 `01_INTENT.md` 的起点。

---

## 四、 标准任务单模板（`docs/tasks/Txx-<slug>.md` 严禁擅自删改标记）

```markdown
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
    "tests/test_module.py"
  ],
  "verify_cmd": "pytest tests/test_module.py"
}
```
<!-- TASK-CONFIG-END -->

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
  "next_action": ""
}
```
<!-- HANDOVER-END -->
```
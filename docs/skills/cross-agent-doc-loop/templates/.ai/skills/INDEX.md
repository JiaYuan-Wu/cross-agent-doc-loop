# INDEX — 流程技能库索引

> 本目录是 `AGENTS.md` 的按需展开层。主宪法只保留红线与协议骨架，具体执行步骤、模板与反例放在这里，用到哪个读哪个，避免主文件膨胀到被截断。
> 结构借鉴开源项目 `obra/superpowers`：每个技能一个目录，核心文件固定命名 `SKILL.md`，顶部 YAML 的 `description` 写明触发条件，靠触发条件命中，无需依赖人的记忆。

## 一、流程串联（技能按阶段接力，禁止跳步）

```
S1 grillme → S2 research-open-source → S3 freezing-spec → S4 writing-task-cards → S5 verification-before-done
 01_INTENT     03_RESEARCH 的 RC-xx         02_SPEC 契约        tasks/Txx-*.md           HANDOVER 证据
     │                   │                        │                     │                        │
     └────────────── 任意阶段失败 ──→ S0 diagnosing-flow（横切，随时可用）──────────────────────┘
```

| 阶段 | 技能 | 进入条件 | 出口判据（不满足禁止进入下一阶段） |
| :---: | :--- | :--- | :--- |
| S1 | `grillme` | 用户提出 M / L 级需求 | `01_INTENT.md` 四要素全部有明确答案且用户确认，无「待定」残留 |
| S2 | `research-open-source` | S1 出口达成 | `03_RESEARCH.md` 中每个课题含 2 到 3 个候选对比、可选版本号、取舍结论与 Plan B |
| S3 | `freezing-spec` | S2 出口达成，调研结论已冻结 | `02_SPEC.md` 无「待填写」残留，数据模型、接口签名、错误码三节均有可执行内容且获用户确认 |
| S4 | `writing-task-cards` | `02_SPEC.md` 已冻结 | 任务卡 `whitelist` 零重叠且不含共享汇总文档、`user_doc` 规范且分片写入 `whitelist`、`research_id` 可命中、`depends_on` 已满足、`verify_cmd` 可独立跑通、`review_required` 按改动面判定、`fix/*` 写清复现命令与期望/实际 |
| S5 | `verification-before-done` | 子会话完成实现 | `verify_cmd` 全绿、MVE 实测有证据、用户可见改动的功能分片已按格式写入、`git status` 无副产物、`review_required: true` 时 `review_spec`/`review_quality` 为 `PASS` 且 `review_notes` 按四要素（做什么 / 哪里错 / 怎么修 / 不修会怎样）非空、`fix/*` 的 `repro_cmd` 与 `root_cause` 非空 |
| S0 | `diagnosing-flow` | 任意门禁拦截、日志停滞、技能未触发、实现层 bug | 先按报错与项目地图缩小到文件与函数，已定位根因并给出可执行修复命令；`fix/*` 补齐复现命令与根因 |

交接契约：每个技能结束时，必须把下一阶段要用的产物写进对应文档，禁止只在聊天里口头交代。下游技能只读文档，不读聊天记录。

## 二、技能清单

| 阶段 | 技能 | 触发条件（何时必须读） | 版本 | 路径 |
| :---: | :--- | :--- | :---: | :--- |
| S1 | `grillme` | M / L 级需求启动，需要把模糊想法拷问到可执行 | 1.2 | [grillme/SKILL.md](grillme/SKILL.md) |
| S2 | `research-open-source` | 用户提出新业务需求，或需要引入任何非业务核心能力 | 1.3 | [research-open-source/SKILL.md](research-open-source/SKILL.md) |
| S3 | `freezing-spec` | 调研结论已冻结，需要把接口契约写入 `docs/02_SPEC.md` | 1.2 | [freezing-spec/SKILL.md](freezing-spec/SKILL.md) |
| S4 | `writing-task-cards` | 契约冻结后，需要把需求拆成可并行的 `Txx` 任务卡 | 1.6 | [writing-task-cards/SKILL.md](writing-task-cards/SKILL.md) |
| S5 | `verification-before-done` | 子会话宣布完成前，或主会话执行 `collect` 前 | 1.7 | [verification-before-done/SKILL.md](verification-before-done/SKILL.md) |
| S0 | `diagnosing-flow` | 门禁报 `BLOCKED`、任务 `STALLED`、`collect` 被拦、技能没被触发、实现层 bug 定位 | 1.5 | [diagnosing-flow/SKILL.md](diagnosing-flow/SKILL.md) |

## 三、加载规则

1. **命中即读全量**：触发条件命中后，完整读完对应 `SKILL.md`，禁止只看标题凭印象执行。
2. **按阶段接力**：S1 学到的东西写进文档后，必须读 `next` 指向的技能再进入下一阶段；跳过任何一步，`dispatch` 与 `doctor` 会拦。
3. **命中未覆盖记缺口**：某个场景有技能可用但不适用，或找不到对应技能，往 `.ai/logs/skill-gap.log` 追加一行「时间 + 场景 + 缺什么」。主会话每次收尾必须读取该文件，把新增条目转入下方缺口表或补成技能，然后清空文件。
4. **技能优先级高于个人习惯**：技能里的硬禁项与 `AGENTS.md` 红线同级，冲突时以 `AGENTS.md` 为准。
5. **改了技能要记变更**：任何 `SKILL.md` 内容变化，必须同步升 `version` 并在下方变更记录追加一行，否则历史会话无法判断自己读的是哪一版。

## 四、元数据格式（新增技能必须遵守）

```markdown
---
name: <kebab-case 技能名>
description: "<一句话写清触发条件，写清什么场景必须使用>"
stage: <1 到 5 为顺序阶段，0 为横切技能>
version: "<主.次，字符串>"
next: <完成后应读的下一个技能名，末端写 diagnosing-flow>
---

# <技能标题>

## 一、适用与不适用
## 二、执行步骤（编号，每步有可核对的产物）
## 三、硬禁项
## 四、反例与判断标准
```

`description` 是整套机制的关键：它决定什么时候自动触发，必须写清使用场景，只写能力名一律不合格。写「做调研」不合格，写「用户提出新需求且涉及引入外部能力时必须使用」才合格。

`stage` 与 `next` 共同构成接力契约：`doctor` 会校验这两个字段是否存在，人靠它们判断下一步该读谁。

## 五、变更记录

| 版本 | 日期 | 变更内容 |
| :---: | :--- | :--- |
| 1.9 | 2026-12-31 | 吸收 ponytail 适用点：`verification-before-done` 升 1.7（核心原则补「对方案偷懒，对阅读不偷懒」；第 4 步 `review_notes` 必须按四要素「做什么 / 哪里错 / 怎么修 / 不修会怎样」书写、被拒发现连理由传给下一轮复审、代码质量检查补 `SHORTCUT` 简化注释）；`writing-task-cards` 升 1.6（review_required 说明补四要素要求）；`AGENTS.md` 编码底线第 2 条补「读清楚再动手、汇报写明跳过项与风险」与 `SHORTCUT` 注释格式，第七节复盘用 `git grep -n "SHORTCUT:"` 登记技术债台账；`docs/04_REVIEW.md` 新增技术债台账章节；`collect` 门禁 2.5 缺四要素标签打印 `[WARN]` 不阻断；`WORKFLOW_REF.md`、`protocol-details.md` 与模板决策 D-29 同步 |
| 1.8 | 2026-12-28 | 定位提速与轻量化护栏：`diagnosing-flow` 升 1.5 增实现层第 0 步缩小范围固定顺序与 `fix/*` 复现/根因要求；`verification-before-done` 升 1.6 增复现用例留存、错误信息可定位与 `repro_cmd`/`root_cause` 字段；`writing-task-cards` 升 1.5 增 XS `fix/*` 复现要求与任务轻量化边界；`research-open-source` 升 1.3 固化依赖选择顺序与体积要求；`freezing-spec` 升 1.2 依赖清单增安装体积与传递依赖列；`collect` 门禁 2.6 强制 `fix/*` 填复现命令与根因，`doctor` 与 `collect` 增体量提醒 |
| 1.7 | 2026-12-26 | 新增外部参考资料落盘约定：`grillme` 升 1.2（收到资料先存 `docs/references/` 并登记索引再拷问）、`freezing-spec` 升 1.1（外部字段以落盘资料为准，禁项补「禁止凭空编写第三方接口」）；`docs/references/INDEX.md` 模板、`AGENTS.md` 红线 8 与 `WORKFLOW_REF.md` 第四节同步 |
| 1.6 | 2026-12-26 | 审查闭环与流程分级：`writing-task-cards` 升 1.4 增可选字段 `review_required`（跨文件接口、公共命令、数据结构、并发与删除逻辑填 `true`）；`verification-before-done` 升 1.5 增第 0 步 TDD 最小循环、第 4 步两阶段审查（规格符合度 + 代码质量）与 HANDOVER 的 `review_spec`/`review_quality`/`review_notes` 字段；`diagnosing-flow` 升 1.4 增实现层 bug 系统化四阶段与连续失败 3 次上限；`collect` 增门禁 2.5 校验审查结论，`dispatch` 校验 `review_required` 为布尔值 |
| 1.4 | 2026-12-15 | 新增 `freezing-spec`（S3）填补契约冻结阶段空白，阶段顺延：`writing-task-cards` 升 1.2 改 S4，`verification-before-done` 升 1.3 改 S5，`research-open-source` 升 1.2 指向新技能，`diagnosing-flow` 升 1.2 补配置/依赖/契约门禁对照 |
| 1.3 | 2026-12-15 | `diagnosing-flow` 升 1.1，增加 `doctor` 第 9 项版本号与主干 tag 不一致、缺失版本行两条对照；`verification-before-done` 同批保持 1.2 |
| 1.2 | 2026-12-15 | `verification-before-done` 新增第 2.5 步配套文档核对，S4 出口判据补「用户可见改动已同步 `README.md` 与 `docs/小白操作手册.md`」 |
| 1.1 | 2026-12-12 | 四个技能补齐 `stage` / `version` / `next` 元数据；`research-open-source` 增加证据采集脚本用法、对比表横排硬约束、S 级豁免规则；新增 `diagnosing-flow` 横切技能 |
| 1.0 | 2026-12-11 | 建立技能库，首批四个技能与索引 |

## 六、缺口记录

技能体系自身的不足记在这里，与运行时缺口 `.ai/logs/skill-gap.log` 分开：前者是设计缺陷，后者是使用中发现的场景空白。

| 日期 | 缺口 | 影响 | 状态 |
| :--- | :--- | :--- | :--- |
| 2026-12-12 | 技能缺少自动化行为测试 | 技能写得对不对只能靠人工读，无法像代码那样跑测试 | 待解决，参考 `superpowers-evals` 的 drill 思路，当前项目无对应宿主，暂不引入 |

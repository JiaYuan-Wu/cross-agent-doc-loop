# INDEX — 流程技能库索引

> 本目录是 `AGENTS.md` 的按需展开层。主宪法只保留红线与协议骨架，具体执行步骤、模板与反例放在这里，用到哪个读哪个，避免主文件膨胀到被截断。
> 结构借鉴开源项目 `obra/superpowers`：每个技能一个目录，核心文件固定命名 `SKILL.md`，顶部 YAML 的 `description` 写明触发条件，靠触发条件命中，无需依赖人的记忆。

## 一、技能清单

| 技能 | 触发条件（何时必须读） | 路径 |
| :--- | :--- | :--- |
| `research-open-source` | 用户提出新业务需求，或需要引入任何非业务核心能力（工具类、协议、算法、集成） | [research-open-source/SKILL.md](research-open-source/SKILL.md) |
| `grillme` | M / L 级需求启动，需要把模糊想法拷问到可执行 | [grillme/SKILL.md](grillme/SKILL.md) |
| `writing-task-cards` | 契约冻结后，需要把需求拆成可并行的 `Txx` 任务卡 | [writing-task-cards/SKILL.md](writing-task-cards/SKILL.md) |
| `verification-before-done` | 子会话宣布完成前，或主会话执行 `collect` 前 | [verification-before-done/SKILL.md](verification-before-done/SKILL.md) |

## 二、加载规则

1. **命中即读全量**：触发条件命中后，完整读完对应 `SKILL.md`，禁止只看标题凭印象执行。
2. **命中未覆盖记缺口**：某个场景有技能可用但不适用，或找不到对应技能，往 `.ai/logs/skill-gap.log` 追加一行「时间 + 场景 + 缺什么」，供后续补技能。此文件已加入 `.gitignore`。
3. **技能优先级高于个人习惯**：技能里的硬禁项与 `AGENTS.md` 红线同级，冲突时以 `AGENTS.md` 为准。
4. **新增技能流程**：新建 `<skill-name>/SKILL.md`，写清 `name`、`description`（触发条件）、步骤、硬禁、反例，再登记到本索引表。

## 三、元数据格式（新增技能必须遵守）

```markdown
---
name: <kebab-case 技能名>
description: "<一句话写清触发条件，写清什么场景必须使用>"
---

# <技能标题>

## 一、适用与不适用
## 二、执行步骤（编号，每步有可核对的产物）
## 三、硬禁项
## 四、反例与判断标准
```

`description` 是整套机制的关键：它决定什么时候自动触发，必须写清使用场景，只写能力名一律不合格。写「做调研」不合格，写「用户提出新需求且涉及引入外部能力时必须使用」才合格。

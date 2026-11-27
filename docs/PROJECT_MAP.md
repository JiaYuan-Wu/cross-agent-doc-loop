# PROJECT_MAP — 项目模块与接口地图

> 本文件由主会话在每次任务合并后自动追加，目的是让主控与子会话无需翻阅历史聊天即可掌握全局。
> 只记录稳定的模块路径、对外接口与关键约定，禁止粘贴大段实现代码。

## 一、目录总览

| 路径 | 职责 | 状态 |
| --- | --- | --- |
| `AGENTS.md` / 多端入口指针 | 全局工程宪法与多 Agent 统一入口（`CLAUDE.md`、`GEMINI.md`、`WORKBUDDY.md`、`.cursor/`） | 已建立 |
| `context/` | 跨 Agent 实时上下文（`CURRENT.md`、`DECISIONS.md`、`SESSION_LOG.md`、`ENV.md`） | 已建立 |
| `.ai/scripts/orchestrate.ps1` | 调度、巡检、硬校验、归档一体化引擎 | 已建立 |
| `.ai/hooks/pre-commit` | 防止向 main 直接提交业务代码 | 已建立 |
| `.ai/logs/` | 并发子会话运行日志，已加入 .gitignore | 自动维护 |
| `docs/` | 项目需求、契约与任务流转总线（Docs BlackBoard） | 自动维护 |

## 二、模块与接口登记表

> 格式：`模块路径` → `对外接口/命令` → `简述`。每完成一个任务追加一行。

（暂无业务模块，等待首个任务合并后自动追加。）

## 三、关键约定

- 主分支 `main` 只存 `docs/`、`.ai/` 与 `AGENTS.md`，业务代码只存在于 `feat/Txx-*` 或 `fix/*` 分支。
- 任务的白名单、校验命令以 `docs/tasks/Txx-*.md` 中的 `TASK-CONFIG` JSON 为准。
- 交接状态以 `HANDOVER` JSON 为准，脚本直接反序列化，禁止破坏其 JSON 语法。

## 四、追加记录

（按时间倒序，最新在最上方。）

# STATE — 全局进度矩阵

> 本文件由 `orchestrate.ps1` 自动局部刷新，主控每次对话第一步先读这里。
> 包含 MATRIX-START 与 MATRIX-END 两个标记，标记之间的内容由脚本覆盖，请勿手动编辑该区块。

## 全局进度矩阵

<!-- MATRIX-START -->
| 任务 | 标题 | 状态 | 分支 |
| --- | --- | --- | --- |
<!-- MATRIX-END -->

## 卡死告警（BLOCKED / STALLED）

- 暂无。

## 主控下一步指令

1. 若有任务处于 `READY_FOR_MERGE`：运行 `.\.ai\scripts\orchestrate.ps1 collect <Txx>` 硬校验合并。
2. 若有新解锁为 `READY` 的任务：运行 `.\.ai\scripts\orchestrate.ps1 dispatch` 派发下一波次。
3. 若有任务处于 `BLOCKED` 或 `STALLED`：读取对应任务文档与 `.ai/logs/<Txx>.log` 定位卡点。
4. 随时运行 `.\.ai\scripts\orchestrate.ps1 status` 查看当前进度。

## 状态说明

| 状态 | 含义 |
| --- | --- |
| `WAITING` | 依赖前置任务，等待自动解锁 |
| `READY` | 已就绪，等待 dispatch 派发 |
| `RUNNING` | 子会话正在实现 |
| `READY_FOR_MERGE` | 已完成，等待主控硬校验合并 |
| `BLOCKED` | 连续修复 3 次失败或契约矛盾，需人工介入 |
| `STALLED` | 长时间无进展，需人工介入 |

<!-- AUTO-BOARD-START -->
- **最后自动巡检时间**: 2026-11-25 09:35:46
- **主控下一步指令**: **所有任务已清空归档！请回到主会话运行回归测试并生成 docs/04_REVIEW.md 收尾。**

| Task ID | 任务名称 | 波次 | 实时状态 | 分支提交数 | 交接指令 / 阻塞详情 |
| :--- | :--- | :---: | :---: | :---: | :--- |
| - | 当前无活跃任务（均已归档） | - | **ALL_DONE** | - | 可运行全量回归测试并生成 docs/04_REVIEW.md |
<!-- AUTO-BOARD-END -->

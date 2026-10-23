---
created: 2026-10-23
tags: [messages, unread, testing]
---

# T1：滚到最新消息才标已读

## 概要

已完成 T1 的已读条件、新消息按钮和模拟注入；未开始 T2。所有证据在 `tmp/2026-10-23-scroll-read/t1/`，工具在同级 `tools/`。停在历史处关窗，注入两条后重开，未读仍为 2；点按钮滚到底后清零。深浅色均通过。

## 修改与决定

- Core `ViewingContext.shouldMarkChatRead` 增加最新行与经过位置比较，空列表保留加载后已读。MessagesState 的所有原有调用点共用此条件；视图上报推进位置时补判。
- 经过位置在 MessagesState，只属于当前 Conversation 和列表生命期；切会话或列表消失清空，不从持久滚动锚点推断。上报核对 Conversation 对象身份，旧回调不能串入另一会话。
- ScrollAnchors 用行下边缘 `<= viewport.height + 1` 取最大 position，包括已在视口上方的行；长消息需下边缘到达才算。
- 恢复不能只依赖两次 Task.yield。生产视图测试证明那时仍可能拿到首次底部布局。现在只有目标锚点的几何符合恢复落点才结束恢复，然后报告位置；缺失锚点回到底部。普通 VStack、可见历史分页及图片按需下载均保留。
- 正在前台看底部时，收到推送先用旧列表的真实底部证据判断跟随，再推进经过位置、写零未读的快照。状态测试记录整个 onUnreadCountChange 序列均为 0；停上方则保留服务端未读，NotificationPolicy 未改。
- 新消息按钮是消息区底部 overlay，使用系统 bordered/material，99+ 格式、辅助功能标签、`.focusable(false)`；点击仅滚动，不调用已读接口。读取可观察的聊天快照，避免忽略观察的 ChatList 使计数失效。
- 模拟入口为鉴权 `POST /mock/messages`，只注册在 create_mock_app，校验会话与其他发送者；写模拟历史后调用真实推送 `_on_push`，未读与 SSE 均走原路径。模拟 CLI 的临时目录内有 0600 `control.json`，随目录删除，正式模式不创建。未改后端已读接口。
- README、module-shell、mock-data 和 mac/AGENTS.md 已同步。根 AGENTS.md 和协调者共享文件未改。

## 完成标准与验证

| 标准 | 证据 |
|---|---|
| A 首次底部恢复后已读 | 真实视图测试 `restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence` 的重建底部分支 |
| B 历史位置激活/重开不清 | 状态补判测试 + 深浅色关窗重开实测 |
| C 推进到最新清未读和通知 | `unreadWaitsForViewportAndBottomPushDoesNotFlash` 断言通知清理，视图滚动测试和按钮实测 |
| D 恢复瞬态与旧生命期不计 | 上述视图测试覆盖恢复锚点、消失失效；先失败后修复 |
| E 底部实时消息不闪 | 状态测试会话未读始终零，onUnreadCountChange 全序列为零 |
| F 上方实时消息不清不通知 | 状态测试验证未读保持服务端值，通知 recorder 为零；实测注入累计两条 |
| G 空态加载成功可已读 | Core `chatReadRequiresLatestRowToHavePassedViewport` 的 nil 最新行分支 |
| H Email/后台推进不清 | 同一状态测试以及 Core 非活跃/不可见/Email 矩阵 |
| 后端全套 | `backend-tests.log`：330 passed |
| mac 全套 | `mac-tests-3.log`：Core 104、State/UI 136 passed |
| 独立 Debug 构建 | `build-final.log`：Build Succeeded；DerivedData 在证据目录内 |
| 模拟自测与截图 | `history-light/dark.png`、`unread-light/dark.png`、`read-light/dark.png`，每张附同名 AX 文本 |

浅色 PID 41813、深色 PID 70403：真实滚轮上滚 → Cmd-W 关窗 → 注入两条 → 向该 PID 发送 reopen Apple Event → 截图。未读截图中模块 badge、会话未读均为 2，按钮为「↓ 2 条新消息」；点击按钮后 AX 均为 0，按钮不存在。截图前 wake-screen、仅按 PID 激活和截窗口，红绿灯有颜色。未启动用户的日常实例、未连接飞书或邮箱。

## 首败与工具错误

- `tests-red.log`：先写 Core 用例时因新参数尚不存在而编译失败，未记为行为通过。
- `behavior-red.log`：仅补参数、保留旧判定后，`chatReadRequiresLatestRowToHavePassedViewport` 两个断言失败，随后实现条件。
- `injection-red.log`：`test_injection_is_authenticated_mock_only_and_uses_push_pipeline` 预期 200、实际 404，随后添加入口。
- `injection-green.log`：入口成功后，测试检查路由时遇到 FastAPI `_IncludedRouter` 无 path；改为直接向正式 app 请求并断言 404，最终全套通过。
- `mac-tests-1.log`：旧 `firstPageFailureCanBeRetried` 仍断言加载后立即清零；更新为等几何证据后清零。
- `mac-tests-2.log`：`restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence` 实际抓到恢复瞬态误清，两个断言失败；改为锚点几何确认后，第三次全套通过。
- 一次读取 WindowManager 的旧路径不存在，改从 Services 读取；一次文档多文件 patch 因长行不匹配未应用，改用精确替换脚本。AX 工具编译有既有 activateIgnoringOtherApps 弃用警告，原日志保留。

## 清理与未验证项

`cleanup.json`：本任务三个模拟 App 均退出，各自临时数据库与控制文件已自动删除；模拟日志已复制进证据目录并删除原临时日志。没有启动浏览器、模拟器或 caffeinate；`resource-check.log` 保留 mac-dev-cleanup 限浏览器 dry-run，未清理其他任务资源。构建、截图、脚本和合成场景保留供 T2 复用。

模拟模式不写真实 Dock badge、不投递系统通知，这两项以状态调用测试与模块 badge 为证据；未做真实账号测试。未在 macOS 14 实机验证，未做 T2 全矩阵。对协调决定无异议；会话级已读提交与新消息到达之间的短竞态沿用决定表接受范围。

## 交给协调者

1. T2 可使用 `uv run tmp/2026-10-23-scroll-read/tools/inject.py APP_PID room alice TEXT`；场景在 `t1/scenario/`，自定义会话/联系人可改参数。脚本限制可执行文件必须在本任务 tmp 目录，兼容 T2 独立构建路径。
2. 建议 T2 特别复验恢复锚点、长消息和连续底部推送；本次定位并修复了仅 Task.yield 无法保证布局恢复的误清。
3. 根 AGENTS.md 的“不变量”仍写“打开会话会标已读”，请协调者改为“前台滚到最新后标已读”。共享文件未动。

## 相关文档

- [协调记录](../plans/2026-10-23-scroll-read-coordination.md)
- [模块外壳](../docs/module-shell.md)
- [模拟模式与注入](../docs/mock-data.md)
- [消息列表 VStack 原因](2026-10-18-ui-r5b.md)

## 返工：接续点（尚未实施）

收到协调者基于 `cbfa910` 的 R1/R2 返工要求后，已读取决定表、当前 ConversationView 和 ScrollAnchorTests。`agent-inspect-session.sh` 报告 context 43%（117730 tokens）；按协调记录共同约束停止，由协调者开新 tab 接续。本轮没有修改功能代码、运行测试、构建或启动模拟实例；返工尚未完成，不能签收。

后续执行顺序：

1. R2 先写测试并保留首败：请求恢复后目标几何持续不匹配，短时限后必须按当时真实几何退出恢复，恢复位置上报、锚点保存与可见历史分页；首次布局瞬态仍不可误清。现有 `restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence` 必须保留通过。
2. 当前 `finishRestoration` 只有锚点几何匹配分支，没有超时；恢复 `.task` 两次 yield 后设置 restorationRequested 并调用它。建议增加约 0.75 秒的可取消兜底，读取届时 currentFrames，不能捕获请求开始时的帧；正常匹配仍立即结束。超时结束也要执行正常几何处理，不能只切布尔值而遗漏锚点保存。此为接续建议，尚未实现或验证。
3. R1 按决定改为强调色实心胶囊、白字和轻阴影，保留辅助功能与不抢输入焦点。原按钮在 ConversationView 的 overlay 中，当前是 bordered + regularMaterial 背景。
4. 全套 `cd backend && uv run pytest`、`make -C mac test`、独立 DerivedData 构建；按关窗—注入两条—重开流程重截深浅按钮和点击清零证据，归档 `tmp/2026-10-23-scroll-read/t1/rework/`。已有 `tools/accept.py`、`inject.py`、按 PID 校验的 `ax` 可复用，但要改输出目录，避免覆盖首轮证据。
5. 继续在本节记录实际首败、实现决定、测试数、截图与清理，然后代码/测试/总结一起提交。不要把本次接续文档提交当成返工完成提交。

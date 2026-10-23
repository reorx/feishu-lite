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

## 返工：R1 / R2 已完成

`scrollread-t1r` 接续首轮 `113bd96` 和接续记录 `883d4f2`，按 R2 首败→恢复兜底→R1 外观→全套测试与独立构建→模拟验收的顺序完成。上轮因 context 43% 停止的记录保留在 `883d4f2`；本轮验收前 context 28%，没有开新 tab、委派或开始 T2。

### 实现与决定

- **R2**：请求恢复后启动 750ms 的 SwiftUI `.task(id:)`。目标几何正常吻合时仍立即结束恢复；任务随正常结束、视图消失取消，并在醒来后检查取消状态。超时时读取当前 `currentFrames` 和最新视口高度，不捕获首次底部布局。确认和超时两条路径共用 `updateViewport`，同时恢复经过位置上报、底部状态和锚点保存；`isRestoringScroll` 解除后原有历史可见性 task 恢复分页。没有引入强制滚到底，也没有修改恢复锚点规则。
- **R1**：原灰色 bordered/material 改为系统 `borderedProminent` + capsule、`Color.accentColor` 和白字，与发送按钮使用同一强调色；加 5pt 模糊、向下 2pt、18% 黑色的轻阴影。保留底部 overlay、辅助功能标签、`.focusable(false)` 和仅滚动的点击行为。
- 修改范围仅 `ConversationView.swift`、`ScrollAnchorTests.swift` 和本总结。用户行为说明沿用首轮文档；共享文档没有修改。本轮是原行为的返修，不新增 README 功能说明。

### 实际首败与测试

证据路径均相对 `tmp/2026-10-23-scroll-read/t1/rework/`。

- **`tests-red.log`**：先写 `interruptedRestorationTimesOutUsingCurrentGeometryAndResumesPaging`，用真实 NSHostingView/NSScrollView 和合成后端，在恢复请求期间通过 clip bounds 通知模拟用户滚动覆盖恢复位置，没有替换生产几何帧。旧实现出现 **5 个实际断言失败**：经过位置仍为 nil、位置未小于最新行、保存锚点没更新、历史没有从 61 翻到 31、随后滚到底未读仍不为零；整轮退出码 2。没有把编译失败或超时当成该首败。
- 新测试先确认早期几何仍被屏蔽、未读保持 2、历史未提前翻页；等待兜底后断言以当前上方位置上报、未误清、锚点更新、历史翻页恢复，随后到底清零。追加 `disappear=true` 参数，确认兜底前销毁视图后，延迟任务不复活证据、不改锚点、不翻页、不清未读。两组输入均通过。
- 原 `restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence` 保持通过，继续保护首次底部瞬态、正常恢复和旧生命期失效。
- `mac-tests.log`：第一次实现后 Core **104**、State/UI **137** 项通过。新增取消分支后 `mac-tests-final.log` 再跑全套：Core **104**、State/UI **137** 项（新增参数化测试含 **2** 组输入），全绿。
- `backend-tests.log`：在 `backend/` 下运行 `uv run pytest`，**330 passed / 56.76 秒**。
- `build.log`：`make -C mac build DERIVED_DATA=/Users/reorx/Code/feishu-lite/tmp/2026-10-23-scroll-read/t1/rework/DerivedData`，**Build Succeeded**。未覆盖用户运行中的构建目录；构建只有已有的 destination 选择提示。

### 模拟验收与证据

复用首轮 `t1/scenario/`、`tools/ax` 和 `tools/inject.py`；本轮驱动为 `rework/accept.py`。深浅色分别走真实滚轮上滚→Cmd-W 关窗→注入两条别人消息→按 PID reopen→截图→真实鼠标点击按钮。重开后模块和会话未读仍为 2，按钮「↓ 2 条新消息」可见；点击后未读为 0、按钮消失，点击前后焦点均为消息输入框 AXTextArea。

- 最终外观与读前/读后证据：`history-light.png`、`unread-light.png`、`read-light.png`，以及对应 `*-dark.png`；各张附同名 AX 文本。强调色实心白字胶囊与灰色消息气泡明显区分，阴影提供浮层边界；最终按钮截图红绿灯有颜色。
- `accept-light.json`、`accept-dark.json` 记录实例 PID、后端 PID 和点击前后焦点，日志分别在 `accept-light.log`、`accept-dark.log`。
- 浅色首轮截图窗口失焦，留在 `inactive-light/`，不算外观验收。第二次重试仍失焦，且驱动用关窗前的旧窗口坐标点击输入框导致焦点断言失败，原始 traceback、截图和清理记录保留在 `inactive-light-retry/`。修正驱动：截图前真实点击自己窗口标题栏成为 key，重开后重新读取窗口位置，再验证输入框焦点。此为验收脚本修正，没有修改产品代码或把失败改写为通过。

### 清理与边界

每轮驱动在 finally 中只退出自己记录的 App PID；`cleanup-light.json`、`cleanup-dark.json` 和两次浅色非最终轮次子目录的 cleanup 记录确认 App、各自后端均退出、临时数据库/control.json 已删除。模拟日志归档为 `mock-<PID>.log` 后删除系统临时日志；场景、构建、脚本和截图保留给 T2。没有启动浏览器、iOS 模拟器或 caffeinate；`resource-check.log` 的 `mac-dev-cleanup --only browser --min-age 2 --dry-run` 显示 nothing to clean，没有清理别人的资源。

未读 Dock/系统通知仍按模拟模式的隔离限制以状态测试和侧栏 badge 验证；未连真实飞书/邮箱，未碰真实数据或钥匙串，未做 macOS 14 实机验收。没有开始 T2 全矩阵。对协调决定无异议，本轮无新增待协调问题；原「交给协调者」的 T2 建议仍适用。

---
created: 2026-10-23
tags:
  - coordination
  - messages
  - unread
---

# 滚到才算已读：协调记录

本文由协调者（主会话 Claude Code）编写，既是各执行者共用的 brief，也是协调记录。协调者定的部分，执行者可以在自己的总结里提出反对并写明理由。

## 背景

用户报告（2026-10-23）：Dock 图标上有未读 badge，点开窗口，当前选中的会话正好就是来新消息的那个。badge 和这个会话的未读立刻被清掉，但消息列表的滚动位置还停在上面，那两条真正的新消息根本不在视口里。用户的感受是"好像已经读了，又不知道该读什么"。

原因：`MessagesState.markReadIfViewing` 只看 `ViewingContext.shouldMarkChatRead` 的四个条件：App 激活、窗口可见、在 Messages 模块、会话首页已加载，跟滚动位置无关。窗口重开时 `MessageScrollView` 按 `detailScrollAnchors` 恢复到上次的位置，新消息在视口下方，可激活或窗口成为 key 时的 `reevaluateViewing()` 已经把会话标成已读了（同时清掉了这个会话的系统通知，并调用后端 `POST /chats/{id}/read`，手机上的未读也跟着清掉）。

用户要的规则：只有视口底部真的经过、显示出了那条消息，才清 badge、标已读。

## 决定表

| 问题 | 决定 | 谁定的 |
|---|---|---|
| 谁执行 | 全部交给 Astra（Codex，`gpt-6-astra`，effort medium），包括界面 | 用户 |
| 已读粒度 | 到底才清：视口底部经过会话里最新一条已加载消息时，整个会话标已读；没到之前未读数、badge、系统通知都不动。不做"滚过一条减一条" | 用户，2026-10-23 |
| 后端已读接口 | 不改。仍是 `POST /chats/{id}/read`，后端按 `chat.last_position` 全部标已读。"刚标已读时恰好又来一条"会被一起标掉，窗口很短，接受 | 协调者（随"到底才清"） |
| 新消息入口 | 加"↓ N 条新消息"浮动按钮：会话有未读、且最新消息还在视口下方时出现，点一下滚到最新；滚到底后按钮消失、会话随之标已读 | 用户，2026-10-23 |
| 按钮点了滚到哪 | 滚到最新（底部），不是第一条未读。客户端不知道确切的第一条未读是哪条 | 用户选项原文 |
| "经过并显示"的判定 | 一行消息的下边缘到达或高于视口底部（容差 1pt）就算经过；已滚到视口上方的行也算。高于视口的长消息，下边缘进入视口才算 | 协调者 |
| 恢复滚动期间的几何 | 不算。`.defaultScrollAnchor(.bottom)` 的首次布局会短暂显示底部，再由 `.task` 滚回记住的锚点；恢复完成（`isRestoringScroll == false`）之后的几何才算 | 协调者 |
| 视图消失后 | "经过的位置"随消息列表视图消失（关窗、切模块、切会话）而作废，重新出现时只认新的几何。否则关窗前的旧值会让重开窗口又变回"打开即已读" | 协调者 |
| 在底部看着时收到新消息 | 视为已看到：视图会自动跟到底部，不能让会话列表的未读和 Dock badge 先 +1 再归零闪一下 | 协调者 |
| 停在上方、正看着这个会话时收到新消息 | 未读 +1、badge +1、出按钮；**不弹系统通知**（维持"正在看这个会话就不通知"的原规则，只是不再标已读） | 协调者 |
| 没有可显示消息的会话（空态） | 维持原行为：加载成功即标已读，因为没有东西可滚 | 协调者 |
| 验收怎么造"别人发来的消息" | 模拟模式现在没有运行时注入。T1 加一个**只在模拟模式存在**的注入方式，走和真实推送相同的服务路径（未读 +1、SSE `message.new`）。具体形式由 T1 定 | 协调者 |
| 抢焦点 | 用户同意 T1、T2 验收时多次把**自己启动的模拟实例**短暂切到前台；只按 PID 激活，不碰用户的 App | 用户，2026-10-23 |
| 拆分 | T1 实现 + 自动测试 + 注入机制 + 模拟模式自测；T2 由新 Astra 做独立验收矩阵。T2 依赖 T1 的注入方式，串行 | 协调者 |
| T1 返工 R1：按钮外观 | `113bd96` 的按钮是灰色 bordered 按钮叠在 material 胶囊上，颜色和消息气泡几乎一样，没有阴影，压在最后一条气泡上像一个气泡，不像浮动控件。改成强调色实心胶囊（白字，和发送按钮同一套强调色）加轻阴影，深浅色都要和气泡明显区分 | 协调者，审 T1 截图时定 |
| T1 返工 R2：恢复兜底 | `finishRestoration` 只在目标锚点几何吻合时结束恢复，没有兜底。一旦对不上（内容边距、恢复中用户就开始滚动、窗口尺寸变化），`isRestoringScroll` 会一直为真：锚点不保存、往上翻不加载历史、已读证据不上报、按钮不出现，直到用户滚到底。加一个有界兜底：请求恢复后超过短时限（例如 0.5–1 秒）仍未确认，就按当时的真实几何结束恢复。那时首次布局的瞬态早已过去，几何就是用户看到的，按它判已读是对的 | 协调者，审 T1 代码时定 |
| T2 第 9 项（切回会话丢落点） | 现在修：内存里保留最近看过的会话已加载的消息，切回时复用，恢复原来的落点。另派 T3 | 用户，2026-10-23 |
| 缓存几个会话 | 最近 8 个（和邮件正文"最近 8 封"的内存缓存同一量级）；只存内存，不落盘；登出或换账号清空 | 协调者 |
| T2 未验证的 3、6 后半、7、10、11 | 接受，不补跑：3、10 有自动测试覆盖，6 后半和已通过的 1 是同一路径；7、11 和 3 的实机表现记进 known-issues 的未验收项，日常使用中观察 | 用户，2026-10-23 |

## 必读

所有执行者先读：

1. 根 `AGENTS.md` 和 `mac/AGENTS.md`（尤其布局约束：分栏里不用 `fixedSize(vertical:)`，消息详情保持普通 `VStack`）。
2. 本文全文。
3. `kb/docs/module-shell.md`（已读、通知、badge 的现行规则）。
4. `kb/docs/mock-data.md`（模拟模式的启动、隔离、截图方法）。
5. 要运行 App 的任务：`~/.claude/docs/DESKTOP_APP_TESTING.md`。

T1 额外读：`kb/sessions/2026-10-18-ui-r5b.md`（为什么消息列表是普通 VStack、历史翻页靠可见性触发）。相关代码入口：

- `mac/FeishuLiteCore/Sources/FeishuLiteCore/ModuleShell.swift`：`ViewingContext.shouldMarkChatRead`
- `mac/FeishuLite/Model/MessagesState.swift`：`markReadIfViewing` 和它的所有调用点、`received`
- `mac/FeishuLite/Model/AppState.swift`：`reevaluateViewing`、激活/窗口 key 的观察
- `mac/FeishuLite/UI/ConversationView.swift`：`MessageScrollView` 的 `onPreferenceChange`、恢复 `.task`、`isAtBottom`
- `mac/FeishuLite/UI/ScrollAnchors.swift`：`VisibleScrollRows`
- `backend/src/feishu_lite/mock.py`、`service.py`（推送进来的消息怎么让未读 +1）

T2 额外读：T1 的总结。

## 任务

| 任务 | agent 名 | 类型 | 依赖 | 验证方式 |
|---|---|---|---|---|
| T1 已读条件 + 新消息按钮 + 模拟注入 | `scrollread-t1` | Astra（`--kind codex`，`--yolo -m gpt-6-astra -c 'model_reasoning_effort="medium"' --no-daemon`） | 无 | Core/State/后端测试数量、构建、模拟模式截图 |
| T1r 返工 R1/R2（接续 T1） | `scrollread-t1r` | Astra（同上） | T1 | 同 T1；总结追加到 T1 总结的「返工」一节 |
| T2 独立验收 | `scrollread-t2` | Astra（同上） | T1 签收 | 模拟模式场景矩阵，截图 + AX 读数 |
| T3 切回会话恢复落点 + 邮件测试复核 | `scrollread-t3` | Astra（同上） | T2 | State/视图测试、全套测试、模拟模式复验第 9 项 |

### T1 已读条件 + 新消息按钮 + 模拟注入

范围：

1. **已读条件**（Core + `MessagesState` + 消息列表视图）
   - 消息列表视图按决定表的判定，向状态层报告当前会话"视口底部经过的最大 position"。只在恢复滚动完成后报告，视图消失时作废，切会话时不串用。
   - 标已读在原有条件之外，再要求"经过的位置 ≥ 当前会话最新一行的 position"。所有现有调用点（打开、重试、收到消息、重连补拉、落后重拉、激活/窗口 key/切回 Messages 的补判）走同一个条件；另外加一个触发点：经过的位置前进时补判。
   - 判定规则放进 Core，先在 `FeishuLiteCoreTests` 写行为测试（`ModuleShellTests` 或新文件），再改 `MessagesState` 并在 `mac/Tests/FeishuLiteStateTests` 写状态调用测试。几何换算（行的 frame → 经过的位置）也要有测试，可以放在 `ScrollAnchorTests`。
   - 在底部看着时收到新消息不闪：状态测试断言整个过程中这个会话的未读没有变成非 0、`onUnreadCountChange` 没有报出 +1。做不到就在总结里写明原因和实际表现。
2. **"↓ N 条新消息"按钮**
   - 出现条件：这个会话 `unread > 0`，恢复滚动已完成，最新一行还没被视口底部经过。N 取会话的未读数，超过 99 显示 `99+`。免打扰会话照样显示。
   - 点击：滚到底部，之后的已读走正常路径（不在按钮里直接调标已读）。
   - 位置：消息区底部居中，浮在列表上方（overlay，不插进 VStack，不改变列表布局），不压住输入框。深浅色都清楚；有可读的辅助功能标签；点击不抢输入框的键盘焦点。外观跟随系统控件风格，参考侧栏和提示条现有组件，不自造配色。
3. **模拟注入**
   - 只在模拟模式存在的运行时入口，让验收脚本从 App 外面让"某个联系人往会话 X 发一条消息"。消息要走真实推送的同一条服务路径：后端未读 +1、SSE 发 `message.new`，App 照真实情况处理未读、badge 和通知策略。
   - 形式自定（例如模拟后端的一个受 token 保护的接口、或者一个监视的投递目录）。要求：真实数据源和正式后端里不存在这个入口；脚本不需要读用户真实 App 的任何东西；有后端测试；写进 `kb/docs/mock-data.md`。验收用的调用脚本放 `tmp/2026-10-23-scroll-read/tools/`，让 T2 直接复用。
4. **文档**：`README.md` 第 70 行附近的已读说明（用户能感知的行为变了，加上"滚到最新消息才算"和新消息按钮）；`kb/docs/module-shell.md` 的聊天已读一段；`mac/AGENTS.md` 里 `ViewingContext` 那一条如有必要；`kb/docs/mock-data.md` 的注入说明。

不做：

- 不做"滚过一条减一条"，不给后端已读接口加 `max_position`。
- 不做未读分隔线、不做跳到第一条未读、不改恢复滚动的落点。
- 不改邮件的已读规则。
- 不把消息列表改回 `LazyVStack`，不处理 `kb/known-issues.md` 里已有的翻页、跳动、内存问题。
- 不改通知策略（`NotificationPolicy`），只是标已读的时机变了。

完成标准：

- 行为测试先写、先看到失败；总结里贴出首败的测试名。至少覆盖：
  - A 首次打开有未读的会话，恢复落在底部 → 恢复完成后标已读（行为和以前一样，只是时机在布局之后）。
  - B 停在上方、窗口重开/重新激活 → 不标已读，未读和 badge 不变。
  - C B 之后经过的位置前进到最新一行 → 标已读，清这个会话的通知。
  - D 恢复滚动期间的几何不算；视图消失后旧的经过位置不算。
  - E 在底部看着时收到消息 → 已读且未读不闪。
  - F 停在上方、正看着时收到他人消息 → 未读 +1，不标已读，不通知。
  - G 空态会话加载成功 → 标已读。
  - H 切到 Email 或 App 失去激活时，经过位置前进也不标已读。
- `cd backend && uv run pytest`、`cd mac && make test` 全绿，总结里写通过数；`make build DERIVED_DATA=<本任务目录>/DerivedData` 成功。
- 模拟模式自测（截图归档到 `tmp/2026-10-23-scroll-read/t1/`）：会话停在上方 → 关窗 → 注入 2 条他人消息 → 重开窗口：会话列表未读仍是 2、按钮显示"↓ 2 条新消息"；点按钮 → 滚到底、未读清零、按钮消失。按钮深浅色各一张。
- 文档已更新；总结写好；提交。

### T2 独立验收

只验收，不改产品代码、测试或文档。发现问题时保留证据写进总结，由协调者安排修复。原因：独立验收的价值在于验收者不替实现者圆场。

T1 的实际产出（详见 T1 总结和返工一节）：

- 已读条件在 Core `ViewingContext.shouldMarkChatRead`；经过位置在 `MessagesState.passedPosition`，由 `ConversationView` 的 `MessageScrollView` 在恢复完成后上报，视图消失时清掉。恢复确认有 750ms 兜底（`5808dc2`）。
- 按钮：消息区底部居中的强调色实心胶囊「↓ N 条新消息」，辅助功能标签「N 条新消息，滚到最新消息」，`.focusable(false)`。
- 注入：`uv run tmp/2026-10-23-scroll-read/tools/inject.py <App PID> <chat_id> <sender_id> <文本>`，走模拟后端鉴权接口 `POST /mock/messages` 和真实推送路径。脚本要求 App 可执行文件在 `tmp/2026-10-23-scroll-read/` 下，所以 T2 的构建放 `tmp/2026-10-23-scroll-read/t2/DerivedData`。
- 可复用：场景 `tmp/2026-10-23-scroll-read/t1/scenario/`（会话 `room`、联系人 `alice`），按 PID 校验的 AX 工具 `tmp/2026-10-23-scroll-read/tools/ax`，驱动 `tmp/2026-10-23-scroll-read/t1/rework/accept.py`。需要更多会话或长消息时，复制场景到 `t2/scenario/` 再改，不改 T1 的目录。
- T1r 踩过的坑：截图前要真实点一下自己窗口的标题栏让它成为 key 窗口，否则截到失焦外观；重开窗口后要重新读取窗口位置，不能用关窗前的坐标。

矩阵（每项都要有截图和 AX 读数；读侧栏模块 badge、会话行未读、按钮是否存在）：

1. 用户报告的原场景：当前会话停在上方 → 关窗 → 注入 2 条 → 从 Dock 重开（按 PID 发 reopen）。未读仍是 2、按钮出现；用真实滚轮滚到底 → 清零、按钮消失。
2. 同 1，App 不关窗、只切到别的 App 后台（让自己的实例失去激活），再激活：不清；点按钮 → 清零。
3. 激活并停在底部看着时，连续注入 3 条（间隔 1 秒内）：自动跟随到底；会话未读和模块 badge 不出现非 0。用尽量高频的 AX 采样，写明采样间隔；单帧闪烁采样不到时如实写，结论以 T1 状态测试为准。
4. 激活、停在上方时注入：未读 +1、按钮显示 1；再注入一条变成 2；滚到底后清零。
5. 首次打开有未读、没记住锚点的会话（启动后第一次点开）：落在底部、立刻已读、不出现按钮。
6. 停在上方时 ⌘2 切到 Email 再 ⌘1 切回：不清；关窗再开：不清。
7. App 在后台、窗口可见、停在底部时注入：窗口自动跟随；未读保持；激活后清零。
8. 注入一条高于视口的长消息（多行长文本）作为最新一条，停在它上方：只露出上半段时不清；下边缘进入视口时清零。
9. 会话 A 停上方有未读，切到会话 B 再切回 A：A 的未读不被误清，按钮仍在；B 的状态不受 A 影响。
10. 恢复兜底：A 停上方，关窗再开，重开后立刻（1 秒内）往上滚动：不误清；随后能继续往上翻出更早的历史；再关窗重开，落在刚才的新位置。
11. 点按钮不抢焦点：点之前在输入框键入几个字，点按钮后焦点仍在输入框，字还在。

模拟模式不写 Dock badge、不投递系统通知，这两项以侧栏模块 badge、会话列表未读和 T1 的状态测试为准，总结里写明。

中断后接续（2026-10-23）：第 1、2 项已通过，证据保留。先只读分析第 3 项：注入前会话已有 1 条未读、按钮已出现，查清是测试前提问题（会话没落在底部、App 没激活、场景初始未读）还是产品缺陷，给出证据；再查第 4 项模拟实例为什么很快退出。之后按上面的防护重跑第 3 项和剩下的第 4–11 项。确认是产品缺陷的，写复现步骤和证据交给协调者，不要自己改产品代码。

完成标准：11 项逐项给出 通过/失败/无法验证，每项附证据路径；失败项写复现步骤和实际表现。证据放 `tmp/2026-10-23-scroll-read/t2/`。

### T3 切回会话恢复落点 + 邮件测试复核

背景：T2 第 9 项。切回会话时 `MessagesState.selectionChanged` 每次新建 `Conversation`，只加载最新一页（`BackendClient.pageSize = 30`）。记住的锚点行不在这一页里时，T1 的 `rows.contains` 判断退回底部，于是丢掉落点，落到最新消息后按规则标已读。改动前同样会跳到底，只是那时本来就是打开即已读。证据见 `kb/sessions/2026-10-23-scroll-read-t2.md` 第 9 项。

范围：

1. **会话缓存**：`MessagesState` 在内存里保留最近看过的 8 个会话的 `Conversation`（已加载的消息、翻页游标、首页已加载状态），按最近使用淘汰。重新选中时复用缓存，再照常 `loadLatest` 合并新消息。登出、换账号时清空；草稿行为保持不变（现在存在 `drafts` 里，复用 `Conversation` 时不能丢草稿，也不能让两份草稿互相覆盖）。
2. **已读规则不变**：经过位置仍按"列表生命期"作废，切会话时重置；复用缓存不能带来旧的已读证据。
3. **落点**：
   - 记住的锚点在缓存的消息里：回来时恢复到原位，新消息在下方时未读保留、按钮出现。
   - 记住的是底部：回来后落在合并新消息之后的最新位置（离开期间来的消息也显示出来），然后按规则标已读。不能因为恢复期间追加了新行，落在旧的底部、再靠 750ms 兜底出按钮。
   - 离开期间来的新消息超过一页、`mergeLatestPage` 丢掉旧消息（有洞）时，锚点不在了，退回底部是可以接受的，写进总结。
4. **测试先行**：在 `mac/Tests/FeishuLiteStateTests` 写状态和真实视图测试（参考 T1 的 `restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence`）：A 停在第一页之外的历史、A→B→A 回到原位且未读不清；底部锚点回来落在合并后的最新；缓存超过 8 个淘汰最久的；登出清空；草稿保留。先看到失败再实现。
5. **邮件测试复核**：T2 跑全套时 `MailIntegrationTests.productionStreamConsumerMaintainsChatOrderDuringHeldMailStatusAndEndsCleanly` 在 `MailIntegrationTests.swift:634` 失败一次（`MailHTTP.count("/mail/status") <= 2`），T1、T1r 的全套是绿的。单独重复跑这个测试至少 20 次，再跑两遍完整的 `make test`，记下失败次数。判断它是和本次改动有关，还是负载下的时序抖动。和本次改动有关就找出根因并修；只是抖动就不改测试，写进总结交给协调者。
6. **模拟复验**（遵守共同约束里的系统层事件防护）：照 T2 第 9 项的步骤（场景可复用 `tmp/2026-10-23-scroll-read/t2/scenario/`，驱动参考 `t2/accept.py`）：A 停在历史上方、注入 1 条、切 B、切回 A，A 回到原位，未读 1，按钮 1；滚到底后清零。再加一项：A 停在底部、切 B、注入 1 条到 A、切回 A，落在最新，未读清零。失焦就记为无法验证，不刷屏重试。
7. **文档**：`kb/docs/module-shell.md` 里讲滚动锚点和内存保存的那句，补上会话缓存。

不做：不改已读规则和按钮；不改翻页大小；不把消息列表改回懒加载；不给后台未选中的会话实时合并推送消息（回来时 `loadLatest` 补齐即可）。

完成标准：上面的测试先失败后通过（贴首败）；`cd backend && uv run pytest`、`make -C mac test` 全绿（或邮件那一项有明确的复核数据）；独立构建成功；两个模拟复验场景各有截图和 AX 读数，放 `tmp/2026-10-23-scroll-read/t3/`；总结 `kb/sessions/2026-10-23-scroll-read-t3.md`。

## 共同约束

- 只做自己的任务，做完就停，不开始下一个任务，不改本文件。原因：协调者要按上一个任务的实际产出定下一个任务的 brief。
- 只改自己范围内的文件。范围外看到的问题写进总结的「交给协调者」，不要顺手改。
- 工作目录 `/Users/reorx/Code/feishu-lite`，分支 master。不建分支或 worktree，不 push、不发布、不打 tag。
- 只 `git add` 自己改的文件，用 `git commit -m "..." -- <自己的文件>` 只提交这些路径。协调者可能在同一个 checkout 里提交。
- 归协调者的共享文件：`kb/known-issues.md`、`kb/next-up.md`、`kb/todo.md`、根 `AGENTS.md`、本文件。要改的内容写进总结的「交给协调者」。
- 不自己开辅助 tab，不委派其他 agent。context 超过 40% 时，停在一个干净的点，在总结里写好接续，然后回复协调者，由协调者开新 tab。
- 功能代码测试先行（BDD）：先写行为测试，看到它失败，再实现。不跑 formatter 或 style linter。
- 后端测试要先进入 `backend/` 再跑 `uv run pytest`。在仓库根用 `uv run --project backend pytest backend/tests` 不切换工作目录，会出现假失败。
- **不要动用户正在用的 App。** 用户日常用的 FeishuLite 是 `mac/.build/DerivedData` 下的 Debug 构建，现在正在运行（pid 21719）。
  - 不用 `make run`、`make dev`，不用 `pkill FeishuLite` 之类按名字结束进程。只按 pid 结束自己启动的进程。
  - 构建用 `make build DERIVED_DATA=$PWD/tmp/2026-10-23-scroll-read/<任务>/DerivedData`；`make run-mock` 同样传自己的 `DERIVED_DATA`。不要覆盖 `mac/.build/DerivedData`。`make test` 走 SPM，不受影响。
  - 不读真实的 `~/Library/Application Support/FeishuChat/`，不读写真实钥匙串条目，不改正式偏好域里 App 自己的键，不碰登录项。
- 不连真实飞书或真实邮箱，不往任何聊天发消息，不用 `tmp/bot_send.sh`。确实需要真实环境时，停下来问协调者。
- 端口：模拟后端由 App 随机分配端口。需要单独跑后端调试时，T1 用 18821–18829，T2 用 18831–18839，用前确认空闲。
- **前台与截图**：用户同意短暂把自己的模拟实例切到前台。用 `NSRunningApplication(processIdentifier:)` 或按 pid 的 AX 操作激活，不按 App 名字激活（同 bundle id 的用户实例会被误激活）。截图前先跑 `wake-screen`，确认红绿灯有颜色；只截自己实例的窗口（按 pid 找 layer 0 窗口，`screencapture -x -l <窗口 id>`）。长时间验收用 `caffeinate -d`。
- 前几轮踩过的工具坑：AX 设值不会更新 SwiftUI 的 binding，要用真实键入；长文本键入时窗口可能中途失去激活；系统"键盘导航"是关闭的，不要依赖 Tab 聚焦，也不要改这个全局设置。滚动用真实滚轮事件，不要只用 AX 改滚动条的值。
- **系统层事件防护**（2026-10-23 T2 中断后补充，用户要求）：`tools/ax` 的 click/key/type/scroll 都用 `CGEvent.post(tap: .cghidEventTap)` 发到系统层，落到当时最前面的窗口。如果那一刻最前面不是自己的模拟实例，⌘W、键入的文字、点击会落到用户的窗口里。每次发这类事件前，都要确认 `NSWorkspace.shared.frontmostApplication?.processIdentifier` 等于自己的模拟实例 PID，点击和滚动的坐标落在自己窗口的 frame 内；不满足就立即放弃这一项，记为「无法验证（失焦）」，不要重试刷屏。
- 驱动脚本要跟着 agent 停：在前台运行，agent 被中断时它也随之结束，不要放到后台继续跑。清理按 PID 结束自己的进程，`ax quit` 失败时退回 `kill <pid>`，不能让清理步骤自己崩掉。
- 可以参考但不要依赖 `tmp/2026-10-17-email-reader-finish/u1/tools/` 和 `tmp/2026-10-18-ui-fixes/r8b/tools/` 里的启动、窗口、截图、AX 脚本。
- 收尾时清理自己启动的东西：App 实例、后端、临时目录、caffeinate。只清自己的，证据保留。

## 交付物

- 总结：`kb/sessions/2026-10-23-scroll-read-<任务小写>.md`。内容：
  - 做了什么，逐条对照完成标准，附证据路径。
  - 自己做的决定（尤其注入方式、"经过位置"放在哪一层、怎么避免闪烁）。
  - 对本文决定的异议（如有）。
  - 未验证项。
  - 首败和工具错误：保留原始输出，不改记为通过。
  - 清理情况。
  - 「交给协调者」。
- 证据：`tmp/2026-10-23-scroll-read/<任务小写>/`。
- 提交：代码、测试、文档和总结一起提交。
- tab 里的最后一条回复：提交 hash、总结路径、一句话结论，然后停下。

## 状态

只有协调者改这一节。

| 任务 | 状态 | agent / tab | 结果提交 | 监视器 |
|---|---|---|---|---|
| T1 | 已签收（含 T1r 返工） | `scrollread-t1` / tab `w47:tA`（pane `w47:pD`） | `113bd96`、`883d4f2` | 已结束 |
| T1r | 已签收 | `scrollread-t1r` / tab `w47:tB`（pane `w47:pE`） | `5808dc2` | 已结束 |
| T2 | 已签收（用户接受未验证项；第 9 项转 T3）。`a55c0df` 交付。1、2、4、5、8 通过；9 失败（A→B→A 回到 A 跳到底并清未读）；3、6 后半、7、10、11 失焦或前提未成立，无法验证；`make test` 有 1 项邮件集成测试失败（`productionStreamConsumerMaintainsChatOrderDuringHeldMailStatusAndEndsCleanly`，`/mail/status` 次数断言），T1/T1r 时全绿 | `scrollread-t2` / tab `w47:tC`（pane `w47:pF`），context 44% | `a55c0df` | 已结束 |
| T3 | 已签收 | `scrollread-t3` / tab `w47:tD`（pane `w47:pG`） | `0dd9267` | 已结束 |

审阅基线：`0dd9267`（T1、T1r、T2、T3 全部签收）。

协调者对 T2 第 9 项的核对（读代码和 T2 证据）：切回会话会新建 `Conversation`，只加载最新一页（`BackendClient.pageSize = 30`）。A 停在历史 ~120 时，保存的锚点行不在重新加载的 122–151 里，T1 的 `rows.contains` 判断退回底部，于是落在最新消息并按规则标已读。改动前 `scrollTo` 一个不存在的 id 什么也不做，列表同样停在 `.defaultScrollAnchor(.bottom)`，所以"跳到底"是旧限制；新的是跳到底后会标已读。这时新消息确实显示在视口里，符合"看到才算读"，问题在于落点没恢复。

收尾（2026-10-23）：`kb/known-issues.md` 新增「聊天已读：滚到最新才算已读有几个场景没在真实界面验收」，列出 T2 未验证、用户接受的项；根 `AGENTS.md`「当前状态」加一段说明，不变量里的已读描述改为"首次打开默认落在底部"。邮件集成测试 `productionStreamConsumerMaintainsChatOrderDuringHeldMailStatusAndEndsCleanly` 只在 T2 全套里失败过一次，T3 单跑 20 次、全套 2 遍都通过，没有证据和本次改动相关；不登记 known-issues（它是测试稳定性，不影响 App 使用），记录留在 T2、T3 总结。会话缓存的边界（被淘汰或离开期间新消息超过一页时退回底部）是有意取舍，写在 `kb/docs/module-shell.md`。所有执行者已清理自己启动的模拟实例、后端、临时目录和 caffeinate，协调者核对 `pgrep` 无残留。

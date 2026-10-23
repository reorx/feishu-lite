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

T1 签收后按 T1 的实际产出（注入方式、按钮行为、已知限制）定稿本节。先写下预定的矩阵：

1. 用户报告的原场景（关窗或 App 在后台，当前会话停在上方，来 2 条）：重开后未读不清、按钮出现；手动滚到底 → 清零。
2. 同 1，改为点按钮。
3. 激活并停在底部看着时收到消息：自动跟随，会话列表未读和模块 badge 不闪（连续采样 AX 或高频截图）。
4. 激活、停在上方时收到消息：未读 +1、按钮出现，滚到底后清零。
5. 首次打开有未读、没有记住锚点的会话：落在底部、立刻已读。
6. 停在上方时切到 Email 再切回、关窗再开：不清。
7. App 在后台但窗口可见、停在底部时收到消息：激活后已读。
8. 高于视口的长消息作为最新一条：下边缘进入视口才清。
9. A 停上方有未读，切到 B 再切回 A：不串用、不误清。

模拟模式不写 Dock badge、不投递系统通知，这两项以侧栏模块 badge、会话列表未读和 T1 的状态测试为准，总结里写明。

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
| T1 | 首轮已审；返工由 T1r 接续（原 agent context 43% 停下，`883d4f2` 只写了接续点） | `scrollread-t1` / tab `w47:tA`（pane `w47:pD`） | `113bd96`、`883d4f2` | 已结束 |
| T1r | 进行中（2026-10-23 派发） | `scrollread-t1r` / tab `w47:tB`（pane `w47:pE`） | | `bvvzw3p08` |
| T2 | 计划中（等 T1） | `scrollread-t2` | | |

审阅基线：`2272275`（派发前的 HEAD）。

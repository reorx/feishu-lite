---
created: 2026-12-03
tags:
  - email
  - messages
  - ui
  - plan
---

# Email 全部标为已读与双模块侧栏体验统一

## PRD

### 背景

- 用户在 Email 标签页积累大量未读邮件时，只能逐封点开标记已读，缺少一键清空未读的能力。
- Messages 与 Email 两个标签页在界面细节上存在不一致：Messages 侧栏头部使用文字按钮「管理」，Email 使用纯图标按钮（刷新 + 齿轮）；Email 正常在线时状态区占两行（「邮箱已连接」+「邮箱地址 · 同步于时间」），而 Messages 为单行，切换标签页时分界线高度会跳动；系统通知权限被关闭时的底部引导提示条仅在 Messages 出现，Email 缺失。
- 两个标签页的侧栏列表在选中条目时存在明显的视觉瑕疵：左右边距过大导致列表内容缩在头部标题内侧，第一条选中项的高亮背景紧贴顶部分界线；在 Messages 选中会话后，因输入焦点自动移至右侧输入框，选中项背景会瞬间由蓝变浅灰，每次点击都会闪烁。

### 目标

- 为 Email 提供可靠、防误触、同步到服务端的「全部标为已读」功能。
- 统一 Messages 与 Email 的侧栏头部操作形式、状态行密度与系统通知权限提示条。
- 优化双模块列表的边距与选中高亮行为，消除首项贴顶与点击后“先蓝后灰”的闪烁。

### 功能与交互

#### 1. Email「全部标为已读」

- **入口**：
  - Email 侧栏头部右上角 `•••` 更多菜单中的「全部标为已读…」。
  - 系统顶部「显示」菜单中（「刷新」下方）的「全部标为已读…」，不设快捷键；仅当前处于 Email 标签页且满足可用条件时启用。
- **可用与禁用条件**：
  - 仅当邮箱已配置、处于在线状态、未读数大于 0 且当前没有正在进行的同步/邮箱操作时可用。
  - 未读数为 0、未配置、离线、认证失败、连接中、刷新中或批量已读执行中时，入口保持可见但禁用。
- **二次确认与防误伤范围**：
  - 点击入口后一律弹出确认对话框：
    - 标题：「将所有未读邮件标记为已读？」
    - 说明：当未读数明确且未过期时显示「将把收件箱中的 N 封未读邮件在服务端一并标记为已读，此操作无法撤销。」；未读数不确定时显示「将把收件箱中的所有未读邮件在服务端一并标记为已读，此操作无法撤销。」
    - 按钮：「全部标为已读」与「取消」。
  - 作用范围为整个收件箱服务端在发起本次操作时已同步到的全部未读邮件（含未翻页加载的更早未读邮件），不会误把确认框停留期间刚到达的新邮件标为已读。
  - 若确认框打开期间邮箱账号变化、移除或连接重置，自动关闭确认框且不执行。
- **执行反馈、成功与异常**：
  - 执行中：禁止重复提交和并发刷新，在侧栏状态行给出进行中提示（如「正在标记已读…」）。
  - 成功：收件箱列表中对应邮件的未读圆点清除，顶部 Email 未读角标与 Dock 角标按服务端最新未读数更新（无新邮件到达时归零），相关已投递系统通知与待提醒批次同步清理；若当前打开的邮件原本存在单封已读同步失败提示且现已变为已读，同步清除该提示。
  - 失败（只读邮箱、网络中断、请求超时、服务端未持久化已读等）：不假装清零，对账并保留真实未读数，在侧栏状态区明确显示安全可读的错误提示，允许稍后重试。

#### 2. Messages 与 Email 侧栏头部及通知提示统一

- **头部操作统一为紧凑图标 + `•••` 更多菜单**：
  - Messages 非管理态右侧显示 `•••` 菜单按钮，展开包含：「管理会话」（会话列表为空时禁用）、分隔线、「退出登录…」（未登录时禁用，触发与菜单栏一致的退出确认）。进入管理模式后，头部保持现有的「全选」/「取消全选」和「完成」按钮不变。「隐藏的会话」子页面下保持同样的 `•••` 入口以进入批量取消隐藏。
  - Email 右侧显示「刷新」图标按钮 + `•••` 菜单按钮；`•••` 展开包含：「全部标为已读…」、分隔线、「邮箱配置…」。点开配置页及返回阅读器的行为保持不变。
- **Email 正常在线状态精简为单行**：
  - 当邮箱正常在线、无凭证问题、无未保存密码且未读数未过期时，去掉多余的「邮箱已连接」和「同步于」字样，仅显示绿点 + `<邮箱地址> · <时间>`（例如 `● name@company.com · 16:42`；尚未有同步时间时仅显示 `● <邮箱地址>`），超长地址中间省略以保持单行，与 Messages 的 `● <用户名> · 在线` 视觉高度对齐。
  - 非正常状态（未配置、连接中、离线、缺少密码、密码失效、密码未安全保存、存在操作错误）仍完整保留原有状态描述、次要信息、红色报错和「检查配置」入口。
- **系统通知权限提示条双模块共用**：
  - 当系统通知权限被拒绝时，侧栏底部的「通知未开启…」警告条与「去开启」按钮在 Messages 和 Email 两个标签页均显示。

#### 3. 列表边距与恒定蓝色选中态（Messages 与 Email 共用规范）

- **边距与首项呼吸感**：收窄列表项过宽的左右留白，让内容边缘与上方侧栏头部自然对齐；在列表顶部与分界线之间留出清晰间距，首条选中项的高亮圆角不再紧贴分界线。
- **消除失焦变灰闪烁**：无论焦点是在侧栏列表、聊天输入框、邮件正文，还是窗口切换到后台，当前选中的会话或邮件行始终保持统一的蓝色（系统强调色）圆角高亮背景，不再出现点击后“先变蓝再变浅灰”的闪烁；Messages 切换会话后仍保留自动聚焦输入框的便捷打字体验。
- **高亮态对比度适配**：在蓝色高亮背景上，主标题/发件人转为白色，时间、摘要预览、附件图标和免打扰图标转为高可读性的半透明白色；Email 选中且未读时，左侧未读圆点由蓝反白；Messages 选中态的免打扰灰色未读角标调整为半透明白底白字以保证对比度。深色与浅色模式下均清晰可读。
- **管理模式一致性**：Messages 进入多选管理模式后，列表保持相同的左右与顶部边距，不发生跳动。

### 不做的事

- 不做单封或批量「标为未读」，不做全部标为已读的「撤销」。
- 不支持除收件箱以外其他邮箱文件夹的读取或批量已读。
- 不引入离线已读待写队列。
- 不为「全部标为已读…」设置键盘快捷键。
- 不改动聊天「滚到最新才算已读」逻辑，不改动消息详情与邮件正文渲染机制。

### 验收标准

- [ ] Email 侧栏头部 `•••` 菜单和系统「显示」菜单均可触发「全部标为已读…」，且无快捷键；未读为 0、离线、未配置、认证失败或执行中时两处入口均禁用。
- [ ] 点击「全部标为已读…」一律弹出确认框并准确说明数量与不可撤销性；确认后整个收件箱（包括未翻页加载的更早未读邮件）在服务端标为已读，列表未读点、顶部未读数、Dock 角标及对应系统通知/待提醒同步清空。
- [x] 确认框打开期间新到达的未读邮件不会被本次操作误标为已读，执行结束后未读数准确反映剩余新邮件。
- [x] 邮箱只读或执行中途断网/超时时，不假装清零，显示明确错误并保持真实未读计数。
- [ ] Messages 侧栏头部不再出现文字按钮「管理」，改为 `•••` 菜单（含「管理会话」与「退出登录…」），进入管理模式后仍显示「全选」/「完成」；Email 侧栏头部为 `↻` + `•••` 菜单（含「全部标为已读…」与「邮箱配置…」），240pt 最小侧栏宽下不拥挤截断。
- [x] Email 正常在线时侧栏状态为单行 `● <邮箱地址> · <时间>`，切回 Messages 时分界线高度基本一致；离线/出错/缺密码时仍保留完整排障信息与「检查配置」入口。
- [x] 系统通知权限被拒绝时，Email 与 Messages 侧栏底部均显示通知开启提示条。
- [ ] Messages 与 Email 列表第一条选中后与顶部分界线有清晰留白，左右边距紧凑自然；在 Messages 点击任意会话后高亮保持恒定蓝色，无蓝→灰闪烁且右侧输入框仍可直接打字；在 Email 点击正文区域或切后台后高亮同样保持蓝色，且选中未读邮件的左侧圆点反白清晰可见（深浅色均通过）。
- [ ] 切换模块或切换隐藏会话列表时，Messages 与 Email 的列表滚动位置恢复功能继续正常工作。

## Tech Design

### 现状

- **后端邮件已读链路**：
  - `backend/src/feishu_lite/mail/api.py` 目前仅有单封已读接口 `POST /mail/messages/{message_id}/read`。
  - `backend/src/feishu_lite/mail/service.py` 的 `MailService.read()` 在 `self.read_lock` 下串行执行；`ImapAdapter`（`backend/src/feishu_lite/mail/imap.py`）目前仅提供单 UID 的 `mark_seen()`。
  - `backend/src/feishu_lite/mail/store.py` 维护整箱 `unseen` 表以及 `folders.sync_next` / `notify_next` / `notification_batches`；`store.replace_unseen()` 会同步更新缓存摘要的 `unread` 与 `flags`、删除 `notification_items`，并清理已空的待提醒批次。`mail/types.py` 的 `MailStatus` 目前不包含 `sync_next`。
  - `backend/src/feishu_lite/mock.py`（`MockImap`）与 `backend/tests/mail/fake_imap.py`（`FakeImap`）实现 IMAP 适配器契约；`backend/tests/mail/imap_server.py:126` 在处理 `UID STORE` 时目前只按单个整型解析 UID。
- **Mac Core 与状态层**：
  - `mac/FeishuLiteCore/Sources/FeishuLiteCore/MailModels.swift` 镜像 `MailStatus` 与 `MailReadResult`。
  - `mac/FeishuLite/Services/BackendClient+Mail.swift` 提供 typed HTTP 请求封装。
  - `mac/FeishuLite/Model/MailState.swift` 与 `MailState+Reader.swift` 管理 `Operation`（`testing`、`saving`、`removing`、`syncing`）、`applyReadIDs(_:)` 及 `onReadIDs` → `MailNotificationCoordinator.invalidate(ids:account:)`。
- **Mac 界面与测试**：
  - `mac/FeishuLite/UI/ChatListView.swift`：在 `SidebarHeader` 中使用文字 `Button("管理")`，列表使用 `List(chats, selection: $messages.selectedChatID)`（macOS 侧栏 `.sourceList` 样式自带约 20pt 左右缩进、顶部仅 0–1pt 间隙，且由 AppKit 按第一响应者状态切换蓝/灰选中色）。`mac/FeishuLite/UI/ComposerView.swift:96-98` 会在打开会话时异步将 `NSTextView` 设为 first responder，导致侧栏列表失焦，引发蓝→灰闪烁。
  - `mac/FeishuLite/UI/MailInboxList.swift`：在 `SidebarHeader` 中使用 `arrow.clockwise` + `gearshape` 图标按钮，列表同样使用 `List(selection:)`，存在相同的缩进、贴顶与失焦变灰问题。
  - `mac/FeishuLite/UI/EmailWorkspace.swift`：`MailState.sidebarStatus(now:)` 在在线状态返回两行（「邮箱已连接」+「地址 · 同步于时间」），且侧栏缺少 `NotificationPermissionBar`（目前作为 `private` 视图定义在 `MainView.swift` 中）。
  - `mac/FeishuLite/App/FeishuLiteApp.swift`：`ModuleCommands` 在「显示」菜单提供模块切换与 `刷新`（`⌘R`）。
  - `mac/Tests/FeishuLiteStateTests/ScrollAnchorTests.swift` 通过查找 `NSScrollView` 与 `VisibleScrollRows` preference key 验证两个模块的列表滚动位置恢复；`MailNoticeLayoutTests.swift` 通过查找侧栏 `NSScrollView` 校验布局几何；`ShellLayoutTests.swift` 验证 800×460 最小窗口下分栏不溢出。

### 方案

- **批量已读范围控制（核心决策）**：
  - 在 `MailStatus` 中新增可选字段 `sync_next`，App 在用户点击「全部标为已读…」弹出确认框时快照 `(mailAccountID, uidvalidity, beforeUID: status.syncNext, unreadCount, unreadStale)`，用户确认后调用 `POST /mail/messages/read-all`。
  - 后端在 `self.read_lock` 下查询服务端整箱 `UNSEEN`，仅筛选 `uid < before_uid`（若请求省略 `before_uid` 则默认当前 `state.sync_next`），按每批最多 100 UID 调用 `ImapAdapter.mark_seen_batch` 执行 `UID STORE +FLAGS.SILENT (\Seen)`，全部批次完成后再查询一次整箱 `UNSEEN` 对账并写入 `store.replace_unseen`、递增 `unseen_revision`，发射 `mail.updated(read_ids=...)` 与 `mail.status`。
  - *决策理由与备选*：不直接标记执行瞬间服务端所有 `UNSEEN`，是因为确认框停留期间若正好到达新邮件，全量清零会误把用户还没看到的新邮件标为已读；借助 `sync_next` 上界既覆盖未分页缓存的历史未读，又严格保护新到达邮件。按 100 UID 分批复用现有 `chunks(..., 100)` 与 `ImapAdapter._uids` 上限约束，避免单条 IMAP 命令过长；末尾整箱 `UNSEEN` 对账同时承担持久化校验（若有目标 UID 仍在 `UNSEEN` 中，先落盘已观测快照再抛 `seen_not_persisted`）和未读计数刷新。
- **列表边距与恒定蓝色选中态（核心决策）**：
  - 将 `ChatListView` 与 `MailInboxList` 中的 `List(..., selection:)` 替换为 `ScrollView` + `LazyVStack(spacing: 2)` + 共用 `SidebarSelectableRow`（`Button` + `.buttonStyle(.plain)` + 恒定 `Color.accentColor` 圆角背景）。
  - *决策理由与备选*：macOS 侧栏 `List` 由 AppKit `NSTableView`（`.sourceList`）渲染，无法干净消除左右强制 inset，且 `NSTableRowView` 会持续根据 first responder 状态重绘蓝/灰高亮；改用 `ScrollView + LazyVStack` 后，外边距、顶距、圆角与恒定蓝色高亮全部由 SwiftUI 精确控制，同时仍保留底层 `NSScrollView` 与 `ScrollViewReader` + `VisibleScrollRows` 滚动位置恢复机制，且透明背景可自然透出侧栏毛玻璃效果。
  - *性能与稳定性说明*：会话列表上限 100 行且单行固定高度，邮件列表按 100/50 增量分页、仅底部追加、行内无图片/WebView，不会触发 `ConversationView` 中顶部前插可变高度消息行导致 `LazyVStack` 布局不收敛的缺陷（`ConversationView` 保持普通 `VStack` 不变）。
- **双模块头部与提示条统一**：
  - 将 `NotificationPermissionBar` 抽离到 `ShellComponents.swift` 供 `MainView` 与 `EmailWorkspace` 共用；双侧头部统一采用原生小号 `Menu`（`Image(systemName: "ellipsis")` + `.menuIndicator(.hidden)`）与 `↻` 图标保持一致外观；`SidebarStatus` 增加 `singleLine: Bool = false`，供 Email 正常在线单行 `● <address> · <time>` 使用 `.lineLimit(1).truncationMode(.middle)` 并附 `.help(status.text)` 完整提示。

### 数据变动

- **SQLite schema**：无变更（复用现有 `folders.sync_next`、`unseen`、`summaries`、`notification_batches`、`notification_items`）。
- **Wire 模型新增与扩展（前向兼容）**：
  - `MailStatus`（`backend/src/feishu_lite/mail/types.py` 与 `mac/FeishuLiteCore/Sources/FeishuLiteCore/MailModels.swift`）：新增可选字段 `sync_next: UIDNext | None = None` / `syncNext: Int? = nil`，旧 JSON 缺省时为 `None` / `nil`，不影响既有测试与 fixture。
  - `MailReadAllRequest`（`backend/src/feishu_lite/mail/types.py`）：包含 `mail_account_id: Identifier`、`folder: Identifier = 'INBOX'`、`uidvalidity: UID`、`before_uid: UIDNext | None = None`。
  - 批量已读响应直接复用 `MailReadResult(read_ids: list[str])`。

### 逻辑变动

#### Backend

- `backend/src/feishu_lite/mail/types.py`：
  - `MailStatus` 增加 `sync_next: UIDNext | None = None`。
  - 新增 `MailReadAllRequest`。
- `backend/src/feishu_lite/mail/imap.py`：
  - `ImapAdapter` 新增 `async def mark_seen_batch(self, uidvalidity, uids, *, folder='INBOX')` 与 `_mark_seen_batch`：校验 INBOX、`selected.uidvalidity == uidvalidity`、非只读且支持 `\\Seen`/`\\*`、经 `_uids(uids)` 校验最多 100 个 UID；非空时执行 `self.client.add_flags(ids, ['\\Seen'], silent=True)`，队列优先级 `priority=0`。
- `backend/src/feishu_lite/mail/service.py`：
  - `status()` 返回时填充 `sync_next=state.sync_next if state else None`。
  - 新增 `async def read_all(self, account_id: str, uidvalidity: int, *, folder: str = 'INBOX', before_uid: int | None = None) -> list[str]`：在 `self.read_lock` 下校验 account、`folder == 'INBOX'`、`sync_state` 与 `uidvalidity` 匹配、在线状态；查询 `io.unseen()`，取 `bound = before_uid if before_uid is not None else state.sync_next`，筛选 `targets = [uid for uid in unseen if uid < bound]`；无目标时仍用当前 `unseen` 对账 `store.replace_unseen`（必要时发 `mail.updated`/`mail.status`）并返回 `[]`；有目标时按 `chunks(targets, 100)` 依次调用 `self._value(io, await io.mark_seen_batch(uidvalidity, group), epoch, uidvalidity)`，随后再查一次 `io.unseen()` 并调用 `self.store.replace_unseen`、递增 `self.unseen_revision`，发射 `mail.updated(read_ids=ids)` 与 `self._emit_status()`；若 `set(targets) & after_unseen` 非空，抛出 `MailError('seen_not_persisted')`；否则返回 `ids`。
- `backend/src/feishu_lite/mail/api.py`：
  - 在 `/messages/{message_id}` 路由之前注册 `@router.post('/messages/read-all')`，接收 `MailReadAllRequest`，调用 `request.app.state.mail.read_all(...)` 并返回 `MailReadResult(read_ids=...)`。
- `backend/src/feishu_lite/mock.py`：
  - `MockImap` 新增 `async def mark_seen_batch(self, uidvalidity, uids, *, folder='INBOX')`，校验 INBOX 与 `uidvalidity == 1`，批量从 `self.box.unread` 移除对应 UID。
- 测试桩同步更新：
  - `backend/tests/mail/fake_imap.py`：`FakeImap` 新增 `mark_seen_batch`。
  - `backend/tests/mail/imap_server.py`：`UID STORE` 解析支持逗号列表与 `a:b` 区间形式的 UID 集合。

#### Mac Core

- `mac/FeishuLiteCore/Sources/FeishuLiteCore/MailModels.swift`：
  - `MailStatus` 新增 `public var syncNext: Int?`（初始化参数默认 `nil`，`CodingKeys` 增加 `case syncNext = "sync_next"`）。

#### Mac App Model & Services

- `mac/FeishuLite/Services/BackendClient+Mail.swift`：
  - 新增 `func readAllMail(accountID: String, uidvalidity: Int, folder: String = "INBOX", beforeUID: Int? = nil) async throws -> MailReadResult` 及私有编码体 `MailReadAllBody`。
- `mac/FeishuLite/Model/MailState.swift`：
  - `Operation` 新增 `case markingAllRead`。
  - 新增 `struct MailMarkAllReadTarget: Equatable { let accountID: String; let uidvalidity: Int; let beforeUID: Int?; let unreadCount: Int; let unreadStale: Bool }`。
  - 新增 `@MainActor` 状态与方法：`var pendingMarkAllRead: MailMarkAllReadTarget?`、`var canMarkAllRead: Bool`（`canSubmit && !isRefreshingReader && status?.state == .online && (status?.unreadCount ?? 0) > 0 && status?.mailAccountID != nil && status?.uidvalidity != nil`）、`func requestMarkAllRead()`、`func cancelMarkAllRead()`、`func confirmMarkAllRead() async`。
  - 在 `backendChanged(ready:)` 以及 `apply(_:)` 中账号或 `uidvalidity` 发生变化、或状态脱离 `.online` 时自动清除 `pendingMarkAllRead = nil`。
  - `confirmMarkAllRead()` 使用快照并校验当前账号/uidvalidity 与 `begin(.markingAllRead)`，请求 `client.readAllMail(...)`：成功后调用 `applyReadIDs(result.readIDs)`，若当前打开邮件已变为已读则清除 `readError = nil`，再调 `await refreshStatus()`；失败时记录 `errorMessage = safeMessage(error)`，若非 `mailbox_readonly` 则调 `await refreshStatus()` 对账最新服务端未读数。
- `mac/FeishuLite/UI/EmailWorkspace.swift`：
  - `MailState.sidebarStatus(now:)`: 当 `capability == .supported` 且 `status?.state == .online && credentialIssue == nil && !hasUnsavedCredential && status?.unreadStale == false` 时：
    - 若 `operation == .markingAllRead`：单行显示 `"正在标记已读…"`（或 `"<address> · 正在标记已读…"`）。
    - 否则：`detail` 置 `nil`，`singleLine = true`，`text` 为 `"<address> · \(ChatTimeFormat.messageLabel(time, now: now))"`（无 `lastSyncAt` 时为 `"<address>"`），保留 `error: showsConfigurationForm ? nil : errorMessage`。
    - 其余异常/离线/未保存凭证/过期状态保持原多行展示与「检查配置」按钮。
  - `EmailWorkspace` 增加 `notifications: NotificationService` 参数（`RootView` 传入 `appState.notifications`，同步更新 `ShellLayoutTests` 与 `MailNoticeLayoutTests`），在侧栏外挂 `.safeAreaInset(edge: .bottom, spacing: 0) { NotificationPermissionBar(notifications: notificationService) }`。
  - 在 `EmailWorkspace` 上挂载驱动 `mail.pendingMarkAllRead` 的 `.confirmationDialog("将所有未读邮件标记为已读？", ...)`，确认后调用 `Task { await mail.confirmMarkAllRead() }`，取消或关闭时调用 `mail.cancelMarkAllRead()`。

#### Mac App UI

- `mac/FeishuLite/UI/ShellComponents.swift`：
  - `SidebarStatus` 增加 `var singleLine = false`；`SidebarStatusRow` 在 `singleLine` 时设置 `.lineLimit(1)`、`.truncationMode(.middle)` 并添加 `.help(status.text)`。
  - 将 `NotificationPermissionBar` 从 `MainView.swift` 移入 `ShellComponents.swift`（internal 可见性）。
  - 新增 `SidebarListStyle` 常量（外边距 `horizontal = 6`, `top = 6`, `bottom = 8`，`rowSpacing = 2`，行内边距 `horizontal = 8`, `vertical = 6`，`cornerRadius = 8`）以及共用组件 `SidebarSelectableRow`（`Button` + `.buttonStyle(.plain)` + 选中时 `Color.accentColor` 圆角背景，未选中透明）。
- `mac/FeishuLite/UI/MainView.swift`：移除重复的 `private struct NotificationPermissionBar`，复用 `ShellComponents` 中的共用组件。
- `mac/FeishuLite/UI/ChatListView.swift`：
  - 非管理态头部右侧将 `Button("管理")` 替换为 `Menu`（标签 `Image(systemName: "ellipsis")`，`.menuIndicator(.hidden)`，`.help("更多操作")`，`.accessibilityLabel("更多操作")`），菜单项：「管理会话」（`chats.isEmpty` 时禁用）、`Divider()`、「退出登录…」（`!messages.isLoggedIn` 时禁用，点击设置 `messages.isConfirmingLogout = true`）。管理态仍保留「全选」/「取消全选」和「完成」。
  - 将 `List` 替换为 `ScrollView` + `LazyVStack(spacing: SidebarListStyle.rowSpacing)`，外层使用 `.padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 8)`；普通态用 `SidebarSelectableRow(isSelected: messages.selectedChatID == chat.id)`（点击设置 `messages.selectedChatID = chat.id`），管理态用对齐相同内边距的 `ManagedChatRow`。保留 `.coordinateSpace(name: "chat-list")` 与 `.trackScrollRow`。
  - `ChatRowView` 接收 `isSelected: Bool`，选中态下名称/时间/摘要/免打扰图标反白；`UnreadBadge` 增加 `onAccent: Bool = false`（在选中行且免打扰时采用 `.white.opacity(0.28)` 底色与白色数字）。
- `mac/FeishuLite/UI/MailInboxList.swift`：
  - 头部右侧保留 `arrow.clockwise` 刷新按钮，将 `gearshape` 替换为 `Menu`（标签 `Image(systemName: "ellipsis")`，`.menuIndicator(.hidden)`，`.help("更多操作")`，`.accessibilityLabel("更多操作")`），菜单项：「全部标为已读…」（`!mail.canMarkAllRead` 时禁用）、`Divider()`、「邮箱配置…」。
  - 将 `List(selection:)` 替换为 `ScrollView` + `LazyVStack(spacing: SidebarListStyle.rowSpacing)` + `SidebarSelectableRow(isSelected: mail.selectedMessageID == row.id)`，外层加 `.padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 8)`；点击行时关闭配置页（如有需要）并调用 `Task { await mail.selectMessage(row.id) }`。保留 `.coordinateSpace(name: "mail-list")`、`trackScrollRow` 与底部 `pagingRow`。
  - `MailSummaryRow` 接收 `isSelected: Bool`，选中态下未读圆点反白为 `.white`，发件人、主题、时间、附件图标适配高对比度白色/半透明白。
- `mac/FeishuLite/App/FeishuLiteApp.swift`：
  - `ModuleCommands` 在「刷新」下方新增 `Button("全部标为已读…") { appState.mail.requestMarkAllRead() }`，不绑定快捷键，`.disabled(appState.status == nil || appState.activeModule != .email || !appState.mail.canMarkAllRead)`。

#### 文档同步

- 更新 `kb/docs/module-shell.md` 与 `kb/docs/email-foundation.md`（如有新增用户可见能力说明，同步精简更新 `README.md`）。

### 实施步骤

- [x] **后端 BDD 测试先行**：在 `backend/tests/mail/` 与 `backend/tests/test_mock.py` 补充 `mark_seen_batch`、`read_all`（含 >100 封分批、未缓存历史未读、`before_uid` 保护确认期间新信、只读邮箱、部分未持久化 `seen_not_persisted`、离线/失效 uidvalidity、pending 通知批次清空）与 `POST /mail/messages/read-all` 路由测试，并在 `backend/tests/mail/imap_server.py` 支持多 UID `UID STORE`。
- [x] **后端实现与验证**：完成 `mail/types.py`、`mail/imap.py`、`mail/service.py`、`mail/api.py`、`mock.py`，跑通 `cd backend && uv run pytest`。
- [x] **Mac Core & State BDD 测试先行**：更新 `MailDecodingTests`（覆盖 `sync_next` 存在与缺失的前向兼容解码），在 `MailReaderTests` / `MailIntegrationTests` 新增 `canMarkAllRead`、`requestMarkAllRead` 快照与失效清空、`confirmMarkAllRead` 成功/通知清理/只读与网络失败恢复，以及 `sidebarStatus(now:)` 在线单行与异常多行测试。
- [x] **Mac Core & State 实现**：更新 `MailModels.swift`、`BackendClient+Mail.swift`、`MailState.swift` 与 `EmailWorkspace.swift` 中的 `sidebarStatus(now:)`，跑通相关 Swift 测试。
- [x] **Mac UI 重构与布局测试**：更新 `ShellComponents.swift`、`MainView.swift`、`EmailWorkspace.swift`、`ChatListView.swift`、`MailInboxList.swift`、`FeishuLiteApp.swift`；同步调整并运行 `ShellLayoutTests`、`MailNoticeLayoutTests`、`ScrollAnchorTests`（验证 `ScrollView + LazyVStack` 滚动位置恢复与 800×460 分栏适应性）。
- [x] **全量测试与构建**：执行 `cd backend && uv run pytest`、`cd mac && make test && make build`。
- [ ] **模拟模式视觉与交互验收**：使用 `mock-data/showcase` 启动隔离模拟实例（不抢焦点、不碰真实实例），深浅色各截取 Messages 选中态（确认无蓝→灰闪烁、首项留白、左右对齐）、Email 选中态（确认单行状态、未读圆点反白）、双模块 `•••` 菜单、全部标为已读确认框与执行后角标/列表清零截图，归档至 `./tmp/2026-12-03-email-mark-all-read-and-ui/screenshots/` 并关闭测试进程。
  - [x] 深浅色的后台选中态、首项留白、头部对齐、单行状态、反白未读点。调用隔离模拟后端后，两种模式均清除 6 个未读点和 Email 角标。已归档截图并清理两批进程。
  - [ ] 后台自动化会拦截原生菜单和确认框，分栏分隔条也不接受后台写值。菜单展开、确认框点击、240pt 侧栏和前台焦点切换待复验。
- [x] **文档与提交**：勾选本计划实施步骤，更新 `kb/docs/module-shell.md`、`kb/docs/email-foundation.md`（及必要时的 `README.md`），撰写 session 总结（`kb/sessions/`）并将代码与文档一起提交到当前分支。

本轮自动化结果、模拟截图索引及剩余验收步骤见[验收记录](../sessions/2026-12-03-email-mark-all-read-and-ui.md)。

### 测试与验证

| PRD 验收条目 | 自动化测试 / 验证方式 | 实机 / 模拟验收 |
|---|---|---|
| Email `•••` 与系统菜单入口、无快捷键、各禁用态 | `MailReaderTests` 校验 `canMarkAllRead` 状态组合 | 模拟模式截 `•••` 菜单与系统菜单状态 |
| 二次确认、整箱范围、清角标/通知/待提醒 | `backend/tests/mail/`（含 >100 UID 与未缓存历史）+ `MailReaderTests` / `MailIntegrationTests` | 模拟模式点击「全部标为已读…」确认后验证列表与角标清零 |
| 确认框停留期间新到达邮件不被误标 | `backend/tests/mail/test_service.py`（`before_uid` 边界）+ `MailReaderTests` | — |
| 只读/断网/超时失败保留真实未读并报错 | `backend/tests/mail/`（readonly、`seen_not_persisted`、disconnect）+ `MailReaderTests` | — |
| 双模块侧栏头部 `•••` 统一与 240pt 适配 | `ShellLayoutTests` | 模拟模式深浅色最小宽度窗口截图 |
| Email 正常在线单行与异常多行保留 | `MailReaderTests` 测 `sidebarStatus(now:)` | 模拟模式对比 Messages / Email 头部高度 |
| 拒绝通知权限时双模块底部提示条 | `ShellLayoutTests` / `MailNoticeLayoutTests` | — |
| 列表首项留白、窄边距、恒定蓝色高亮与反白对比 | `ShellLayoutTests` + `ScrollAnchorTests` | 模拟模式深浅色点击会话/邮件截图及闪烁复查 |
| 列表滚动位置恢复回归 | `ScrollAnchorTests`（`chatListRestoresAfterModuleSwitch`、`mailListRestoresAfterModuleSwitch`） | — |

- **真实 IMAP 留待验证项**（需用户用真实飞书邮箱观察）：对大量真实未读邮件执行 `UID STORE` 的耗时是否接近 30 秒超时，以及跨端（飞书网页版/移动端）已读状态即时同步。

### 风险与待定

- 大量未读邮件（数千封）在真实飞书 IMAP 上按 100 UID 分批执行可能接近 30 秒 HTTP 超时；上线后需在真实邮箱观察延迟，必要时扩大批次大小或单路由放宽超时。
- 用 `ScrollView + LazyVStack` 替代 `List(selection:)` 后，列表不再自带原生 AppKit 方向键 ↑/↓ 切行（Messages 原本焦点在输入框也不支持）；如果后续需要 Email 支持方向键切邮件，可单独补充 `.onKeyPress` 支持。
- `MailNoticeLayoutTests.swift` 通过查找侧栏 `NSScrollView` 计算几何高度，替换 `List` 为 `ScrollView` 后须实跑确认断言依然成立。
- 去掉 `List` 的 `.sourceList` 样式后顶部不再有系统隐式留白，实机截图时须同时核对深浅色模式下顶部 6pt 留白和左右 `6 + 8` pt 边距的视觉效果，按需微调 1–2pt。

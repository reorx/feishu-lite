---
created: 2026-10-23
tags: [messages, unread, testing]
---

# T3：切回会话恢复落点与邮件测试复核

## 概要

按协调记录 `f0368cb` 执行，在 T1/T1r 产品基线 `5808dc2` 上修复 T2 第 9 项。最近 8 个会话的消息和翻页进度保存在内存，返回时补拉最新页再恢复列表。历史落点和底部落点两项模拟复验均通过；最终两遍全套测试均为 Core 104、State/UI 141 项通过，后端 330 项通过，独立构建成功。邮件目标测试单独重复 20 次全部通过，最终两遍全套中也未失败；没有修改邮件代码或测试。

截图、AX、合成场景、驱动、完整测试输出和构建产物均在 **`tmp/2026-10-23-scroll-read/t3/`**；下文证据路径均相对此目录。

## 修改的文件与实现决定

- `mac/FeishuLite/Model/MessagesState.swift`：保存含当前会话在内最近使用的 8 个 `Conversation`，选择时更新使用顺序，超限淘汰最久未访问项。保留对象中的消息、游标、首页状态；登出或用户 id 改变时清空缓存。未选择的会话不接收实时消息合并，回来仍调用 `loadLatest`。
- 同一文件：保留缓存时以对象内的草稿为准，不用旧 `drafts` 覆盖它；切走和淘汰时保存最新草稿，重建被淘汰的会话才从 `drafts` 取值。因此缓存期间发送失败恢复的草稿也能留下。每次切换清掉经过位置和跟随底部状态，旧完成回调还须通过选择世代检查。
- `mac/FeishuLite/UI/ConversationView.swift`：缓存返回的补拉完成之前显示加载指示，随后创建消息列表，使用合并后的行恢复原锚点。这样底部不会先显示旧最新行并清未读，也不用等 750ms 兜底后才发现新消息还在下面。补拉失败时请求结束，仍可显示已有缓存；没有改已读阈值、按钮、翻页大小或普通 VStack。
- `mac/FeishuLite/Model/Conversation.swift`：并发 `loadLatest` 调用等待同一请求完成，避免快速 A→B→A 时第二次调用直接返回、提前恢复旧内容。用 continuation 等待原调用，保留原首次加载的执行顺序；请求结束时统一唤醒等待者。
- `mac/Tests/FeishuLiteStateTests/ConversationCacheTests.swift`：新增 4 项测试，其中两个参数化测试各有两组输入。真实视图测试使用 NSHostingView/NSWindow、真实滚动几何和 URLProtocol 合成请求，不注入假几何，也不打开屏幕窗口。
- `kb/docs/module-shell.md`：补充缓存数量、淘汰、账号隔离、补拉期间的加载指示和锚点回退边界。

**自己作的取舍**：缓存返回时等补拉完成再展示列表，优先避免旧底部产生已读证据。代价是每次跨会话返回都有一次本机请求的加载时间，缓存并非立即展示。没有改成“先显示缓存再异步修正位置”，因为那会把尚未补齐的末尾误当最新。对协调决定无异议。

**已接受的边界**：超过 8 个会话后，被淘汰会话仅重拉最新页，旧历史锚点可能不在其中；离开期间消息超过一页、最新页与缓存不连续时，现有 `mergeLatestPage` 会丢弃旧区间，此时也允许退回底部。这两种情况未承诺恢复历史落点。8 个是会话数上限，不是每个会话消息量上限；没有扩展到既有历史内存问题。

## 测试先行与错误记录

首败原始输出：`tests-red.log`，执行 `make -C mac test`，产品代码尚未修改，实际断言失败共 12 处：

- `cacheRetainsEightByRecencyAndDraftsSurviveEviction`：返回对象不是原对象、历史首行从 31 退到最新页、缓存对象中恢复的草稿没有保留，共 6 处。
- `returningRestoresHistoryOrMergedBottomWithoutUsingOldEvidence(bottom:)`：历史分支落点改变、锚点改变、未读清零、经过位置到最新；两分支的对象复用断言失败，共 6 处。没有把编译错误或超时当作首败。

实现中的一次回归也保留：`tests-green-first.log`、`mac-tests-1.log`、`mac-tests-2.log`。第一版用额外 Task 合并最新页请求，改变了首次 `hasLoaded` 发布到选择回调之间的调度顺序，既有 `unreadWaitsForViewportAndBottomPushDoesNotFlash` 出现重复已读清理及等待超时。改用等待原调用的 continuation 后，`cache-tests-final.log` 中新增 4 项和该既有测试共 5 项通过，最终两遍全套均通过。没有修改既有测试的断言。

最终新增测试覆盖：

1. 最近 8 个按访问顺序保留；重新访问 A 后它不被淘汰，较早的 c1 被淘汰；草稿跨复用、缓存内修改和淘汰后重建保留。
2. 登出和换账号两组输入：同 id 会话重新创建，只剩首页，无旧草稿、无旧经过位置。
3. 快速 A→B→A 等待尚未完成的首次请求；登出后旧请求完成不能恢复选中会话或已读证据。
4. 历史/底部两组真实视图输入：A 先翻出第一页之外的历史；切 B 后给 A 增加新消息并故意挂起补拉，让缓存初始布局有机会发生。期间未读保持 1、经过位置 nil；释放后等待约 300ms（短于 750ms 兜底），历史分支恢复原锚点并保持未读，滚到底才清；底部分支直接落在合并后的最新行并清未读。B 未受影响。

工具探查曾尝试读取不存在的 `ModuleStateTests.swift`、`MessagesWorkspace.swift`，实际改用 `ModuleIntegrationTests.swift` 和真实视图入口；没有据此修改项目结构。Swift 构建保留既有 Swift 6 捕获警告，独立 Xcode 构建保留 destination 选择提示；均不是本轮失败结论。未运行 formatter 或 style linter。

## 最终自动验证与邮件复核

| 验证 | 结果 | 证据 |
|---|---|---|
| 新增测试 + 既有不闪测试 | 5 项通过，参数化输入全部通过 | `cache-tests-final.log` |
| 第一次最终 `make -C mac test` | Core 104、State/UI 141，通过 | `mac-tests-final-1.log` |
| 第二次最终 `make -C mac test` | Core 104、State/UI 141，通过 | `mac-tests-final-2.log` |
| 进入 backend 后 `uv run pytest` | 330 passed，53.35 秒 | `backend-tests.log` |
| 独立 Debug 构建 | Build Succeeded | `build-final.log`、`DerivedData/` |
| 邮件目标测试单独重复 | **20/20 通过，0 次失败** | `mail-repeat-1.log` 至 `mail-repeat-20.log` |
| 同邮件测试在最终两遍全套中 | **2/2 通过，0 次失败** | 两份 `mac-tests-final-*.log` |

`verify.sh`、`verify-final.sh` 和 `verification-status.txt` 保留命令、每次退出码。邮件 20 次单跑使用 `swift test --skip-build --filter productionStreamConsumerMaintainsChatOrderDuringHeldMailStatusAndEndsCleanly`；发生在请求合并的最终调度修正之前，最终版本另有两遍全套覆盖。修正前那两遍全套虽有聊天回归，该邮件测试仍通过。

**判断**：没有证据表明 T2 的 `/mail/status <= 2` 失败由这次聊天改动引起，更倾向测试调度/隔离的偶发问题，但本轮没有复现，不能声称已定位或修好。该测试只喂聊天连接状态，未打开会话，因此不走本次缓存、最新页加载或视图恢复路径；邮件的 `requestMailWork` 合并逻辑、共享 `MailHTTP` recorder 均未改。原测试依赖共享静态请求记录及异步 HTTP 回调，完整套件中残留工作/调度差异是可调查方向，**这是推测，不是已证实根因**。按协调要求保留原测试，交协调者决定是否另开稳定性调查。

## 模拟复验

验收前 `agent-inspect-session.sh` 为 35%（准备驱动时为 32%），未开辅助 tab 或委派。场景沿用 T2 的 A 150 条、B 40 条；先读 B 清其初始 2 条未读。每项独立实例，`accept.py` 每次只运行一个场景。

### 历史落点 A→B→A：通过

PID 51193。A 向上真实滚动 600px，注入 1 条消息；切 B，再返回 A。模块未读和会话未读保持 1，按钮为 1；历史消息 120 切走前后 AX y 均为 **481**，位置无变化。随后真实滚轮滚到底，未读归零、按钮消失。

- `09-history`、`09-a-unread`、`09-b`、`09-a-return`、`09-read` 各有 `.png`、`.ax.txt`、`.status.txt`。
- `09-result.json` 保存前后 y 值、通过结论和清理结果；`09-accept.log` 为原始输出。
- 返回截图已目视核对：历史 120 位于顶部，底部是约 137，新消息尚未出现；蓝色浮动按钮与侧栏均显示 1，红绿灯有颜色。

### 底部离开后有新消息，再返回：通过

PID 59221。A 在底部且计数 0；切 B，向 A 注入 1 条；留在 B 时计数 1；切回 A，最新的「T3-12 离开期间的新消息」完整显示，计数 0、按钮消失。

- `12-a-bottom`、`12-b-unread`、`12-a-latest` 各有 `.png`、`.ax.txt`、`.status.txt`。
- `12-result.json`、`12-accept.log` 保存结果和原始输出。
- 最新截图已目视核对：新消息气泡下边缘在视口内，红绿灯有颜色，无未读 badge。

两项的关键 status 都是自身 `front=PID active=true main=true`，没有失焦，没有重试。正常截图仅首次按 PID 激活，之后截图只校验前台，不再次激活掩盖失焦。模拟模式不写真实 Dock、不操作系统通知，本轮以侧栏和状态测试作计数依据。

## 防护与清理

驱动复制 T2 已防护的 `ax.swift`/二进制：每个系统 CGEvent 发送前检查前台 PID，鼠标/滚轮另检查坐标属于自己的窗口；不匹配退出 77。截图前 `wake-screen`，只按自身 PID 找窗口截图。本轮不需要键入文字，也未碰真实 App、飞书、邮箱、钥匙串或业务偏好。

驱动监听**本 T3 会话** JSONL 新增的 `turn_aborted`（50ms 轮询），处理 SIGINT/SIGTERM/SIGHUP，中断走 finally；每项在工具调用中前台执行。`ax quit` 失败回退按记录 PID 发 SIGTERM。中断防护本轮未被真实中断触发，不声称完成端到端中断实测。

两个 App（51193、59221）及其后端（51518、59226）已退出，模拟存储/control.json 已移除，日志归档后从系统临时目录删除；caffeinate 在每项 finally 中 terminate/wait。依据为 `09-cleanup.json`、`12-cleanup.json`、`cleanup-final.json`。未启动浏览器或 iOS 模拟器；`mac-dev-cleanup --only browser --min-age 2 --dry-run` 显示 nothing to clean，见 `resource-check.log`。`evidence-sha256.json` 保存证据摘要，不含构建目录、工具二进制及 Python 缓存。

## 未验证项与交给协调者

1. T3 完成标准已满足，可复核并关闭 T2 第 9 项；本任务不改协调计划或共享 known-issues。
2. 邮件测试本轮 20 次单跑、最终 2 次全套均未复现；不能删除 T2 的失败记录或写成根因已修复。是否单独调查测试生命周期/残留请求由协调者判断。
3. 真实账号、真实 Dock/系统通知、macOS 14、深色重复矩阵未验；T2 已接受的其他未验证项不在本次范围，没有重跑。
4. 新增缓存增加常驻消息对象，按 8 个会话限制，但未做长时间内存压测。缓存补拉期间的加载指示是本轮明确的实现取舍；超页断档/淘汰后回底按协调决定接受。
5. 根 AGENTS.md 仍有“新打开默认底部”的旧表述；协调者可结合本缓存规则更新，执行者遵守共享文件归属未改。README 沿用 T1 的已读说明，本轮仅修复落点，没有新增快捷键或更改已读规则。

## 相关文档

- [协调计划](../plans/2026-10-23-scroll-read-coordination.md) — 范围、完成标准、防护及共同约束。
- [T1 总结](2026-10-23-scroll-read-t1.md) — 已读实现、恢复兜底和模拟注入依据。
- [T2 总结](2026-10-23-scroll-read-t2.md) — 第 9 项复现与邮件测试原始失败。
- [模块外壳](../docs/module-shell.md) — 本轮补充会话缓存和恢复规则。
- [模拟模式](../docs/mock-data.md) — 隔离、截图、注入与清理依据。

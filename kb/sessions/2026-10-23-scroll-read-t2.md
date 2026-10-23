---
created: 2026-10-23
tags: [messages, unread, testing]
---

# T2：滚动已读独立验收

## 概要

对 T1/T1r 产品基线 `5808dc2` 做独立构建和模拟验收，按 `c11a9e6` 的矩阵及 `03cd3d0` 的中断后接续要求执行。**11 项均有结论：5 项通过、1 项失败、5 项无法完整验证。不能整体签收。** 第 9 项切换会话后丢失历史落点，返回 A 跳到底部并清未读；其余未通过项主要是失焦或驱动前提未成立，不据此认定产品缺陷。

只新增本总结；产品代码、自动测试、README、共享 KB/AGENTS 和协调计划均未修改。驱动、合成场景、构建和原始证据留在 `tmp/2026-10-23-scroll-read/t2/`，不入库、不 push。本总结同时是证据说明。

## 证据怎么读

下文路径均相对 **`tmp/2026-10-23-scroll-read/t2/`**。每个截图基名对应 `.png` 和 `.ax.txt` 两份文件；接续轮另有 `.status.txt`，记录目标 PID、前台 PID、active/main 状态。`NN-result.json` 是驱动原始断言结果，**最终判定以本文为准**：未满足前提的断言失败不能当作产品失败，也没有删除或重写原始失败记录。

- `accept.py`、`ax.swift`：最终带防护驱动和工具；`interrupted/accept.py`、`interrupted/accept.log` 保留中断前版本及完整原始输出。
- `scenario/messages.json`、`resumed/scenario/messages.json`：A（room）150 条历史、初始未读 0；B（room-b）40 条历史、初始未读 2。除了第 5 项，先打开 B 清其初始未读，再验 A。联系人 alice；每项新启实例，互不沿用缓存。
- `build.log`：独立 Debug 构建成功，产物在 `t2/DerivedData`，未覆盖日常 App。
- `evidence-sha256.json`：证据文件 SHA-256 清单（不含构建产物、工具二进制、Python 缓存）；`cleanup-final.json` 和各项 cleanup 文件：资源清理读数。
- 操作使用真实滚轮、真实按键/点击及模拟鉴权注入。截图只按自身 PID 查找窗口，先 wake-screen。没有连飞书或邮箱。

## 11 项验收矩阵

| 项 | 最终结论 | 结果、AX 读数及证据 |
|---|---|---|
| 1 关窗后收两条，重开再滚到底 | **通过（保留中断前结论）** | 重开后模块/会话未读 2、按钮 2；真实滚轮到底后均 0、按钮消失。`01-history`、`01-reopened`、`01-read`、`01-result.json`。这轮尚未加入前台 PID 校验，重开截图有失焦外观；接续要求明确保留本项，不把它当作按钮激活外观证据。 |
| 2 后台再激活，点击按钮 | **通过（保留中断前结论）** | 未读维持 2、按钮 2；点击后 0、按钮消失。`02-background`、`02-reactivated`、`02-read`、`02-result.json`。该轮后台阶段没有前台 PID 记录，严格的后台前提证据弱于接续轮；保留已签定的结论并注明此限制。 |
| 3 前台底部连续三条不闪 | **无法验证（失焦）** | 接续 PID 10362 在注入前建立前提时，标题栏点击被防护拒绝（退出 77）；只读失败快照显示 `front=11906 active=false`。没有重试该项。`resumed/03-failure`、`resumed/03-failure.status.txt`、`resumed/03-result.json`。中断前失败的分析见下节，不能据其认定“不闪”通过或产品失败。 |
| 4 前台上方连续收到两条 | **通过** | 模块/会话未读依次 1、2，按钮同步为 1、2；滚到底归零、按钮消失。`resumed/04-history`、`04-one`、`04-two`、`04-read`（后面三个也在 resumed/），`resumed/04-result.json`；各检查点 `front=16583 active=true main=true`。 |
| 5 首次打开未读会话 | **通过** | 打开 B 前模块/会话 B 未读 2，无 A 的按钮；首次打开 B 落在最新 B 历史 039，计数 0，无按钮。`resumed/05-before-first-open`、`resumed/05-first-open-read`、`resumed/05-result.json`。 |
| 6 Email 往返再关窗重开 | **无法完整验证（失焦）** | ⌘2 切 Email、⌘1 回 Messages 后未读仍 1、按钮恢复为 1；随后 ⌘W 被防护拒绝，未做关窗重开阶段。`resumed/06-email`、`06-messages`、`06-failure`、`06-result.json`（均在 resumed/）。不能把前半项通过写成整项通过。 |
| 7 后台可见且在底部收消息 | **无法验证（后台前提未成立）** | 辅助进程启动后目标仍是前台：`pid=40750 front=40750 active=true main=true`。实际未读 0，驱动期望 1 的断言失败；这是前台收到消息的结果，不能当作后台误清。`resumed/07-background`、对应 status、`resumed/07-result.json`。未完成随后激活补判。 |
| 8 高于视口的长消息 | **通过** | 注入 60 行消息。只露顶部约 8 行时模块/会话未读 1、按钮 1：消息 AX 高 990pt，y=909，下边缘 1899，视口 y=478、h=593，底边 1071。真实滚轮滚到末尾（第 60 行可见）后归零、按钮消失。`resumed/08-above`、`08-upper-half`、`08-bottom-read`、`08-result.json`（均在 resumed/）。验证的是顶部部分可见与末尾可见两端，不声称实机测了精确 1pt 阈值。 |
| 9 A→B→A 不误清 | **失败** | A 上方未读 1、按钮 1；B 显示自己的历史，A 未读仍 1；切回 A 跳到最新消息，模块/会话计数变 0、按钮消失。`resumed/09-a-unread`、`09-b`、`09-a-return`、`09-result.json`（均在 resumed/）。截图及 status 显示前台、主窗口条件成立。详见复现步骤。 |
| 10 恢复中立刻滚动、分页、再恢复 | **无法验证（失焦）** | 准备在历史处关窗时 ⌘W 被防护拒绝，未进入重开/750ms 兜底测试阶段。`resumed/10-history` 是已有截图+AX；`resumed/10-failure.ax.txt`、`10-failure.status.txt`、`10-result.json` 保留失败后的读数。失败时无可截图窗口，因此没有伪造 failure.png。 |
| 11 点击按钮保留输入焦点和草稿 | **无法完整验证（草稿前提未成立）** | 点击前后 focus 都为同一位置的 `AXTextArea desc=消息输入框`，点击后未读清零，说明焦点子项符合预期。但真实键入 `T2 draft abc` 后，点击前的 AX value 和截图已经为空，输入框 AX enabled=false；不能用点击后空值推断按钮丢草稿。`resumed/11-before`、`11-after`、`11-result.json`（均在 resumed/）。未取得非空草稿留存证据。 |

第 4、5、8、9、11 项的关键截图已目视核对；接续轮正常前台截图红绿灯有颜色，按钮为强调色实心胶囊。第 3、6、10 项失焦后立即停止该项，没有再次激活刷屏补跑。第 7、11 项未成立的前提保留为无法验证，没有把缺口“圆成”通过。

## 第 9 项失败的复现和边界

1. 启动本总结场景，先打开 B，再打开 A；A 在最新历史 149，未读为 0。
2. 向上真实滚动 600px，视口显示历史约 120–137。
3. 注入 `T2-9 A 未读`；A 和模块未读 1，按钮显示 1。此时最新行 AX y=1509、h=46，明显低于视口底部 1071。
4. 选择 B，等待布局；B 显示自己的历史，A 的未读仍 1。
5. 选择 A，等待 1 秒。A 没恢复上方落点，而是跳到最新 `T2-9 A 未读`，未读清零，按钮消失。

PID 55758；`09-a-unread`、`09-b`、`09-a-return` 的 status 均为自身前台、active=true、main=true。**直接观察到的是跨会话恢复落点丢失并导致清未读**，不是“截图还在上方却清零”。最终最新行确实已出现在视口，所以仅凭这些证据不能声称 Core 的几何已读判定出错；具体是锚点保存、视图复用还是恢复时序，留实现者定位。没有改产品代码或测试来掩盖此失败。

## 中断前第 3、4 项的只读分析

### 第 3 项

`03-analysis.txt`、`03-samples.json`、`03-failure`、`mock-53896.log` 是原始依据。A 的场景初始未读是 0；B 是 2，驱动先打开了 B。首个样本时间在首次注入前约 2ms，但时间戳是 **AX 遍历开始时间**，整个遍历跨越了注入：同一树里模块菜单已读到 1，工具栏又读到 2。因此不能说它证明“注入前就已有 1 条未读”，这是一份非原子快照。

最终 AX 中历史 149 下边缘为 710、视口底边为 718；三条新消息在 y=751/800/833，均在视口下方，未自动跟随。没有注入前的独立几何快照及前台 PID，不能确定当时是否满足前台底部条件。原始截图失焦、且执行发生在会话已中断后，更不能以此判定产品缺陷。

该轮设定每次采样后休眠 20ms；实际只有 9 份 AX 树，起始时间间隔最小 91.5ms、中位 101.2ms、最大 362.8ms，**不是 20ms 高频采样**，更无法排除单帧闪烁。接续轮在前提阶段被防护拦住，未生成有效的连续三条采样。未读不闪的正面依据仅剩 T1 状态测试，不能替代本项独立 UI 验收。

### 第 4 项

`mock-57580.log`：11:49:21 后端正常启动，随后完整 shutdown。`04-system.log` 中 11:49:23.020 AppKit 明确记录 `Termination complete. Exiting without sudden termination.`；未找到 FeishuLite 崩溃报告。原驱动在 active/frame 阶段拿不到窗口，异常取证随后失败，finally 再因 ax quit 返回 1 崩掉。

所以已证实“App 正常终止后，驱动没有容错”，尚不能证明“App 崩溃”，也无法从现有日志确认谁触发退出。重跑第 4 项正常完成并清理，不把原始退出原因改写为已查清。用户指出遗留的 `$TMPDIR/feishu-lite-mock-57580.log` 已归档到本证据目录，原临时日志已删除。

## 防护、工具错误和自动测试

接续驱动每项独立前台调用，不再一次挂起整批矩阵。Swift 工具在**每个**系统 CGEvent 发出前检查 `frontmostApplication` 等于目标 PID；鼠标/滚轮另检查坐标属于自身主窗口，不满足退出 77。每个字符、按键 down/up 都经过防护。前台切换与发事件间仍不存在系统级原子锁，但已缩小到逐事件检查，不再只依赖事前 activate。

Python 驱动监听当前 Codex 会话 JSONL 自启动位置之后的 `event_msg.turn_aborted`，50ms 轮询，收到即 SIGINT 走 finally；也处理 SIGTERM/SIGHUP/SIGINT。ax quit 非零或工具缺失时回退对记录的 App PID 发 SIGTERM。不会按 App 名字终止用户实例。中断监听本轮未再被真实中断触发，故不声称已完成端到端中断实测。

保留的工具错误：

- `guard-build.log`：新增 Swift guard 首次编译失败（捕获 pid 声明问题）；修正仅 tmp 工具后 `guard-build-final.log` 成功，仍有已有的 activate API 弃用警告。
- `guard-first-run-error.log`：编译失败后驱动误启动了 PID 96370，因 ax 二进制不存在，清理也抛 OSError。已按 PID 手动 SIGTERM，归档 `feishu-lite-mock-96370.log`，确认后端和存储清掉；随后补了启动前二进制检查和 quit 的 OSError 回退。该轮没有发出 UI 系统事件，不算第 3 项有效重跑。
- 原第 4 项的异常链、失焦 guard 输出、7/9/11 项断言都原样保留；没有通过改断言或覆盖失败日志来报告全绿。

`make -C mac test` 本轮独立执行，输出 `mac-tests.log`：Core **104 项通过**；State/UI 137 项运行中 **1 项失败**，为 `productionStreamConsumerMaintainsChatOrderDuringHeldMailStatusAndEndsCleanly`，`MailIntegrationTests.swift:634` 的 `MailHTTP.count("/mail/status") <= 2` 断言失败。未重复跑到通过，不推断为偶发或本次产品改动引入。

与本任务相关的 `unreadWaitsForViewportAndBottomPushDoesNotFlash`、`restoringHistoryNeverReadsTransientBottomAndDisappearanceInvalidatesEvidence`、`interruptedRestorationTimesOutUsingCurrentGeometryAndResumesPaging`（含 disappear 两组输入）本轮通过。最后者不能替代第 10 项实机未完成的交互证据。后端本轮未重复跑全套，T1 的 330 通过仅作历史参考。

## 清理、未验证项与交给协调者

各项 `cleanup.json`、`cleanup-final.json` 确认记录中的 App/后端退出、模拟数据库和 control.json 临时目录删除。自己启动的后台辅助进程及 caffeinate 在 finally 终止；`process-check.txt` 为最终检查。日志归档后从系统临时目录移除，场景、截图、构建保留。未启动浏览器或 iOS 模拟器；按 systools 指引执行 `mac-dev-cleanup --only browser --min-age 2 --dry-run`，`resource-check.log` 显示 nothing to clean，没有清理他人资源。

模拟模式不写真实 Dock badge、不投递/删除系统通知：本文计数证据来自侧栏模块和会话行；通知抑制/清理和不闪补充依据为状态测试。未做真实账号、真实 Dock、通知、深色全矩阵、macOS 14 或精确 1pt 边界实机验证。没有修改根 AGENTS.md 对“打开即已读”的旧描述。

交给协调者：

1. **处理第 9 项跨会话返回跳底并清未读的问题**，按上述复现定位并安排复验；共享 known-issues 是否登记由协调者按本记录落地。
2. 第 3、6、7、10、11 项尚需有效前提下的补验；3/6/10 的停止遵守新增失焦规则，不能直接签收。7 需要确认辅助进程真的取得前台，11 要先有非空且可编辑的草稿证据再测按钮。
3. 邮件集成测试的请求次数断言失败留协调者处理，不能将本轮自动测试写为全绿。
4. 原第 4 项退出触发者、中断来源仍未知；本总结只记录可证实的正常终止和驱动清理错误，不归因于用户或产品。

对功能决定表无新增异议；独立验收的结论是待修复/补验，不建议以 T1 自动测试替代上述缺口。本任务到提交总结为止，不继续返修或开展下一任务。

## 相关文档

- [协调计划](../plans/2026-10-23-scroll-read-coordination.md) — 验收矩阵、基线及中断后的防护要求。
- [T1 总结](2026-10-23-scroll-read-t1.md) — 实现与返工、注入工具及历史自动测试依据。
- [模块外壳](../docs/module-shell.md) — 已读、通知与 badge 契约。
- [模拟模式](../docs/mock-data.md) — 合成数据、隔离、启动和截图要求。

---
created: 2026-12-03
tags: [email, messages, ui, testing]
---

# Email 批量已读与双模块侧栏验收

Email 侧栏和菜单栏增加「全部标为已读…」。Mac 在打开确认框时保存邮箱身份、UIDVALIDITY、未读数和同步水位，后端在该水位内分批写入整箱未读，包括未加载的历史邮件。每次最多写入 100 个 UID，以写入后的整箱未读更新列表、角标和通知。只读邮箱保留原计数。部分成功时按服务端能核实的结果更新，再显示失败原因。

两个模块共用侧栏行、更多操作按钮和通知权限提示条。Email 在线时显示单行地址和同步时间。行高亮由模块选择状态驱动，两个模块继续按各自的可见行保存滚动落点。聊天输入框的自动聚焦代码保留。更换侧栏列表后，列表失去 AppKit 自带的上下方向键切行。

实现中的两处调整：确认按钮同步消费快照并启动任务，避免 SwiftUI 先清除确认框状态；通知权限提示条放在共用侧栏底部，拒绝权限时它仅缩短侧栏列表。布局测试覆盖了提示条出现前后的分栏和详情位置。

## 自动验证

| 验证 | 结果 | 日志 |
|---|---|---|
| 后端 BDD | 新增的 14 个用例先失败，再通过。覆盖多 UID STORE、历史未读、新信边界、部分失败、只读、鉴权及模拟场景 | `backend-red.log`、`backend-green.log` |
| Core、State 行为测试 | 新字段和状态 API 补齐前编译失败，随后通过。覆盖快照失效、重复提交、失败对账和在线单行状态 | `mac-core-red.log`、`mac-core-green.log`、`mac-state-red.log`、`mac-tests.log` |
| Email 权限提示条布局 | 先复现提示条未占据侧栏空间，改用侧栏底部布局后通过 | `mac-layout-red.log`、`mac-permission-green.log` |
| `cd backend && uv run pytest` | 345 项通过 | `backend-tests.log` |
| `cd mac && make test` | Core 105 项、State/UI 152 项通过，含两个模块的列表滚动恢复 | `mac-tests.log` |
| `cd mac && make build DERIVED_DATA=../tmp/mock-build/DerivedData`（实际传入绝对路径） | Debug 构建成功 | `mac-build.log` |

日志、AX 树和截图保存在 `tmp/2026-12-03-email-mark-all-read-and-ui/`。构建单独输出到 `tmp/mock-build/DerivedData`，避免覆盖日常实例的可执行文件。

## 隔离模拟验收

使用 `mock-data/showcase`，以 `open -g -n` 启动两个独立的深浅色实例，按各自窗口 ID 做后台 AX 操作。浅色窗口为 1000×700pt，深色为 800×512pt，分栏内容高 460pt。两个模块的首项与分界线有间距，行左右窄边距与头部协调。后台选中行保持蓝色，Email 未读点反白，深色 Messages 免打扰角标和图标可辨。两个模块在线时状态均为单行，分界线在同一高度。

| 外观 | Messages 选中态 | Email 选中未读 | Email 清零后 |
|---|---|---|---|
| 浅色 | `light-messages-selected.png` | `light-email-selected.png` | `light-email-cleared.png` |
| 深色 | `dark-messages-selected.png`、`dark-messages-muted-selected.png` | `dark-email-selected.png` | `dark-email-cleared.png` |

原图位于 `screenshots/`。两种外观下通过本次实例的模拟 HTTP 接口提交批量已读，均返回 6 个已读 ID，未读从 6 变为 0，待提醒批次为 0。App 收到状态后清除列表圆点和 Email 工具栏角标，保留所选邮件。浅色 AX 菜单树显示「刷新」下方的批量命令从可用变为禁用。Mock 隔离真实 Dock 与通知，相关行为由自动测试核对。

原生「•••」展开与「显示」菜单打开确认框的操作都被后台 AX 策略拦截，动作未送达。后台分隔条也没有可写 AX 值，实机侧栏宽度保持 300pt。此轮确认了后台选中态，前台焦点交接的瞬时表现、确认框的实际呈现和点击、240pt 侧栏及隐藏会话页滚动保留待复验。

浅色 App/后端 PID 分别为 55697/55753，深色为 82517/82546。按记录的 App PID 终止后，核对了对应后端退出和各自临时数据目录删除，见 `cleanup.log`。日常实例 PID 73480 在验收前后均保持运行。

## 侧栏按钮尺寸复验

收到截图反馈后，用原 AX 记录复现 Email 刷新按钮高 20pt、更多菜单高 14pt 的差异。两者改用同一个侧栏按钮样式，Messages 的更多菜单也沿用该样式。深浅色模拟实测 Email 两个控件和 Messages 更多菜单均为 32×20pt，同一行的控件顶部对齐。新增截图、AX 尺寸和清理记录存放在 `tmp/2026-12-03-sidebar-button-sizing/`。

## 剩余验收

1. 短时前台使用独立模拟实例。深浅色各将侧栏收窄至 240pt，点首项、邮件正文和聊天输入区，确认选中态持续高亮且聊天可直接输入。展开两个「•••」，核对 Messages 管理态与隐藏页的入口、边距及切回后的落点。
2. 在全新模拟收件箱内从两个入口分别打开确认框，核对 6 封和不可撤销提示。先取消，核对未读不变，再确认，核对列表和角标清零、两个入口禁用。将菜单与确认框截图存到同一证据目录。
3. 在适合全部标为已读的真实飞书邮箱记录批量执行耗时，并在网页版或移动端核对同步。若接近 30 秒超时，记录未读规模、实际剩余未读和恢复表现。

相关资料见[开发计划](../plans/2026-12-03-email-mark-all-read-and-ui-polish.md)、[模块外壳](../docs/module-shell.md)和[邮件同步](../docs/email-foundation.md)。

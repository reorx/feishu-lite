# Next up

> 接下来要做的事，按时间排。做完一项就删掉，结果记到条目指定的 kb 文档，这里不留记录。

## 下次可在前台验收 Email 批量已读时

- **补齐原生交互验收**。用独立模拟实例复核深浅色下的 240pt 侧栏、点击选中后的焦点交接、隐藏会话落点、两个「•••」菜单及两处批量已读入口的确认框和清零。后台 AX 验收已确认静态布局和清零后的界面更新。
  → 操作与截图目录见 [Email 批量已读验收](sessions/2026-12-03-email-mark-all-read-and-ui.md#剩余验收)。
- **验证真实邮箱的批量耗时和跨端状态**。在适合全部标为已读的收件箱执行一次，记录未读量和耗时，并核对网页版或移动端。若接近 30 秒超时，记录剩余未读和恢复表现。
  → 结果补记到 [Email 批量已读验收](sessions/2026-12-03-email-mark-all-read-and-ui.md)。

## 下次干净 macOS 用户环境验收时

- **补齐 Cask 全安装验收**：v0.2.0 已正式发布，两轮公证、tap 更新、brew 下载校验及下载后 App 票据、Gatekeeper、分发预检通过；干净用户环境仍需验证完整 `brew install --cask reorx/tap/feishu-lite`、Finder 启动及从 v0.1.0 升级。改名升级需验证旧 app 被替换、偏好继承、邮件钥匙串 ACL、通知重新授权及登录项切换；保持 v0.1.0 原产物不变。
  → 操作见 `kb/docs/releases.md`，结果记到 `kb/sessions/2026-10-20-v0.2.0-release.md`。

## 首次发布包含 Sparkle 的版本时

- **发布与真实更新验收**：推送当前 master 后，先 `gh workflow run release.yml --ref master` 验证新流程，再发布下一个版本（目前最新 v0.2.0）。确认 appcast.xml 和最终 DMG 发布，用临时目录里的低版本 Developer ID App 验证真实 feed 的发现、下载、安装、重启，以及匹配后端准备成功。旧版 v0.2.0 无 Sparkle，需要先手动升级一次。当前本地 master 还含此前未推送的滚动已读改动，发布范围须一并考虑。
  → 操作见 `kb/docs/releases.md`，结果记到 `kb/sessions/2026-10-23-sparkle-updates.md`。

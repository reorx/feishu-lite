---
created: 2026-10-23
tags: [sparkle, release, backend, macos]
---
# Sparkle 自动更新与匹配后端准备

## 概要

用户要求应用接入 Sparkle，并选择由 App 自动管理匹配后端。原 Cask 的 postflight 无法在 Sparkle 替换 App 时运行，因此后端也必须跟随升级。此次接入 Sparkle 2.10.0、检查更新菜单、每日检查和用户确认安装；Release 启动时按构建 commit 准备独立 uv tool 环境，失败可重试，已准备版本离线复用。代码和本地分发检查完成，尚未推送、发布或验证真实线上更新。

## 修改的文件

- `mac/project.yml`、`App/UpdateController.swift`、AppDelegate/Commands：Sparkle 包、公钥/feed、长期持有的 updater 与可用状态菜单。Debug 仅允许手动检查，mock 不启动 updater。
- `Services/ManagedBackend.swift`、BackendConfig/BackendSupervisor、RootView：完整 SHA 校验、按 commit 隔离安装、flock 串行准备、成功标记、取消安装、可重试失败页面；不再使用全局 uv tool 后端。
- `mac/Makefile`、`scripts/release/`、`.github/workflows/release.yml`：由内到外重签/校验所有嵌套代码，最终公证 DMG 的 Ed25519 签名与 App 公钥复验、单项 appcast、Secret 清理、已发布 Release 不可覆盖。
- `scripts/render-cask.sh`、release-notes：新版声明 auto_updates，Cask 只装 uv/Git，App 准备后端；保留 0.1.x 和 0.2.0 的旧安装钩子。
- 后端准备与发布行为测试；README、两级 AGENTS、发布指南和 next-up 同步。

## 验证

先写失败行为测试，再实现后端准备与新 Cask 行为。最终：

- `make -C mac test`：104 Core + 147 App 测试通过。新增 6 项后端准备测试覆盖固定 commit/隔离目录、离线复用、失败重试、非法版本/缺 uv、取消、不完整安装、多实例串行安装。
- `cd backend && uv run --locked pytest`：330 项后端测试通过。
- `make -C mac build`：Debug 构建成功。
- `make -C mac test-release`：13 项通过，包括真实 Sparkle Ed25519 签名、篡改拒绝、错误公钥拒绝、版本/最低系统和长度、Cask、公证脚本行为。
- `actionlint`、发布 shell `bash -n`、`git diff --check` 通过。
- 实际执行 uv 独立目录安装已推送的固定 commit，后端 `--help` 成功；没有启动真实账号或修改全局 uv tool 后端。
- 本地 `release-local`：测试版本 0.2.1/build 100，arm64+x86_64，所有嵌套代码 Developer ID/runtime/timestamp；App、DMG 两次公证 Accepted，staple、DMG 内 App Gatekeeper 均通过，appcast 成功签名并复验。它是本地验证包，不是已发布版本。
- `syspolicy_check distribution`：通过全部分发前检查。
- Debug mock 冒烟：模拟后端正常启动，AX 菜单含禁用的「检查更新…」。没有连接真实账号、点击真实会话或激活/修改用户日常 App。测试进程与子进程已退出，`mac-dev-cleanup --only browser --min-age 2` 无遗留资源。

截图与 AX：`tmp/2026-10-23-sparkle/mock-window.png`、`mock-ax.txt`；完整证据目录 `tmp/2026-10-23-sparkle/`。截图未抢焦点，窗口为非激活外观。没有把模拟菜单检查冒充真实 Sparkle 安装验证。

## 注意事项

Sparkle 私钥通过技能 setup 脚本安全生成/备份并同步为仓库 `SPARKLE_ED_PRIVATE_KEY`。备份位于 `~/Sync/apple-developer/sparkle/feishu-lite_ed25519.key`，不入库；Apple/tap 凭据未轮换。公钥与 App、最终包签名一起校验，不能丢失或重新生成替代密钥。

旧版本的后端目录保留，不影响全局 `~/.local/bin/feishu-lite-backend`；数据库仍在稳定的 FeishuChat 数据目录，保留后端环境不保证未来数据库迁移可回退。安装失败不会切到不匹配的旧后端。离线复用必须同时有 ready 标记和可执行入口。

参考 [Sparkle 官方 SwiftUI 接线示例](https://sparkle-project.org/documentation/programmatic-setup/)。技能模板落到 tmp 后手工合并，保留 mac 子目录布局与原公证脚本；模板包缺少 workflow 源文件，未用其生成的空 workflow 覆盖仓库。

## 遗留问题

- CI dispatch、首个含 appcast 的正式发布，以及真实 feed 低版本 → 新版本安装/重启/后端准备尚待执行，已记入 next-up。线上最新仍为 v0.2.0，不含 Sparkle；不能宣称现有安装已获得自动更新。
- 本次改动在当前 master；它原本还有 20 个未推送的滚动已读相关提交。推送和正式发布将一并包含这些改动。

## 相关文档

- [发布指南](../docs/releases.md)：更新后的后端生命周期、密钥与发布流程。
- [模拟模式](../docs/mock-data.md)：隔离冒烟依据。
- [后续检查](../next-up.md)：首次线上更新验收。

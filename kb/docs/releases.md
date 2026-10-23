---
created: 2026-10-16
updated: 2026-10-23
tags: [release, homebrew, macos]
---
# 发布 FeishuLite

用户通过 `brew install --cask reorx/tap/feishu-lite` 安装。当前正式版 v0.2.0 的 Cask 安装 FeishuLite.app，同时安装 uv、Git 及与 App 对应 commit 的 Python 后端。v0.1.0 已发布到 GitHub Releases 和 tap，仍为 FeishuChat.app；不得重打该 tag 或替换旧产物。从下一个发布版本开始，App 使用 Sparkle 更新，启动时自动准备与构建 commit 对应的后端；Cask 只安装 uv 和 Git。v0.2.0 及更早版本仍需通过 Cask 或 DMG 升级一次，才能获得应用内更新。

## 发布流程

推送 `vMAJOR.MINOR.PATCH` 标签触发 `.github/workflows/release.yml`：

1. 运行 Swift、Python 和 Cask 行为测试，验证独立 wheel 安装。
2. 导入临时钥匙串中的 Developer ID Application 证书，构建 arm64 + x86_64 Universal App，开启 hardened runtime 和签名时间戳。
3. 先将 App 打成 zip 提交 Apple 公证，把票据 staple 到 App，再制作、签名和公证 DMG。挂载 DMG 检查内部 App 的票据和 Gatekeeper 后才计算 SHA256。stapler 网络错误自动退避重试。
4. 用 Sparkle Ed25519 密钥签名最终 DMG，并用 App 内公钥复验；生成 appcast.xml。上传 artifact，将 DMG、SHA256SUMS、appcast.xml 发布到当前仓库 GitHub Release。已存在的 Release 直接失败，禁止覆盖产物。
5. 独立 Homebrew job 下载已发布的 DMG，核验 SHA256SUMS，生成 `Casks/feishu-lite.rb`，提交并推送到 `reorx/homebrew-tap`。

手动 `workflow_dispatch` 仅生成 artifact，包括手动选择 tag 的情况。正式发布必须 push tag。App 将后端固定到构建 commit，不跟随 master。重试旧版本不能降低 tap 中的版本。

## 首次配置

在 `reorx/feishu-lite` 的 Actions Secrets 配置：

| Secret | 内容 |
|---|---|
| `CERT_P12` | Developer ID Application 证书及私钥的 p12，base64 |
| `CERT_P12_PASSWORD` | p12 导出密码 |
| `APPLE_TEAM_ID` | 开发者 Team ID |
| `ASC_PRIVATE_KEY` | App Store Connect API 私钥 p8，base64 |
| `ASC_KEY_ID` | API Key ID |
| `ASC_ISSUER_ID` | API Issuer ID |
| `SPARKLE_ED_PRIVATE_KEY` | Sparkle Ed25519 私钥原文，由技能脚本从永久备份同步 |
| `TAP_DEPLOY_KEY` | 本 App 专用的 SSH deploy key 私钥，仅对 reorx/homebrew-tap 可写 |

本仓库 `GITHUB_TOKEN` 只能发布当前仓库，无法更新 tap。Homebrew job 使用 `actions/checkout` 的 `ssh-key:` 检出 tap，再通过 `git push origin HEAD` 推送。每个 App 一把 deploy key，权限只覆盖 tap 仓库，可单独吊销，无需定期续期。

重新生成或轮换 deploy key：

```sh
bash ~/Code/devblocks/macos-app-release/scripts/setup-secrets.sh --repo reorx/feishu-lite --skip-apple
```

脚本在 tap 上创建标题为 `release: reorx/feishu-lite` 的可写 deploy key，将私钥存入本仓库的 `TAP_DEPLOY_KEY` secret，退出时删除本地临时私钥。重复执行会删除同名旧 key 并重新生成；不改 Apple 签名 Secrets。不要输出或提交私钥。

Apple 签名凭据的权威来源是 `~/Sync/apple-developer/`，先读该目录的 `AGENTS.md`，通过 envops 获取 `secrets.env`，文件类 Secret 直接 base64 编码后送给 `gh secret set`；不要输出或在仓库保存密钥。不能从其他 GitHub 仓库下载 Secret 明文。

2026-10-16 已从该目录同步六项签名 Secrets。2026-10-18 将 tap 写凭据从账号级 OAuth token 迁移为本 App 专用 deploy key，并删除仓库中保存的旧 token secret；deploy key 已在 v0.1.2 发布中成功推送 tap。v0.1.0 已通过 Apple 公证、staple 和 Gatekeeper 验证，历史协议 403 未重现。没有成功公证的包不会上传或发布。

## 验证与正式发布

先提交并推送当前分支。默认分支上的试运行：

```sh
gh workflow run release.yml --ref master
gh run list --workflow release.yml
```

确认测试、签名、App 与 DMG 两次公证、Gatekeeper 与 artifact 上传均成功后，发布下一个版本（以下以 patch 0.2.1 为例，0.2.0 已发布）：

```sh
git tag v0.2.1
git push origin v0.2.1
```

等待 Release 和 Homebrew 两个 job 均成功，在干净用户环境验证安装、Finder 启动、后端就绪和升级。不要用正式聊天会话做点击验收。

如果仅 Homebrew job 失败，修复 deploy key 或 tap 冲突后使用 GitHub 的 Re-run failed jobs。遇到 SSH 权限错误时，用上面的命令重新生成可写 key。它下载已发布 DMG，无需重做签名和公证。已存在同版本 Cask 且内容一致时不会提交；tap 有更新版本时会拒绝降级。Release 已存在时禁止重新上传；只重试失败的 Homebrew job，App 或 DMG 修复必须发新版本。

## 安装和卸载边界

安装 uv、Git 和首次准备每个版本的后端需要访问 GitHub、Python 下载源和包源。准备失败时 App 提供重试，不运行其他版本的后端。准备成功后重启不需要重新联网安装。通过 Sparkle 更新会重启 App，用户应先处理未发送草稿。

App 的后端环境保存在 `~/Library/Application Support/FeishuLite/Backends/<完整 commit>/`，与稳定数据目录 `~/Library/Application Support/FeishuChat/` 分离。每个 commit 使用独立的 uv tool/bin 目录，安装锁避免多个实例同时写入，仅成功且入口可执行后写入 ready 标记。旧环境保留以支持回退，不自动清理；这不意味着旧后端可以读取未来版本迁移后的数据库。

旧 Homebrew 后端 `~/.local/bin/feishu-lite-backend` 不再被新版 Release 使用，也不会被修改；确认不用旧 App 后可以 `uv tool uninstall feishu-lite-backend` 清理。普通 Cask 卸载保留数据和 App 管理的后端环境。

新版 Cask 声明 `auto_updates true`，不再运行 Ruby postflight；需要强制让 Homebrew 更新这类应用时使用 `brew upgrade --cask --greedy feishu-lite`。历史版本（0.1.x、0.2.0）仍由渲染器生成旧安装钩子，以支持旧版恢复。

## Sparkle

仅 App target 依赖 Sparkle 2.10.0；命令行工具固定相同版本并校验官方下载包 SHA256。菜单「检查更新…」跟随 updater 的可用状态，正式版每天自动检查，安装需用户确认，不静默安装。Debug delegate 拒绝非手动检查，不修改正式版的持久偏好；模拟模式不启动 updater。

Feed：`https://github.com/reorx/feishu-lite/releases/latest/download/appcast.xml`。单项 feed 的构建号来自 CI run number，版本号来自 tag，DMG URL 固定到版本。首次发布含 appcast 的版本前，该地址不存在；本地公证产物不能视为线上更新已验收。

私钥永久备份在 `~/Sync/apple-developer/sparkle/feishu-lite_ed25519.key`，公钥在 `mac/project.yml`。已通过技能脚本设置 `SPARKLE_ED_PRIVATE_KEY`，以后只复用，绝不重新生成覆盖。同步命令：

```sh
bash ~/.agents/skills/macos-app-release/scripts/setup-secrets.sh --repo reorx/feishu-lite --skip-apple --skip-tap --sparkle
```

本地：`SPARKLE_PRIVATE_KEY_FILE="$HOME/Sync/apple-developer/sparkle/feishu-lite_ed25519.key" make -C mac release-local`（仍需 Apple 凭据）。`make -C mac test-release` 下载校验过的工具并运行真实 Ed25519 签名/篡改/错误公钥、Cask、公证行为测试。

发布前后按技能完成 CI dispatch 和真实 feed 的低版本 → 新版本安装重启验收；测试实例不能使用真实账号或覆盖 `/Applications` 中的日常 App。新 App 必须启动匹配后端再接续聊天/邮件。详情及本次验证结果见 [Sparkle 接入记录](../sessions/2026-10-23-sparkle-updates.md)。

## 实现与检查

- `.github/workflows/release.yml`：构建、签名、公证、发布、tap 更新。
- `scripts/render-cask.sh`：版本 / SHA256 / commit 校验及 Cask 生成。
- `scripts/tests/`：元数据与安装/升级钩子的隔离行为验证。
- `scripts/release-notes.sh`：Cask 和 DMG 安装说明。
- `mac/scripts/make-dmg.sh`：DMG 内容和文件名。
- `mac/scripts/notarize.sh`：App / DMG 共用公证、stapler 重试与内部 App 票据终验。
- `mac/Config/Release.xcconfig`：禁用基础调试权限注入；`get-task-allow` 会导致 Apple 拒绝公证，不能删除这项配置。

本地检查：`actionlint`、`bash -n scripts/render-cask.sh scripts/release-notes.sh mac/scripts/make-dmg.sh`、`uv run --no-project python -m unittest discover -s scripts/tests -v`。

本地完整发布验证走 `make -C mac release-local`，凭据从环境传入：`APPLE_TEAM_ID`、`ASC_PRIVATE_KEY_PATH`、`ASC_KEY_ID` 和 `ASC_ISSUER_ID` 通过 `envops read-value ~/Sync/apple-developer/secrets.env -K <变量名> --unsafe` 赋值并 export，不能把值打印到日志。版本通过 `RELEASE_XCARGS='MARKETING_VERSION=0.2.0 CURRENT_PROJECT_VERSION=1'` 指定。该目标按顺序构建 Universal App、由内到外重签并逐个校验嵌套代码、给 App 公证并钉票据、打 DMG、给 DMG 签名公证并生成 appcast；不上传到 GitHub。Debug 不使用这些凭据。手动 Actions 试运行的版本为 0.0.0，正式版只取 tag。

## 从 FeishuChat 升级

从 v0.1.1 起原生客户端为 **FeishuLite.app / com.reorx.FeishuLite**，工程及 Swift 包也统一使用 FeishuLite。安装命令和 Cask token `feishu-lite` 不变；新的 DMG 为 `FeishuLite-<version>.dmg`。`render-cask.sh` 对已发布的 0.1.0 保留旧 app/DMG 名称。线上 tap 已更新至 0.2.0，旧版 0.1.0 的 Release 和 tag 保持不变。

升级前退出 FeishuChat 和 FeishuLite，避免两份后端同时使用同一缓存。Homebrew 使用已安装旧 Cask 的 app artifact 卸载/暂存 FeishuChat，再安装新 Cask 的 FeishuLite；无需额外删除钩子，也不添加 zap。手动 DMG 用户在退出旧 App、取消旧 App 的「开机启动」后，将新 App 拖入 Applications，再把旧 FeishuChat.app 移到废纸篓；不要删除 Application Support 或钥匙串。

- **登录和数据库**：保留 `~/Library/Application Support/FeishuChat/` 作为稳定存储命名空间，原 larkx 凭证、cache.db、mail.db 原地使用，不复制或改名 SQLite，也不合并两套数据。`FEISHU_LITE_HOME` 覆盖仍有效。旧版回退继续读取同一目录。
- **偏好**：新 App 在模型创建前，从 `com.reorx.FeishuChat` UserDefaults 域一次性补齐缺失值，保留隐藏会话、当前模块、邮件通知 receipt/intent 与待清理凭证 UUID。新值优先，旧域不删除；以后删除新偏好不会再次从旧域复活。草稿本来只在内存中，退出前先处理未发送内容。
- **邮件密码**：继续使用 Release `com.reorx.FeishuChat.mail` / Debug `.mail.debug`，精确 account UUID 和双配置隔离不变。这些是存储标识，不是 bundle ID。旧钥匙串 ACL 可能要求允许新 App 访问，拒绝时应用原有错误/重试/重新输入流程；不批量删密码、不跨配置读取、不导出明文。
- **通知与登录项**：新 bundle 是新的系统身份，需要重新允许 FeishuLite 通知、在新 App 菜单勾选开机启动。升级前先在旧 App 取消开机启动，或在系统设置「通用 → 登录项」移除旧项。不能通过新 bundle 的 `SMAppService.mainApp` 替旧 App 注销；不冒用旧身份。旧通知不会迁移或自动清理，用户可手动清除，旧通知点击也不会转交新 App。
- **日志**：新日志写入 `~/Library/Logs/FeishuLite/backend.log`，旧日志保留供排障。

改名的本地验证与边界见 [改名记录](../sessions/2026-10-16-feishulite-rename.md)。v0.1.1 正式签名、公证、Gatekeeper、tap 更新与 brew 下载校验已通过，见 [发布记录](../sessions/2026-10-17-v0.1.1-release.md)。干净用户从 0.1.0 的完整安装升级与真实历史钥匙串授权仍待验证。

最新 v0.2.0 已通过 App 与 DMG 两轮公证，正式下载后的 App 票据、Gatekeeper、分发预检和 brew 下载校验全部通过，见 [发布记录](../sessions/2026-10-20-v0.2.0-release.md)。

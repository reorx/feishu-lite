#!/bin/bash
set -euo pipefail
revision=${1:?Usage: release-notes.sh BACKEND_REVISION}
[[ "$revision" =~ ^[a-zA-Z0-9._-]+$ ]] || exit 1
cat <<EOF
适用于 macOS 14 及以上，支持 Apple Silicon 和 Intel。App 已使用 Developer ID 签名并通过 Apple 公证。

## Homebrew 安装（推荐）

\`\`\`sh
brew install --cask reorx/tap/feishu-lite
\`\`\`

Cask 安装 uv 和 Git，App 首次启动时自动准备对应版本的 Python 后端，需要联网。之后可在应用菜单中选择「检查更新…」，或等待每天的更新检查；安装由用户确认。Homebrew 也可用 \`brew upgrade --cask --greedy feishu-lite\` 更新。

## 从 FeishuChat 升级

升级前取消旧 App 的开机启动并退出；新 App 需要重新允许通知、开启开机启动，邮件钥匙串可能要求授权。原登录和聊天/邮件缓存原地保留，不删除数据。Homebrew 自动替换旧 App；手动安装后可把旧 FeishuChat.app 移到废纸篓。旧通知可手动清除。

## 手动安装 DMG：使用前必须安装依赖

FeishuLite 依赖独立的 Python 后端 **feishu-lite-backend**，其中通过 **larkx** 连接飞书。DMG 不包含 Python 或这些依赖；只安装 App 还不能使用。

1. 安装 [Homebrew](https://brew.sh/zh-cn/)（如已安装可跳过）。
2. 打开终端，安装 uv 和 Git：

\`\`\`sh
brew install uv git
\`\`\`

3. 下载 DMG，将 FeishuLite 拖到 Applications 并打开。App 会自动准备 Python 3.12 和对应版本的后端，首次准备可能需要几分钟；失败后检查网络并点击「重试」。

已准备的后端可离线启动，应用更新不会覆盖旧版本的后端环境。无需手动执行后端安装命令。

登录凭证和缓存保存在本机。FeishuLite 使用逆向网页版协议，并非飞书官方客户端。
EOF

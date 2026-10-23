#!/bin/bash
# Render from the exact published artifact; no network or repository mutations.
set -euo pipefail
version=${1:?Usage: render-cask.sh VERSION SHA256 BACKEND_COMMIT}
sha256=${2:?Usage: render-cask.sh VERSION SHA256 BACKEND_COMMIT}
revision=${3:?Usage: render-cask.sh VERSION SHA256 BACKEND_COMMIT}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Invalid release version' >&2; exit 1; }
[[ "$sha256" =~ ^[a-f0-9]{64}$ ]] || { echo 'Invalid SHA256' >&2; exit 1; }
[[ "$revision" =~ ^[a-f0-9]{40}$ ]] || { echo 'Backend must be pinned to a full commit SHA' >&2; exit 1; }
# The published 0.1.0 artifact must remain addressable by its original name.
app_name=FeishuLite
[[ "$version" != "0.1.0" ]] || app_name=FeishuChat
# Historical releases retain their original install hook; new Apps own preparation.
legacy=0
case "$version" in 0.1.*|0.2.0) legacy=1 ;; esac
cat <<RUBY
cask "feishu-lite" do
  version "$version"
  sha256 "$sha256"

  url "https://github.com/reorx/feishu-lite/releases/download/v#{version}/$app_name-#{version}.dmg"
  name "$app_name"
  desc "Lightweight Feishu chat client"
  homepage "https://github.com/reorx/feishu-lite"

RUBY
if [[ $legacy == 0 ]]; then echo '  auto_updates true'; fi
cat <<RUBY
  depends_on macos: :sonoma
  depends_on formula: "uv"
  depends_on formula: "git"

  app "$app_name.app"

RUBY
if [[ $legacy == 1 ]]; then
cat <<RUBY
  # Third-party tap Ruby hook: also runs on upgrade. Keep the Finder-visible path
  # stable even when a shell config customizes UV_TOOL_BIN_DIR.
  postflight do
    system_command "#{HOMEBREW_PREFIX}/opt/uv/bin/uv",
                   args: ["tool", "install", "--force", "--python", "3.12", "--",
                          "git+https://github.com/reorx/feishu-lite.git@$revision#subdirectory=backend"],
                   env: { "UV_TOOL_BIN_DIR" => File.expand_path("~/.local/bin") },
                   must_succeed: true
  end

RUBY
fi
cat <<RUBY
  caveats <<~EOS
    The app prepares its matching Python backend using uv on first launch.
    Installation and upgrades require access to GitHub and Python package sources.
    Quit both FeishuChat and FeishuLite before upgrading, then open $app_name.
    Upgrading from FeishuChat requires enabling notifications and login at startup again.
    Existing mail passwords may require Keychain authorization for the new app.
    Uninstalling the cask preserves your login, messages, mail and uv backend.
    App-managed backend environments are kept in ~/Library/Application Support/FeishuLite/Backends.
  EOS
end
RUBY

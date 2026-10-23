SHELL := /bin/bash
DERIVED_DATA := .build/DerivedData
APP := $(DERIVED_DATA)/Build/Products/Debug/FeishuLite.app
RELEASE_APP := $(DERIVED_DATA)/Build/Products/Release/FeishuLite.app
BACKEND_REVISION ?= $(shell git rev-parse HEAD)
XCODEBUILD := xcodebuild -project FeishuLite.xcodeproj -scheme FeishuLite \
	-destination 'platform=macOS' -derivedDataPath $(DERIVED_DATA)

.PHONY: gen build build-release notarize-app dmg notarize release-local appcast test-release test run dev clean

# 从 project.yml 重新生成 FeishuLite.xcodeproj（xcodeproj 不入库）
gen:
	xcodegen

build: gen
	set -o pipefail && $(XCODEBUILD) -configuration Debug build | xcbeautify

build-release: gen
	set -o pipefail && $(XCODEBUILD) -configuration Release build ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO FEISHU_BACKEND_REVISION=$(BACKEND_REVISION) $(RELEASE_XCARGS) | xcbeautify
	bash ../scripts/release/sign-app.sh "$(RELEASE_APP)"
	bash ../scripts/release/verify-app.sh "$(RELEASE_APP)"

notarize-app:
	bash scripts/notarize.sh "$(RELEASE_APP)"

dmg:
	bash scripts/make-dmg.sh "$(RELEASE_APP)" dist

notarize:
	version=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(RELEASE_APP)/Contents/Info.plist"); \
		bash scripts/notarize.sh "dist/FeishuLite-$$version.dmg"

appcast:
	version=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$(RELEASE_APP)/Contents/Info.plist"); \
		bash ../scripts/release/render-appcast.sh "$(RELEASE_APP)" "dist/FeishuLite-$$version.dmg" dist/appcast.xml

test-release:
	bash ../scripts/release/sparkle-tools.sh
	cd .. && uv run --no-project python -m unittest discover -s scripts/tests -v

# 凭据通过环境传入；本地用 envops 从 Apple 凭据目录加载，不在日志中输出。
release-local:
	@: "$${APPLE_TEAM_ID:?Missing APPLE_TEAM_ID}"
	$(MAKE) build-release RELEASE_XCARGS="$(RELEASE_XCARGS) DEVELOPMENT_TEAM=$$APPLE_TEAM_ID"
	$(MAKE) notarize-app
	$(MAKE) dmg
	$(MAKE) notarize
	$(MAKE) appcast

# Core 纯逻辑 + App 原始 Model/Services 的隔离调用测试
test:
	cd FeishuLiteCore && swift test
	swift test

# kill 后等旧进程退出，再用 open -n 强制新实例启动：
# 普通 open 在进程刚退出时会撞上 LaunchServices 的滞留注册而报 -600。
# 需要给 app 注入环境变量时用 open -n --env KEY=value $(APP)
# （open 启动的 app 不继承 shell 环境）。
run:
	@pkill -x FeishuLite 2>/dev/null || true
	@for i in $$(seq 1 20); do pgrep -qx FeishuLite || break; sleep 0.1; done
	@open -n $(APP)

dev: build run

clean:
	rm -rf $(DERIVED_DATA) FeishuLiteCore/.build FeishuLite.xcodeproj

# Separate build tree; never terminates another instance. Quit each mock instance normally.
MOCK_DATA ?= $(abspath ../mock-data/showcase)
run-mock: DERIVED_DATA = $(abspath ../tmp/mock-build/DerivedData)
run-mock: build
	open -n --env FEISHU_LITE_MOCK_DATA="$(MOCK_DATA)" "$(APP)"

FLUTTER := flutter
DART := dart
PREPARE_MPV := python3 scripts/prepare_mpv.py
RUN_APP := python3 scripts/run_app.py --flutter "$(FLUTTER)" --device "$(DEVICE)"
DART_DEFINE_ARGS := $(if $(wildcard .env),--dart-define-from-file=.env)
ifneq ($(strip $(API_BASE_URL)),)
DART_DEFINE_ARGS += "--dart-define=API_BASE_URL=$(API_BASE_URL)"
endif

.PHONY: help get upgrade run analyze test format fix gen skin-previews player-previews player-cover-previews player-background-previews player-lyric-previews clean build-apk build-aab release-check release
.PHONY: ios-launch-logo
.PHONY: player-interface-previews
.PHONY: skin-sheet-previews
.PHONY: build-macos
.PHONY: run-android run-ios run-macos

help:
	@printf "\n常用命令:\n"
	@printf "  make get            安装或同步依赖\n"
	@printf "  make upgrade        升级依赖\n"
	@printf "  make run            选择设备并启动应用\n"
	@printf "  make run-android / run-ios / run-macos  仅在指定平台启动（可用 DEVICE=设备ID）\n"
	@printf "  make analyze        执行静态检查\n"
	@printf "  make test           运行测试\n"
	@printf "  make format         格式化 Dart 代码\n"
	@printf "  make fix            自动应用 Dart 可修复项\n"
	@printf "  make gen            执行代码生成\n"
	@printf "  make ios-launch-logo  从当前 Logo 更新 iOS 原生启动图（macOS）\n"
	@printf "  make skin-previews  更新内置皮肤真实 UI 预览（需 cwebp）\n"
	@printf "  make player-previews  更新播放器封面、背景、歌词预览（需 cwebp）\n"
	@printf "  make skin-sheet-previews  导出皮肤底部菜单与歌单选择预览\n"
	@printf "  make player-interface-previews  导出两种界面风格的播放器弹层预览\n"
	@printf "  make player-cover-previews / player-background-previews / player-lyric-previews  按类别更新\n"
	@printf "  make clean          清理构建产物\n"
	@printf "  make build-apk      构建 Android release APK（按 ABI 拆分）\n"
	@printf "  make build-aab      构建 Android release AAB\n"
	@printf "  make build-macos    构建 macOS release 应用\n"
	@printf "  make release-check  发布前执行检查与测试\n"
	@printf "  make release VERSION=1.0.4  检查、提交并发布指定版本\n\n"

get:
	$(FLUTTER) pub get
	$(PREPARE_MPV) host

upgrade:
	$(FLUTTER) pub upgrade

run:
	@$(RUN_APP) --platform "$(MPV_PLATFORM)" -- $(DART_DEFINE_ARGS)

run-android run-ios run-macos: run-%:
	@$(RUN_APP) --platform "$*" -- $(DART_DEFINE_ARGS)

analyze:
	$(FLUTTER) analyze --no-fatal-infos

test:
	$(PREPARE_MPV) host
	$(FLUTTER) test

format:
	$(DART) format lib test

fix:
	$(DART) fix --apply

gen:
	$(DART) run build_runner build

ios-launch-logo:
	bash scripts/sync_ios_launch_logo.sh

skin-previews:
	$(FLUTTER) test --update-goldens test/app/theme/skin_preview_golden_test.dart

skin-sheet-previews:
	$(FLUTTER) test --run-skipped --plain-name "export themed bottom sheet previews" test/app/theme/skin_preview_golden_test.dart

player-previews:
	$(FLUTTER) test --dart-define=GENERATE_PLAYER_PREVIEWS=true test/app/theme/player_component_preview_test.dart

player-interface-previews:
	$(FLUTTER) test --dart-define=GENERATE_PLAYER_INTERFACE_PREVIEWS=true --plain-name "export player interface style previews" test/features/player/presentation/pages/player_page_test.dart

player-cover-previews:
	$(FLUTTER) test --dart-define=GENERATE_PLAYER_PREVIEWS=true --dart-define=PREVIEW_AXIS=stage test/app/theme/player_component_preview_test.dart

player-background-previews:
	$(FLUTTER) test --dart-define=GENERATE_PLAYER_PREVIEWS=true --dart-define=PREVIEW_AXIS=backdrop test/app/theme/player_component_preview_test.dart

player-lyric-previews:
	$(FLUTTER) test --dart-define=GENERATE_PLAYER_PREVIEWS=true --dart-define=PREVIEW_AXIS=lyrics test/app/theme/player_component_preview_test.dart

clean:
	$(FLUTTER) clean

build-apk:
	$(PREPARE_MPV) android
	$(FLUTTER) build apk --release --split-per-abi $(DART_DEFINE_ARGS)

build-aab:
	$(PREPARE_MPV) android
	$(FLUTTER) build appbundle --release $(DART_DEFINE_ARGS)

build-macos:
	$(PREPARE_MPV) macos
	$(FLUTTER) build macos --release $(DART_DEFINE_ARGS)

release-check: analyze test

release:
	@test -n "$(VERSION)" || (echo "错误：请指定版本，例如 make release VERSION=1.0.4" >&2; exit 2)
	./scripts/release.sh "$(VERSION)"

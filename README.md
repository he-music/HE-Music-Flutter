# HE Music Flutter

HE Music Flutter 是一个基于 Flutter 的跨平台音乐应用项目，延续 [HE-Music](https://github.com/he-music/HE-Music) 的产品方向，面向移动端与桌面端场景持续迭代。

项目代码采用 feature-first 结构组织，当前已经包含播放器、在线内容浏览、本地音乐、下载管理、登录、个人中心、设置和更新检查等核心能力，适合作为 Flutter 音乐应用的学习与工程实践参考。


## 第三方登录说明

新用户注册：
- `LinuxDo` level >= 3

## 项目状态

本项目处于持续开发阶段，功能、接口和页面体验仍可能调整。欢迎通过 Issue 或 PR 一起完善功能、体验与文档。

## 功能概览

- 播放器：迷你播放器、全屏播放器、播放队列、播放进度、播放模式、后台播放控制
- 歌词：播放器歌词面板、歌词解析、桌面悬浮歌词窗口
- 在线内容：搜索、热搜、联想、评论、歌单、专辑、歌手、歌曲详情
- 内容广场：排行榜、新歌、新碟、歌单广场、歌手广场、视频、电台
- 本地音乐：本地音频扫描、歌手/专辑/风格聚合、元数据读取与编辑
- 下载管理：歌曲下载、下载任务管理、歌词与音频元数据写入
- 下载页：通过「已下载 / 下载任务」切换，支持直接播放、播放全部、加入队列、离线播放与失效文件重下载；清理下载任务保留已下载歌曲
- 账号相关：登录、验证码、二维码扫码登录与确认流程
- 我的页面：个人信息、收藏、历史记录、用户歌单详情
- 设置与更新：主题、播放、歌词、设备管理、关于页、GitHub Release 更新检查与 Android 安装包下载加速

### 歌词卡片

在完整歌词页打开「词 → 歌词卡片」，选取 1–4 句，预览带歌曲封面的卡片，可附上已有译文，再保存 PNG 或通过系统分享。没有封面时使用占位图，选句和导出不会中断播放。

### 歌词时间偏移

完整歌词页点击“词 → 歌词时间偏移”先关闭歌词选项，再打开独立的紧凑调节面板，让下方歌词保持可见。按钮从左到右为“提前 0.1 秒／重置／延后 0.1 秒”。一级菜单仅显示入口和当前偏移摘要。调整即时应用于播放器和悬浮歌词，不改变音频播放进度，也不修改歌词原文。

偏移使用应用共享的 SQLite 数据库管理，在线歌曲按平台与歌曲 ID 区分，本地歌曲按规范化文件路径区分：

- 自动缓存歌词位于应用缓存目录的 `lyrics/automatic/`；手动替换歌词位于应用持久数据目录的 `lyrics/manual/`。
- 用户偏移位于应用文档目录中 `local_music.db` 的 `lyric_offsets` 表，以曲目键和来源类型（默认／手动替换）作为联合主键；仅保存非零调整，正常播放不创建记录，调回 0 或重置时删除对应行。
- 在线获取与自动缓存共用默认偏移，清除或刷新自动缓存保留偏移；手动替换歌词的偏移独立保存，并绑定当次选择。再次替换从 0 开始，恢复默认时使用原默认偏移。
- 更换、恢复默认或删除手动选择歌词时，会删除对应的旧手动偏移记录；删除全部手动选择歌词也会清理残留的手动偏移记录，不影响默认偏移。
- 设置的“播放 → 歌词缓存”中提供独立的“重置所有歌词偏移”：确认后删除全部用户偏移记录，保留自动缓存和手动选择歌词，并立即同步播放器及悬浮歌词。
- 重置只清除用户调节值，保留歌词文件自带的时间偏移。此设置仅保存在当前设备。

## 技术栈

- Flutter / Dart
- Riverpod：状态管理与依赖注入
- GoRouter：路由与导航
- Dio / Retrofit / JSON Annotation：网络请求与模型序列化
- just_audio / audio_service：音频播放与后台控制
- Drift / SQLite：本地数据存储
- background_downloader：下载任务调度
- media-kit：视频播放
- local_audio_scan / audiotags：本地音乐扫描与音频标签读写
- flutter_lyric / flutter_overlay_window：歌词展示与悬浮歌词窗口

## 目录结构

```text
lib/
  app/       应用启动、路由、主题、国际化、全局配置
  core/      音频、网络、数据库、错误处理、设备信息等基础设施
  features/  按业务功能划分的模块
  shared/    复用组件、布局规则、辅助方法、模型与工具
test/        测试代码
assets/      静态资源
third_party/ 本地覆盖依赖
```

主要业务模块位于 `lib/features/`：

```text
album          专辑详情
artist         歌手详情与歌手广场
auth           登录、验证码、二维码登录
download       下载任务与下载后处理
home           首页发现
lyrics         歌词数据与解析
lyrics_overlay 桌面悬浮歌词
music_library  本地音乐库
my             我的、收藏、历史记录、用户歌单
new_release    新歌与新碟
online         在线搜索与在线聚合页
playlist       歌单广场与歌单详情
player         播放器
ranking        排行榜
radio          电台
settings       设置、设备管理、关于页
song           歌曲详情
update         版本更新检查
video          视频广场、视频详情与播放状态
```

## 开发文档

- [沉浸式皮肤制作指南](docs/immersive-skin-guide.md)：全局主题的视觉设计、日夜 Rive 动效、资源制作、组件材质及验收流程。
- [界面风格验收](docs/interface-style-acceptance.md)：Material / Cupertino 的布局、交互与性能检查。

## 部分截图

| 推荐页 | 发现页 | 播放详情页 | 搜索页面 |
| :---: | :---: | :---: | :---: |
| <img src="./screenshots/recommend.webp" width="280" alt="推荐页" /> | <img src="./screenshots/discover.webp" width="280" alt="发现页" /> | <img src="./screenshots/player.webp" width="280" alt="播放详情页" /> | <img src="./screenshots/search.webp" width="280" alt="搜索页面" /> |

## 快速开始

### 环境要求

- Flutter SDK
- Dart SDK
- Android Studio / Xcode / 对应平台构建工具

本项目 `pubspec.yaml` 当前要求 Dart SDK `^3.11.0`。

### 安装依赖

```bash
make get
```

### 启动应用

`make run` 会列出可用的 Android、iOS 和 macOS 设备供选择，只有一台时直接启动。也可以只查找指定平台的设备，或用 `DEVICE` 跳过选择（设备 ID 可通过 `flutter devices` 查看）。选定设备后会先准备对应平台的 MPV 库。

```bash
make run
make run-android
make run-ios
make run-macos
make run-android DEVICE=emulator-5554
```

### 音频 libmpv 构建

与 HE-Music 一样，Android、iOS 和 macOS 的音频后端统一使用 [mpv-bundles v0.42.0-5](https://github.com/he-music/mpv-bundles/releases/tag/v0.42.0-5)（`libmpv-r29`），Dart 插件仍固定为 pub.dev 的 `mpv_audio_kit 0.8.4`。构建准备需要 Python 3.9+；Apple 平台还需要 macOS 和 Xcode。

```bash
make build-apk
make build-aab
make build-macos
bash scripts/build_ios.sh iphone  # 生成无签名 IPA
```

准备脚本从公开发行页下载对应平台的库，先校验固定清单的 SHA-256，再按清单校验产物；macOS 直接复用 HE-Music 使用的通用 dylib，不另编一份。`pubspec.yaml` 始终指向 `.mpv-bundles/v0.42.0-5/`。未准备对应平台的库时，Flutter 构建会失败，不会回退到上游 r29。若缓存损坏，删除错误提示指向的文件后重试。

`make get` 会准备当前主机的库（也包括 Linux CI 下的 Flutter 测试）。直接用 IDE 或 `flutter` 针对其他平台运行、构建或做设备集成测试前，先执行 `python3 scripts/prepare_mpv.py android`、`ios` 或 `macos`，库准备好后无需包装器。音频库随应用打包为 `libmpv_audio_kit`；独立的 `media_kit` 视频库保持不变。

脚本测试：`python3 -m unittest discover -s test/scripts -p 'test_prepare_mpv.py'`。

### 常用开发命令

项目根目录提供 `Makefile`，日常开发优先使用以下命令：

```bash
make get            安装或同步依赖
make upgrade        升级依赖
make run            选择设备并启动应用
make run-android    在 Android 设备上启动
make run-ios        在 iOS 设备上启动
make run-macos      启动 macOS 应用
make analyze        执行静态检查
make test           运行测试
make format         格式化 Dart 代码
make fix            自动应用 Dart 可修复项
make gen            执行代码生成
make clean          清理构建产物
make build-apk      构建 Android release APK（按 ABI 拆分）
make build-aab      构建 Android release AAB
make release-check  发布前执行检查与测试
make release VERSION=1.0.4  检查、提交并发布指定版本
```

发布正式版本前，将 [更新日志](CHANGELOG.md) 中的「未发布」章节改为对应的版本标题，例如 `## 1.0.4`，并提交更新日志。GitHub Release 和应用内的更新说明只使用该章节正文。版本章节缺失或为空时，发布脚本和 CI 都会停止。

确保处于干净且不落后于远端的 `main` 分支，然后执行：

```bash
make release VERSION=1.0.4
```

每次发布时，脚本都会在 `pubspec.yaml` 当前构建号上递增 1，发布更高版本时也不会重置，以保证 Android 的 `versionCode` 持续递增。例如 `1.0.11+2` 升级到 `1.0.12` 后为 `1.0.12+3`。脚本随后执行 `make release-check`，提交并推送版本变更，最后创建并推送对应的 Git Tag。

目标版本不能低于当前 `pubspec.yaml` 版本或远端最高正式 Tag。例如远端已有 `v1.0.3` 时，即使不存在 `v1.0.2`，也不能发布 `v1.0.2`。

重新发布相同版本前，需要先在 GitHub 删除原 Release 和远端 Tag。脚本确认远端同名 Tag 已不存在后，会删除本地同名 Tag 并重新指向最新发布提交。脚本在产生远端变更前会要求确认；仅在已经明确授权的非交互环境中使用 `./scripts/release.sh 1.0.4 --yes`。

Android Release 使用分 ABI APK。Flutter 会将 ABI 编号写入实际 `versionCode` 的千位，因此 `pubspec.yaml` 中的构建号 `+1` 在 arm64-v8a APK 中显示为 `+2001`，属于预期行为。

涉及 Retrofit、Drift 或 JSON 模型生成代码的改动，通常需要执行：

```bash
make gen
```

构建原生排序库需要在 `PATH` 中提供 `rustup`。首次运行测试或构建时，Flutter 通过 `rustup` 安装固定版本的 Rust，再由 Cargo 下载依赖并为目标平台构建 ICU4X 排序库。

提交前建议至少执行：

```bash
make analyze
make test
```

### Android 清理构建缓存后缺少原生库

Flutter 3.41.9 下，如果只清理 `build/` 而保留 `.dart_tool/flutter_build/`，增量构建可能跳过原生库的重新拷贝，导致 APK 缺少 `libsqlite3.so` 或排序库。请用项目的清理命令同步清理构建产物和 Flutter 缓存，再重新运行：

```bash
make clean && make get
make run-android
```

这是本地构建产物的问题，不需要清除手机上的应用数据或卸载应用。

## 配置说明

应用基础配置位于 `assets/app_config.json`。仓库中的 `api_base_url` 只保留占位值，不要提交真实接口地址：

```json
{
  "api_base_url": "https://example.com",
  "github_owner": "he-music",
  "github_repo": "HE-Music-Flutter"
}
```

应用优先读取 Flutter 编译环境中的 `API_BASE_URL`，未传入或值为空时回退到 `assets/app_config.json`。本地调试可创建不会提交到 Git 的 `.env`：

```bash
cp .env.example .env
```

在 `.env` 中填写真实地址后，运行 `make run` 选择设备，或使用上面的指定平台命令。Flutter 在构建阶段通过 `--dart-define-from-file=.env` 读取 `.env`，运行时不会再次读取该文件。

Release 构建由 CI 使用 GitHub Secret `API_BASE_URL` 并通过 `--dart-define` 注入；不要把真实接口地址放到 GitHub Variables，也不要修改仓库中 `assets/app_config.json` 的占位值。

不要在源码中硬编码环境相关值。新增资源后，需要同步更新 `pubspec.yaml` 中的 `flutter.assets` 声明。

### GitHub Release 下载加速配置

仓库根目录的 `gh-proxy.json` 是公开的 Android 安装包下载加速服务列表，同时作为 Flutter Asset 随 App 打包。已安装的 App 可以重新拉取仓库中的同名文件，因此调整服务列表不需要发布新的 App 版本。

```json
{
  "schema_version": 1,
  "revision": 1,
  "default_proxy_id": "gh-proxy-com",
  "proxies": [
    {
      "id": "gh-proxy-com",
      "name": "gh-proxy.com",
      "url_prefix": "https://gh-proxy.com/",
      "enabled": true
    }
  ]
}
```

字段说明：

- `schema_version`：配置结构版本，目前固定为整数 `1`。只有字段结构或解析规则不兼容时才升级。
- `revision`：配置内容修订号，必须是正整数。每次修改服务列表、默认服务或启用状态时都要递增。
- `default_proxy_id`：推荐服务 ID。对应服务不存在或已停用时，App 会使用第一个启用的服务；没有启用服务时使用 GitHub 官方直链。
- `proxies[].id`：稳定且唯一的服务标识。已经发布后不要随意修改，否则用户保存的选择会失效。
- `proxies[].name`：设置页面展示的服务名称。
- `proxies[].url_prefix`：代理 URL 前缀，必须使用 HTTPS，不能包含账号、密码、查询参数或 fragment，并建议以 `/` 结尾。
- `proxies[].enabled`：是否允许用户选择该服务。设为 `false` 可以保留配置记录但停止使用。

配置生效规则：

- App 会比较内置配置与本地缓存的 `revision`，使用数值更高的版本；相同时优先缓存，以保留最近成功刷新时间。
- 远程配置的 `revision` 低于当前生效版本时不会覆盖本地配置。因此 App v3 内置 `revision: 3` 时，即使旧缓存为 `revision: 2`，也会使用 v3 的内置配置。
- 下载加速默认关闭，服务列表自动更新默认开启。仅当两个开关都开启，且从未成功远程刷新或距上次成功刷新已满 24 小时时，Android App 才会在启动后静默刷新。
- 手动更新不受 24 小时限制。远程请求失败或配置校验失败时继续使用当前有效配置。
- 加速只应用于校验通过的 GitHub Release APK 文件直链，不代理 GitHub API、`gh-proxy.json` 请求或 GitHub Release 页面；下载仍由系统默认浏览器完成。

修改配置后可先检查 JSON 格式：

```bash
python3 -m json.tool gh-proxy.json
```

`gh-proxy.json` 是公开文件，禁止写入 Token、API Key、证书或其他敏感信息。

## Android 发布签名

Android release 构建需要使用 release keystore。`android/key.properties` 与 `android/keystore/*.jks` 都属于敏感文件，不要提交到仓库。

如果应用已经用旧 keystore 对外发布过，更换 keystore 可能导致旧用户无法直接覆盖升级。确认可以更换后，再重新生成发布签名文件。

### 生成新的 keystore

建议生成新文件，不要直接覆盖旧文件：

```bash
mkdir -p android/keystore

keytool -genkeypair -v \
  -keystore android/keystore/release.jks \
  -storetype PKCS12 \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000 \
  -alias he-music
```

命令执行时需要输入 keystore 密码、证书信息和 key 密码。对应关系如下：

```text
ANDROID_STORE_PASSWORD = keystore 密码
ANDROID_KEY_PASSWORD   = key 密码
ANDROID_KEY_ALIAS      = he-music
```

### 验证 keystore

生成后先确认 keystore 能被正确读取：

```bash
keytool -list -v \
  -keystore android/keystore/release.jks \
  -alias he-music
```

如果密码或 alias 错误，命令会失败。也可以不带 `-alias` 查看 keystore 内的 alias 列表：

```bash
keytool -list -v \
  -keystore android/keystore/release.jks
```

### 本地 release 构建测试

在本地创建 `android/key.properties`：

```properties
storePassword=你的keystore密码
keyPassword=你的key密码
keyAlias=he-music
storeFile=keystore/release.jks
```

然后执行 release 构建：

```bash
make build-apk
```

如果签名配置正确，构建会生成 release APK；如果密码、alias 或文件路径不正确，构建会在签名阶段失败。

### 配置 GitHub Actions Secrets

CI 不直接提交 keystore 文件，而是从 GitHub Secret 恢复。生成 base64 内容：

```bash
base64 -i android/keystore/release.jks | tr -d '\n' | pbcopy
```

在 GitHub 仓库的 Actions Secrets 中填写：

```text
ANDROID_KEYSTORE_BASE64 = 上面命令复制的 base64 内容
ANDROID_STORE_PASSWORD  = keystore 密码
ANDROID_KEY_PASSWORD    = key 密码
ANDROID_KEY_ALIAS       = he-music
```

CI 会把 `ANDROID_KEYSTORE_BASE64` 解码为 `android/keystore/release.jks`，上面的本地示例也使用同一个文件名，方便保持一致。

## 开发约定

- 代码主要位于 `lib/`，按 `app`、`core`、`features`、`shared` 分层组织
- 新功能优先放入对应 `lib/features/<feature>/` 模块
- 测试位于 `test/`，建议与源码路径保持对应
- 本地覆盖依赖位于 `third_party/`，按 vendored code 对待
- 提交信息使用 Conventional Commits，例如 `feat: add playlist page`
- 更多仓库约定可参考项目内 `AGENTS.md` 与 `Makefile`

## 许可证

本项目代码基于 [GNU Affero General Public License v3.0](./LICENSE) 开源。使用、修改、分发或部署本项目时，请遵守对应许可证条款。

## 免责声明

本项目仅供个人学习研究使用，禁止用于商业及非法用途。

歌曲、图片及歌词来源于网络，仅供学习、交流使用，不具有任何商业用途。如因使用本项目而引起任何纠纷或责任，均由使用者自行承担。本项目开发者不承担任何因使用本项目而导致的直接或间接责任，并保留追究使用者违法行为的权利。

请使用者在使用本项目时遵守相关法律法规，不要将本项目用于任何商业及非法用途。如有违反，一切后果由使用者自负。同时，使用者应自行承担因使用本项目而带来的风险和责任。本项目开发者不对本项目所提供的服务和内容作出任何保证。

感谢您的理解。

## 鸣谢

感谢 Flutter 及其生态为本项目提供跨平台应用基础，也感谢 Riverpod、GoRouter、Dio、Retrofit、just_audio、audio_service、Drift、background_downloader、flutter_lyric、media-kit、local_audio_scan、audiotags、mobile_scanner、qr_flutter 等开源项目为本项目提供基础能力。

同时特别感谢 [Folia](https://github.com/chthollyphile/folia-major)（作者 chthollyphile）的歌词可视化设计。本项目中的 Monet、Partita、Cadenza、Tilt、Pendolo、Claddagh 等歌词视觉样式参考并移植自 Folia 的 lyrics visualizer 实现。Folia 基于 [GNU Affero General Public License v3.0](https://www.gnu.org/licenses/agpl-3.0.html) 开源，相关移植与衍生代码请遵循其许可条款。

自动混音参考了 [Folia 的 Automix 模块](https://github.com/chthollyphile/folia-major/tree/main/src/services/automix)，包括按乐句和节拍规划过渡、利用人声时间选择交接点，以及在两首歌重叠时控制低频。感谢 [chthollyphile](https://github.com/chthollyphile) 和 Folia 的贡献者公开设计说明与源代码。

## 友情链接

- [LINUX DO](https://linux.do/) - 真诚、友善、团结、专业，共建你我引以为荣之社区。

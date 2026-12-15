# 潮汐秘境 · Tidal Sanctuary

一句话方向：在一片有日光、水流和生物微光的安静珊瑚海中听音乐。

## 场景与材质

- 同一海底沙道的两个时段。日间为浅青海水、海盐白光束和暖珊瑚；夜间为深海蓝、青紫珊瑚与浮游微光。夜间重新设计光照和颜色，未对日间图片简单加黑。
- 原创分层矢量插画承担静态环境：上方折射水纹、中景礁石、近景海扇/海草/管状珊瑚及贝壳。中央保留阅读空间，场景不整体缩放或平移。
- 明暗背景均为 900×1600，与透明 Rive 画板同比例、同锚点，使用 `BoxFit.cover` / `Alignment.center`。高屏只裁掉两侧少量内容；横屏保留海水光照，近景可能落在裁切区。
- 搜索与播放控件为海玻璃青/海盐白，强调色为海青、珍珠紫和暖珊瑚色。Material 使用圆润边缘、细描边与微弱阴影；Cupertino 沿用 SDK 组件与共享无描边规则。
- MiniPlayer 生效不透明度为日间 75.6%、夜间 72%；底部导航为日间 54.4%、夜间 52.7%，按共享乘数 0.90 / 0.85 计算；磨砂 sigma 为 12，滤镜局限在控件内。
- 应用和播放器弹窗使用同一皮肤配色，但分别维护绘制器。外壳不透明，顶部 168 逻辑像素内绘制少量静态潮纹与珍珠环，不增加动画或模糊。
- 九个原创 SVG 覆盖主导航、搜索、播放/暂停、队列、收藏、皮肤等高频角色，其余角色保留 SDK 回退。图标源色 `#438F9B` 由皮肤图标入口映射到所需主题色。
- 沿用业务页面、路由、播放器与 Riverpod 状态。首页没有宣传横幅。全屏播放器保留独立外观配置，弹窗跟随全局皮肤。
- “显示内容背景”仅影响普通内容；搜索、播放控制、导航和弹窗维持独立表面。

## 资源来源与许可

背景、图标、海草、鱼群、水母及粒子几何均为本项目新作的程序化矢量美术，完整源在 `scripts/generate_tidal_scenes.mjs`、`scripts/generate_tidal_ambient.mjs` 和 `scripts/tidal_fish_art.mjs`，随项目代码使用。没有使用第三方图片、字体、音频或嵌入式 UI。制作时尝试 image-gen，其配置的 `gpt-image-2.6` 无法加载，未返回图片；最终资源全部来自原创脚本。

场景脚本以固定种子 2718 生成两张 SVG，使用 librsvg 栅格化，再以 ImageMagick JPEG quality 91、4:2:0 去元数据压缩。原始 SVG/PNG、双联图集和视频留在 `.artifacts/tidal-sanctuary/`，不打入运行包。只有选用的 JPEG、Rive、SVG 图标与真实首页缩略图在 `pubspec.yaml` 中声明。

Rive 制作工具沿用本仓库的 `rive-mcp-server` 0.3.0，仅在本地制作目录安装。其 Freeware License 允许个人/商业使用，以及无限制使用、修改和分发生成的 `.riv`。未修改或随应用分发生成器本身。Rive runtime 沿用项目现有依赖。

## Rive 与重建

- 运行文件 `ambient.riv` 为 1,135,300 字节，两个透明画板 `TidalDay` / `TidalNight`，均为 900×1600。
- 状态机均为 `AmbientLoop`，无输入，从入口自动进入 `tidal_current` 循环。白天循环 24 秒，夜间循环 48 秒，时间轴都按 30 fps 采样。
- 昼夜都可看到四条原创观赏鱼：象牙色与红棕相间的狮子鱼张开扇形胸鳍，在水中短暂停留；橘蓝五彩麒麟鱼贴近礁石，快游后略停；蓝金皇帝神仙鱼摆尾后舒展滑行；蓝紫斗鱼殿后，宽尾像丝带般缓慢摆动。斗鱼是幻想访客，真实物种生活在淡水。
- 鱼身与尾鳍、背鳍、胸鳍独立绘制。麒麟鱼从列表右侧的空水域上游，皇帝神仙鱼穿过中层，狮子鱼和斗鱼留在较低的开阔水域。经过列表的鱼更小，透明度更低。夜间使用单独配色与错开的出场时序。
- 日夜都有 12 条银蓝小鱼结群上游。鱼群沿弧线依次转向，每条鱼有独立尾拍和间距。夜间队形在蓝鲸出现前散开并离场。
- 夜间采用固定机位，从鱼群游入开场。鱼群转向散开后，空水域留出一段停顿，蓝鲸从约第 11 秒起在画面中线正面浮现，约第 14 秒眼睛接到短暂反光。鲸头贴近后抬升，喉褶、腹部和尾鳍依次从镜头上方通过。观赏鱼在这一段降低对比度。蓝鲸在约第 30 秒离开，此后保留水域的日常游动，直到鱼群再次游过。
- 夜间两只水母以海月水母为造型参考。半透明伞盖收缩时推动身体短暂上浮，随后慢慢舒张。触须的弯曲从根部传到末端。造型源文件为 `scripts/tidal_jellyfish_art.mjs`。
- 保留近景海草、日间 11 个气泡和夜间 15 个浮游微光。生成器检查关键帧首尾一致、气泡与观赏鱼不会可见跳位，以及不会同时出现三条醒目的观赏鱼。
- 共享 `AppSkinRiveAnimation` 继续负责真实 Flutter 渲染和暂停/恢复。关闭应用内皮肤动画或启用系统减少动画时，仅保留静态壁纸；不改变其他页面动画或播放状态。

```sh
# 制作依赖只进入本地 .artifacts，不加入 Flutter 依赖。
npm install --prefix .artifacts/rive-tools rive-mcp-server@0.3.0 --ignore-scripts --no-audit --no-fund
node scripts/generate_tidal_scenes.mjs
node scripts/generate_tidal_ambient.mjs
```

场景脚本需要 Node.js、`rsvg-convert`、`magick`。Rive 脚本可通过 `RIVE_GENERATOR_DIR` 指定已安装的生成器目录。重新生成背景/图标不会覆盖真实 Flutter 缩略图。

## 真实 Flutter 预览

缩略图来自 360×640 的真实 Flutter 首页与固定示例数据，使用仓库固定字体；动态和扩展场景导出使用本机完整中文字体（缺失时使用仓库字体），等待壁纸、字体和 Rive 完成加载。

```sh
make skin-previews
# 仅写入所有壁纸皮肤的真实选择缩略图：
flutter test test/app/theme/skin_preview_golden_test.dart --run-skipped \
  --plain-name 'export wallpaper skin selection previews'
# 两种界面风格 × 日夜：首页、歌单详情、设置、内容底色、双倍字号窄屏、宽屏。
flutter test test/app/theme/skin_preview_golden_test.dart --run-skipped \
  --plain-name 'export immersive skin scenes for tidal_sanctuary'
# 白天 720 帧，夜间 1440 帧，390×844 / 30 fps，使用真实首页和 Flutter Rive renderer。
flutter test test/app/theme/skin_preview_golden_test.dart --run-skipped \
  --plain-name 'export tidal ambient motion'
node scripts/encode_tidal_motion.mjs
```

扩展页面位于 `.artifacts/tidal-sanctuary/previews/`，夜间帧位于 `motion/`、日间位于 `motion-day/`。视频/动图是视觉预览，不是真机性能报告。代理环境执行测试时优先使用专用 Dart MCP 测试工具，参数等价于上述入口。

视频由 `scripts/encode_tidal_motion.mjs` 调用 FFmpeg 无音轨编码为 H.264，左侧播放两轮日间动画，右侧播放一轮夜间动画，780×844 / 30 fps / 48 秒。GIF 宽 624，帧率 15 fps。

## 验证边界

`immersive_skin_rive_test.dart` 在实际 Flutter renderer 中加载日夜画板，推进 37 秒跨过完整循环，并检查动画开关、系统减少动画、隐藏、后台与恢复时控制器复用。共享背景测试继续覆盖资源失败和更换资源时的异步过期回退。共享弹窗用例覆盖两种风格、双倍字号长列表及结果返回，并核对滚动时静态装饰绘制记录复用。新增皮肤进入已有配置持久化、选择页及真实页面测试矩阵。

真机 Profile 下的持续帧耗时、功耗、电量和温升尚未验证；不能由组件测试或导出帧推断。不改变播放进度的监听范围，没有新增页面根部高频状态监听。Rive 环境层沿用原有重绘隔离。

本次观赏鱼改版重新导出了真实 Flutter 首页日夜各 720 帧，逐一核对四种鱼在两套光照下的外观；资源、双画板解码和生命周期相关的定向测试共 10 项通过。

首版全局皮肤验证记录（鱼群重做前）：

- Dart MCP 全项目静态分析返回 `No errors`，`git diff --check` 无输出。
- 全部 `test/` 默认用例按目录分为 7 组执行：3,573 项通过、31 项跳过、0 失败。应用 357、基础设施等 476、共享组件 461、播放器 594、首页/在线/我的/设置 562、歌词/本地资料库 504、其余内容模块 619。完整范围的最初调用和一次 runner 分片调用触发 MCP 超时；最终以明确目录分组完成覆盖，未将超时视为通过。
- 最终 Rive 调整后补跑：日夜实际资源、生命周期、资源哈希和真实动态帧导出共 7 项通过。生成器额外检查时间轴首尾数值一致，以及气泡纵向复位相邻关键帧均完全透明。
- 真实页面导出：两种风格 × 日夜共 28 张首页/详情/设置/内容底色/窄屏双倍字号/宽屏截图；另有 8 张该皮肤歌曲菜单与歌单选择截图。按 30 fps 导出日夜各 240 帧，编码日夜并排 MP4 与 GIF。
- JSON 报告位于 `.artifacts/tidal-sanctuary/tests-{app,core,shared,player,interface,lyrics-library,catalog,final-rive}.json`，各报告均有 `success:true` 的最终 `done` 事件。

上一版鱼群重做后的历史验证（非本次观赏鱼改版）：

- 当前皮肤资源与真实页面回归：94 项通过、7 项显式预览导出跳过，0 失败；报告为 `.artifacts/tidal-sanctuary/tests-fish-regression.json`。包含新 Rive 日夜画板实际解码、推进 37 秒、暂停/恢复与控制器复用、资源 SHA-256，以及全部皮肤缩略图基线。
- 重导了日夜各 240 帧的真实 Flutter 动态、两种界面风格的静态页面及弹窗，分别记录于 `tests-fish-motion.json` / `tests-fish-scenes.json`。视频中可见鱼体前进、转向、独立尾拍和胸鳍动作，壁纸不再带固定鱼影。
- 固定字体缩略图需按上面的 `export wallpaper skin selection previews` 单独启动测试进程导出，不与使用完整系统中文字体的场景/弹窗导出合并调用；合并时字体注册会影响固定基线。本次已单独重导，城市、星轨和森林缩略图与原版本逐字节一致，最终基线回归通过。
- 这次修改范围为潮汐皮肤资源与制作脚本；首版的全量测试记录保留在上一节，未把首版全量结果当作此次重跑。真机持续功耗与温升仍待实测。

## 运行资源 SHA-256

| 文件 | SHA-256 |
| --- | --- |
| wallpaper_light.jpg | `3a8f98ec475355110e22ceb5822a601d072ed77dd93ee5ae328f483acda66dbd` |
| wallpaper_dark.jpg | `3f16e3f0d90ebd1e237b01c2979e617fa6d08ab2a7e7a6cc4523b29cf7305fd6` |
| preview_light.webp | `c82aaba92182d9f23315b1146d7830c07264e07b710153d90089b412970dd9f7` |
| preview_dark.webp | `f4a909584bd7ead7039ba7c0678bd397bce91fc92740ce6eee523692f85199c5` |
| ambient.riv | `3b2f04cb1a1c60b7f3ca4442baa811cf73c8b4e778abe2158112ec999c87b63f` |
| icons/heart.svg | `0b5378ecbe86a9ada8d3f6fd8b8470c2c05bde59a21692bcd326d75b9fce94e9` |
| icons/home.svg | `92acfda6496aa85bdc9285ecf59788bf6ffa7efebc0da4fa924a15758fd82228` |
| icons/library.svg | `291a6b9520700dac78318f3f261ac52d11403a75f758e9155464116418d3ad16` |
| icons/pause.svg | `79a781b4f47b16ba8f37daed60ce555c6f42ef6a31fbf5d8235d9db24becfd89` |
| icons/person.svg | `a8f28862445c02e2d3a94dc06f4e0aeb0e64d86d2482ee3dde6402f169866170` |
| icons/play.svg | `90fdb5ebc1b81d74b0fdb42fa44ad43c5f865351b6c3551abde24db56b69a76b` |
| icons/queue.svg | `4eead7489440105086eb8ca4991e8bb615c138f6e05fe6596773304461fb00c4` |
| icons/search.svg | `313626c139360a832231eaac734510bf63a6530a5617f6ee940a1e8f6f7115c3` |
| icons/tide.svg | `cd3aad14f66b4e0fcaae6f7b4a6f4dd84b6c542684791abfd8fee909a5cf7f8e` |

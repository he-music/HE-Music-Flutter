# 棱镜雨巷 · Prism Rain

从唱片店橱窗看一场雨。日间是桃金天光与珠光石板，夜间是深紫街道与被积水拉长的品红、青色霓虹。唱片橱窗、彩虹折光、雨水涟漪是同一组母题。搜索、卡片、底栏和弹窗沿用共享界面，只更换这套主题的颜色、材质和图标；全屏播放器主体不受影响。

## 素材来源与重建

- 场景为 image_generate 原创生成（provider openai，模型 gpt-image-2.6-flare）。图集实际 1254×1254，左晨右夜；原始生成文件保留在本地的 build/rainy-street-art/prism-rain.png。未引入第三方图像、品牌素材或画入界面控件；图像使用仍适用生成服务条款。
- 图集用 ImageMagick 裁切，保留右侧唱片橱窗与路面折光。两张运行壁纸均为 720×1560，WebP quality 89，清除元数据。换宽高比时需一并审查透明动画坐标。
- 9 个原创矢量图标覆盖导航、搜索、播放／暂停、队列、收藏和皮肤设置等角色。其余沿用经典回退。
- 运行资源包含两张壁纸、两张 360×640 的真实首页缩略图、图标及 ambient.riv。原图、制作缓存和预览视频不进入发布包。

重建壁纸与动画（原图路径可替换，保持源图尺寸和构图）：

~~~sh
atlas=build/rainy-street-art/prism-rain.png
magick "$atlas" -crop 579x1254+14+0 +repage -resize '720x1560!' -strip -define webp:method=6 -quality 89 assets/skins/prism_rain/wallpaper_light.webp
magick "$atlas" -crop 579x1254+641+0 +repage -resize '720x1560!' -strip -define webp:method=6 -quality 89 assets/skins/prism_rain/wallpaper_dark.webp
npm install --prefix .artifacts/rive-tools rive-mcp-server@0.3.0 --ignore-scripts
node scripts/generate_prism_rain_ambient.mjs
~~~

## 动画与预览

两个透明画板 PrismRainDay / PrismRainNight 与壁纸共用 720×1560、BoxFit.cover 和对齐基准；均由 AmbientLoop 播放 12 秒循环。主场景和页面保持稳定。皮肤动画开关、系统减少动画、隐藏与后台暂停沿用共享 Rive 层。

- **近处橱窗**：水珠经过窗框和唱片时，珠内的画面会变化；小水珠追上主水珠，两者合并后被拉长，沿玻璃加速滑落。生成时从对应日夜壁纸提取橱窗局部，在 Rive 中按水珠轮廓裁切和重定位纹理，近似透镜折射。不采样业务控件，也不处理全屏图像。
- **室外街道**：远近两层斜雨限制在橱窗外，独立的檐滴击中湿石板时溅开，波纹打散对应位置的路面倒影。落点、溅水和倒影使用同一段时序。
- 本版 ambient.riv 共 1,342,968 字节；SHA-256：ff8cb9d7dfb6101741c9518bf1e45a10d27f928a73e985b4e6c9689fe7117c60。换壁纸后必须重新校准窗框、檐口和落点，再重建 Rive，不能把这套轨迹直接盖到其他背景上。

### 交互特效

循环天气留在 Rive；以下事件反馈由 Flutter 的局部绘制负责，停用「皮肤动画」只关闭天气：

- **底栏触水**：按下时从指尖荡开双层涟漪，仍由 SDK 导航在抬手时处理选择。涟漪裁切在底栏内容区，不画进系统手势区。
- **橱窗点雨**：应用后点浏览页面背景右侧橱窗所在位置，会触发折光和溅水；内容仍按原规则响应。触发区按壁纸裁切后的坐标计算，不取决于某个按钮或列表项。皮肤详情仍提供日、夜静态预览。
- **滚动景深**：浏览列表时，窗上近景雨痕与静止远景发生少量相对位移，滚动结束复位；不移动壁纸、内容或播放器。

系统「减少动画」保留原生底栏反馈，关闭主题的交互特效。交互进度只重绘局部图层，不更新 Riverpod 配置或重建页面。

### 复用场景输入入口

内置皮肤可在 AppSkinPackage 声明可选的 AppSkinSceneInteraction。浏览壳的 AppSkinInputSurface 发送完成点按的全局逻辑坐标，不参加手势竞争；滑动、长按、取消不发送事件。未声明的皮肤不安装指针回调；系统减少动画时不挂载正式皮肤的交互效果。播放器、弹层的内容手势不通过浏览壳。

皮肤自己的构建器接收只读 taps，可决定触发区域、强度和 Flutter / Rive 渲染；只有需要折射时才启用 samplesWallpaper，复用已解码壁纸而不截图。棱镜雨巷只保留一个活动涟漪，采样范围限制在触点周围，动画结束不再请求帧。实际设备的耗电和帧时间仍需用 Profile 真机对照测量。

使用项目的 Flutter 测试工具选中以下导出用例（启用 run-skipped），其中选择缩略图应独立执行以保持固定字体基线：

- **export prism rain skin selection previews**：生成两张运行缩略图。
- **export immersive skin scenes for prism_rain**：生成日夜、两种界面风格的真实页面到 build/prism-rain/previews。
- **export prism rain ambient motion light / dark**：分别生成真实 Flutter 画面，390×844、30 fps，各 8 秒，输出到 build/prism-rain/motion-day 和 build/prism-rain/motion。预览是循环中的一个片段，不代表实际循环接缝，也不替代真机耗电、温升验证。
- **export prism rain interactions**：导出正式首页点雨、导航和滚动的实画面到 build/prism-rain/interactions。每段 32 帧，390×844 / 30 fps。

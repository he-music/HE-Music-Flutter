import 'package:material_ui/material_ui.dart';

import 'app_skin_models.dart';

@immutable
class AppSkinTheme extends ThemeExtension<AppSkinTheme> {
  const AppSkinTheme({
    required this.skinId,
    required this.config,
    required this.icons,
    required this.showContentBackground,
  });

  final String skinId;
  final AppSkinBrightnessConfig config;
  final AppSkinIconCatalog icons;
  final bool showContentBackground;

  /// Wallpaper playback controls share tint and opacity across UI styles.
  bool get usesTranslucentPlaybackSurfaces =>
      config.background.wallpaper.descriptor != null &&
      config.colors.scaffoldBackground.a == 0;

  // 统一让壁纸从底部控制表面透出；MiniPlayer 仍比导航保留更浓的底色。
  // 只缩放壁纸皮肤的配置透明度，纯色皮肤继续使用不透明表面。
  Color get miniPlayerBackgroundColor =>
      config.colors.fixedControlSurface.withValues(
        alpha: usesTranslucentPlaybackSurfaces
            ? config.surfaces.miniPlayerOpacity * 0.90
            : 1,
      );

  Color get navigationBackgroundColor =>
      config.colors.fixedControlSurface.withValues(
        alpha: usesTranslucentPlaybackSurfaces
            ? config.surfaces.navigationOpacity * 0.85
            : 1,
      );

  /// All page content cards use the same preference and skin opacity.
  Color get contentBackgroundColor {
    final surface = config.colors.scrollingContentSurface;
    return surface.withValues(
      alpha: showContentBackground
          ? surface.a * config.surfaces.scrollingContentOpacity
          : 0,
    );
  }

  @override
  AppSkinTheme copyWith({
    String? skinId,
    AppSkinBrightnessConfig? config,
    AppSkinIconCatalog? icons,
    bool? showContentBackground,
  }) {
    return AppSkinTheme(
      skinId: skinId ?? this.skinId,
      config: config ?? this.config,
      icons: icons ?? this.icons,
      showContentBackground:
          showContentBackground ?? this.showContentBackground,
    );
  }

  @override
  AppSkinTheme lerp(covariant AppSkinTheme? other, double t) {
    if (other == null) {
      return this;
    }
    return AppSkinTheme(
      skinId: t < 0.5 ? skinId : other.skinId,
      config: AppSkinBrightnessConfig.lerp(config, other.config, t),
      icons: t < 0.5 ? icons : other.icons,
      showContentBackground: t < 0.5
          ? showContentBackground
          : other.showContentBackground,
    );
  }
}

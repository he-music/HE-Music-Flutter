import 'package:material_ui/material_ui.dart';

import '../../config/app_theme_accent.dart';
import '../skin/app_skin_input.dart';
import '../skin/app_skin_models.dart';
import '../skin/prism_rain_touch_effect.dart';
import 'classic_skin.dart';

const _directory = 'assets/skins/prism_rain';

AppSkinPackage prismRainSkin() {
  final base = classicSkinForAccent(AppThemeAccent.graphite);
  return base.copyWith(
    metadata: AppSkinMetadata(
      id: 'prism_rain',
      nameKey: 'settings.skin.prism_rain.name',
      descriptionKey: 'settings.skin.prism_rain.description',
      allowsManualAccent: false,
      lightPreview: _image('preview_light.webp'),
      darkPreview: _image('preview_dark.webp'),
    ),
    light: _config(Brightness.light),
    dark: _config(Brightness.dark),
    sceneInteraction: const AppSkinSceneInteraction(
      samplesWallpaper: true,
      build: _buildRainInteraction,
    ),
    icons: base.icons.copyWith(
      overrides: {
        for (final entry in _icons.entries)
          entry.key: base.icons[entry.key]!.copyWith(
            asset: AppSkinAssetSlot.asset(
              AppSkinAssetDescriptor(
                path: '$_directory/icons/${entry.value}.svg',
                type: AppSkinAssetType.svg,
                themeColorSource: const Color(0xFF9061AE),
              ),
            ),
          ),
      },
    ),
  );
}

Widget _buildRainInteraction(BuildContext context, AppSkinSceneInput input) =>
    PrismRainTouchEffect(
      sceneTaps: input.taps,
      sceneImage: input.wallpaper,
      fit: input.fit,
      alignment: input.alignment,
      child: const SizedBox.expand(),
    );

AppSkinAssetSlot _image(String file) => AppSkinAssetSlot.asset(
  AppSkinAssetDescriptor(
    path: '$_directory/$file',
    type: AppSkinAssetType.rasterImage,
  ),
);

const _icons = <AppSkinIconRole, String>{
  AppSkinIconRole.navigationHome: 'home',
  AppSkinIconRole.navigationHomeSelected: 'home',
  AppSkinIconRole.navigationLibrary: 'record',
  AppSkinIconRole.navigationLibrarySelected: 'record',
  AppSkinIconRole.navigationMy: 'person',
  AppSkinIconRole.navigationMySelected: 'person',
  AppSkinIconRole.homePlaylist: 'record',
  AppSkinIconRole.myPlaylist: 'record',
  AppSkinIconRole.search: 'search',
  AppSkinIconRole.songSearchSameName: 'search',
  AppSkinIconRole.miniPlayerPlay: 'play',
  AppSkinIconRole.songPlay: 'play',
  AppSkinIconRole.batchPlay: 'play',
  AppSkinIconRole.miniPlayerPause: 'pause',
  AppSkinIconRole.miniPlayerQueue: 'queue',
  AppSkinIconRole.songFavorite: 'heart',
  AppSkinIconRole.myCollection: 'heart',
  AppSkinIconRole.settingsSkin: 'prism',
  AppSkinIconRole.settingsAppearance: 'prism',
  AppSkinIconRole.settingsSkinAnimation: 'prism',
};

AppSkinBrightnessConfig _config(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final glass = dark ? const Color(0xFF231837) : const Color(0xFFFDF1F5);
  final content = dark ? const Color(0xFF28203B) : const Color(0xFFF7EDF6);
  final primary = dark ? const Color(0xFFFFB8DB) : const Color(0xFF772655);
  final secondary = dark ? const Color(0xFF94F0E5) : const Color(0xFF075E60);
  final veil = dark ? const Color(0xFF120E2C) : const Color(0xFFFFF1F5);
  final scheme =
      ColorScheme.fromSeed(
        brightness: brightness,
        seedColor: const Color(0xFF9A4BAF),
      ).copyWith(
        primary: primary,
        onPrimary: dark ? const Color(0xFF4D1739) : Colors.white,
        primaryContainer: dark
            ? const Color(0xFF542D59)
            : const Color(0xFFF8D9EC),
        onPrimaryContainer: dark
            ? const Color(0xFFFFD9EE)
            : const Color(0xFF412036),
        secondary: secondary,
        onSecondary: dark ? const Color(0xFF003936) : Colors.white,
        tertiary: dark ? const Color(0xFFFFCB9E) : const Color(0xFF84451F),
        onTertiary: dark ? const Color(0xFF482400) : Colors.white,
        surface: glass,
        onSurface: dark ? const Color(0xFFFFF3FF) : const Color(0xFF24172F),
        onSurfaceVariant: dark
            ? const Color(0xFFDED0EB)
            : const Color(0xFF503C57),
        surfaceContainer: content,
        surfaceContainerHigh: dark
            ? const Color(0xFF39294C)
            : const Color(0xFFF1E2F0),
        outlineVariant: dark
            ? const Color(0xFF73577F)
            : const Color(0xFFD6B2CA),
      );
  const alignment = Alignment(0, -0.12);
  return AppSkinBrightnessConfig(
    sheetMotif: AppSkinSheetMotif.prismRain,
    colorScheme: scheme,
    colors: AppSkinColors(
      scaffoldBackground: Colors.transparent,
      canvasBackground: Colors.transparent,
      wallpaperFallback: glass,
      backgroundOverlay: Colors.transparent,
      cardBackground: content.withValues(alpha: dark ? 0.68 : 0.74),
      inputBackground: glass.withValues(alpha: 0.88),
      navigationBackground: glass.withValues(alpha: 0.65),
      navigationIndicator: primary.withValues(alpha: dark ? 0.20 : 0.16),
      bottomSheetBackground: glass,
      dialogBackground: glass,
      divider: scheme.outlineVariant.withValues(alpha: 0.62),
      snackBarBackground: const Color(0xFF3C2548),
      fixedControlSurface: glass,
      scrollingContentSurface: content,
      border: scheme.outlineVariant.withValues(alpha: 0.65),
      selectionIndicator: primary,
      shadow: const Color(0xFF190F2C),
    ),
    surfaces: AppSkinSurfaces(
      searchOpacity: 0.88,
      miniPlayerOpacity: dark ? 0.76 : 0.84,
      navigationOpacity: dark ? 0.69 : 0.74,
      scrollingContentOpacity: dark ? 0.68 : 0.74,
      bottomSheetOpacity: 1,
    ),
    geometry: const AppSkinGeometry(
      controlRadius: 18,
      cardRadius: 16,
      bottomSheetRadius: 28,
      blurSigma: 9,
      borderWidth: 0.85,
      shadowOpacity: 0.14,
      shadowBlurRadius: 14,
      shadowOffset: Offset(0, 4),
      showNavigationIndicatorPill: true,
    ),
    background: AppSkinBackgroundConfig(
      wallpaper: _image(dark ? 'wallpaper_dark.webp' : 'wallpaper_light.webp'),
      animation: AppSkinAnimationDescriptor.rive(
        asset: const AppSkinAssetDescriptor(
          path: '$_directory/ambient.riv',
          type: AppSkinAssetType.rive,
        ),
        artboard: dark ? 'PrismRainNight' : 'PrismRainDay',
        stateMachine: 'AmbientLoop',
        fit: BoxFit.cover,
        alignment: alignment,
        opacity: 1,
      ),
      fit: BoxFit.cover,
      alignment: alignment,
      overlayColor: Colors.transparent,
      readingGradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          veil.withValues(alpha: dark ? 0.57 : 0.84),
          veil.withValues(alpha: dark ? 0.38 : 0.71),
          veil.withValues(alpha: dark ? 0.18 : 0.42),
          veil.withValues(alpha: dark ? 0.20 : 0.28),
        ],
        stops: const [0, 0.28, 0.68, 1],
      ),
    ),
  );
}

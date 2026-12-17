import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_skin_asset_resolver.dart';
import 'app_skin_input.dart';
import 'app_skin_models.dart';
import 'app_skin_rive_animation.dart';
import 'app_skin_theme.dart';

import '../app_ui_theme.dart';

/// 保留 classic 的页面装饰；透明页面由根背景层统一承载视觉。
class AppSkinLegacyPageBackground extends StatelessWidget {
  const AppSkinLegacyPageBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final skinTheme = Theme.of(context).extension<AppSkinTheme>();
    final scaffoldBackground = skinTheme?.config.colors.scaffoldBackground;
    if (scaffoldBackground != null && scaffoldBackground.a == 0) {
      return const SizedBox.shrink();
    }
    return child;
  }
}

class AppSkinBackgroundLayer extends StatefulWidget {
  const AppSkinBackgroundLayer({
    required this.skin,
    required this.enableAnimation,
    this.assetResolver,
    this.taps,
    super.key,
  });

  final AppSkinPackage skin;
  final bool enableAnimation;
  final AppSkinAssetResolver? assetResolver;
  final ValueListenable<AppSkinSceneTap?>? taps;

  @override
  State<AppSkinBackgroundLayer> createState() => _AppSkinBackgroundLayerState();
}

class _AppSkinBackgroundLayerState extends State<AppSkinBackgroundLayer> {
  late AppSkinAssetResolver _assetResolver;
  AppSkinAssetDescriptor? _activeWallpaper;
  Future<MemoryImage?>? _wallpaperLoad;

  @override
  void initState() {
    super.initState();
    _assetResolver = widget.assetResolver ?? BundledAppSkinAssetResolver();
  }

  @override
  void didUpdateWidget(covariant AppSkinBackgroundLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetResolver != widget.assetResolver) {
      _assetResolver = widget.assetResolver ?? BundledAppSkinAssetResolver();
      _activeWallpaper = null;
      _wallpaperLoad = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.skin.configFor(Theme.of(context).brightness);
    final descriptor = config.background.wallpaper.descriptor;
    final animation = config.background.animation;
    final hasVisualBackground =
        descriptor != null || animation.supportsAnimation;
    final minimumOverlay = Theme.of(context).brightness == Brightness.dark
        ? 0.36
        : 0.30;
    final existingOverlay = config.background.overlayColor.a;
    final veilOpacity =
        AppUiTheme.usesCupertino(context) &&
            hasVisualBackground &&
            config.background.readingGradient == null &&
            existingOverlay < minimumOverlay
        ? (minimumOverlay - existingOverlay) / (1 - existingOverlay)
        : 0.0;
    _synchronizeWallpaper(descriptor);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: Stack(
            key: const ValueKey<String>('app-skin-background'),
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(
                key: const ValueKey<String>('app-skin-background-fallback'),
                color: config.colors.wallpaperFallback,
              ),
              if (_wallpaperLoad != null)
                FutureBuilder<MemoryImage?>(
                  future: _wallpaperLoad,
                  builder: (context, snapshot) {
                    final imageProvider = snapshot.data;
                    if (imageProvider == null) {
                      return const SizedBox.shrink();
                    }
                    final wallpaper = Image(
                      image: imageProvider,
                      key: const ValueKey<String>('app-skin-wallpaper'),
                      fit: config.background.fit,
                      alignment: config.background.alignment,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    );
                    return wallpaper;
                  },
                ),
              if (config.background.overlayColor.a > 0)
                ColoredBox(
                  key: const ValueKey<String>('app-skin-background-overlay'),
                  color: config.background.overlayColor,
                ),
              if (config.visualStyle == AppSkinVisualStyle.woodland)
                DecoratedBox(
                  key: const ValueKey('woodland-reading-gradient'),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: Theme.of(context).brightness == Brightness.dark
                          ? const [Color(0x70061F1E), Color(0x00061F1E)]
                          : const [Color(0xB8F6F1D9), Color(0x00F6F1D9)],
                      stops: const [0, 0.24],
                    ),
                  ),
                ),
              if (config.background.readingGradient case final gradient?)
                DecoratedBox(
                  key: const ValueKey('app-skin-reading-gradient'),
                  decoration: BoxDecoration(gradient: gradient),
                ),
              if (animation case AppSkinRiveAnimationDescriptor())
                AppSkinRiveAnimation(
                  descriptor: animation,
                  assetResolver: _assetResolver,
                  enabled: widget.enableAnimation,
                ),
              if (veilOpacity > 0)
                ColoredBox(
                  key: const ValueKey<String>('app-skin-reading-veil'),
                  color: config.colorScheme.surface.withValues(
                    alpha: veilOpacity,
                  ),
                ),
              if ((widget.taps, widget.skin.sceneInteraction) case (
                final taps?,
                final interaction?,
              ))
                FutureBuilder<MemoryImage?>(
                  future: interaction.samplesWallpaper ? _wallpaperLoad : null,
                  builder: (context, snapshot) => _SceneInteractionLayer(
                    key: ValueKey(widget.skin.metadata.id),
                    provider: interaction.samplesWallpaper
                        ? snapshot.data
                        : null,
                    interaction: interaction,
                    config: config.background,
                    taps: taps,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _synchronizeWallpaper(AppSkinAssetDescriptor? descriptor) {
    if (_activeWallpaper == descriptor) {
      return;
    }
    _activeWallpaper = descriptor;
    _wallpaperLoad = descriptor == null ? null : _loadWallpaper(descriptor);
  }

  Future<MemoryImage?> _loadWallpaper(AppSkinAssetDescriptor descriptor) async {
    final result = await _assetResolver.load(descriptor);
    if (result is! AppSkinAssetLoadSuccess) {
      return null;
    }
    final bytes = result.bytes;
    return MemoryImage(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  }
}

class _SceneInteractionLayer extends StatefulWidget {
  const _SceneInteractionLayer({
    required this.provider,
    required this.interaction,
    required this.config,
    required this.taps,
    super.key,
  });

  final ImageProvider? provider;
  final AppSkinSceneInteraction interaction;
  final AppSkinBackgroundConfig config;
  final ValueListenable<AppSkinSceneTap?> taps;

  @override
  State<_SceneInteractionLayer> createState() => _SceneInteractionLayerState();
}

class _SceneInteractionLayerState extends State<_SceneInteractionLayer> {
  ImageInfo? _wallpaper;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _connect();
  }

  @override
  void didUpdateWidget(covariant _SceneInteractionLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.provider != oldWidget.provider) _connect();
  }

  void _connect() {
    // The displayed wallpaper and the effect resolve the same provider/key.
    final stream = widget.provider?.resolve(
      createLocalImageConfiguration(context),
    );
    if (stream?.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream;
    _wallpaper?.dispose();
    _wallpaper = null;
    _stream?.addListener(_listener);
  }

  void _onImage(ImageInfo image, bool synchronous) {
    _wallpaper?.dispose();
    if (synchronous) {
      _wallpaper = image;
    } else {
      setState(() => _wallpaper = image);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _wallpaper?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: widget.interaction.build(
      context,
      AppSkinSceneInput(
        taps: widget.taps,
        wallpaper: _wallpaper?.image,
        fit: widget.config.fit,
        alignment: widget.config.alignment,
      ),
    ),
  );
}

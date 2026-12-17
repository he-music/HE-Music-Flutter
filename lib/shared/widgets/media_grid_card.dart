import 'package:material_ui/material_ui.dart';

import '../../app/theme/skin/app_skin_surface.dart';
import 'app_artwork_frame.dart';
import 'app_network_image.dart';
import '../utils/compact_number_formatter.dart';

const _mediaGridCardRadius = 14.0;
const _mediaGridOverlayFontSize = 10.0;
const _mediaGridCardPadding = 4.0;

double _singleLineTextHeight({
  required String text,
  required TextStyle? style,
  required TextScaler textScaler,
  required TextDirection textDirection,
  required double maxWidth,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textScaler: textScaler,
    textDirection: textDirection,
  )..layout(maxWidth: maxWidth);
  final height = painter.height;
  painter.dispose();
  return height;
}

enum MediaGridCardKind { album, playlist }

class MediaGridCard extends StatelessWidget {
  const MediaGridCard({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    this.caption,
    this.playCount,
    this.selected = false,
    this.showCenterPlayIcon = false,
    this.overlayText = false,
    required this.onTap,
    super.key,
  });

  final MediaGridCardKind kind;
  final String title;
  final String subtitle;
  final String coverUrl;
  final String? caption;
  final String? playCount;
  final bool selected;
  final bool showCenterPlayIcon;
  final bool overlayText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final showSubtitle = subtitle.trim().isNotEmpty;
    final showCaption = (caption ?? '').trim().isNotEmpty;
    final selectedBackground = theme.colorScheme.primaryContainer.withValues(
      alpha: 0.3,
    );
    final selectedBorder = theme.colorScheme.primary.withValues(alpha: 0.4);
    return AppSkinContentSurface(
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(
            _mediaGridCardRadius + _mediaGridCardPadding,
          ),
          color: selected ? selectedBackground : Colors.transparent,
          border: selected
              ? Border.all(color: selectedBorder)
              : Border.all(color: Colors.transparent),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(
              _mediaGridCardRadius + _mediaGridCardPadding,
            ),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(_mediaGridCardPadding),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScaler = MediaQuery.textScalerOf(context);
                  final textDirection = Directionality.of(context);
                  final titleStyle = theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    color: selected ? theme.colorScheme.primary : null,
                  );
                  final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.2,
                  );
                  final captionStyle = theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  );
                  final textHeight = overlayText
                      ? 0.0
                      : _singleLineTextHeight(
                              text: title,
                              style: titleStyle,
                              textScaler: textScaler,
                              textDirection: textDirection,
                              maxWidth: constraints.maxWidth,
                            ) +
                            (showSubtitle
                                ? 3.0 +
                                      _singleLineTextHeight(
                                        text: subtitle,
                                        style: subtitleStyle,
                                        textScaler: textScaler,
                                        textDirection: textDirection,
                                        maxWidth: constraints.maxWidth,
                                      )
                                : 0.0) +
                            (showCaption
                                ? 3.0 +
                                      _singleLineTextHeight(
                                        text: caption!,
                                        style: captionStyle,
                                        textScaler: textScaler,
                                        textDirection: textDirection,
                                        maxWidth: constraints.maxWidth,
                                      )
                                : 0.0) +
                            6.0;
                  final coverSide = constraints.maxHeight.isFinite
                      ? (constraints.maxHeight - textHeight).clamp(
                          0.0,
                          constraints.maxWidth,
                        )
                      : constraints.maxWidth;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SizedBox(
                        width: coverSide,
                        height: coverSide,
                        child: Stack(
                          children: <Widget>[
                            Positioned.fill(
                              child: AppArtworkFrame(
                                borderRadius: BorderRadius.circular(
                                  _mediaGridCardRadius,
                                ),
                                child: _MediaGridCover(
                                  url: coverUrl,
                                  kind: kind,
                                ),
                              ),
                            ),
                            if (overlayText)
                              const Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(_mediaGridCardRadius),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: <Color>[
                                        Colors.transparent,
                                        Color(0x16000000),
                                        Color(0xD9000000),
                                      ],
                                      stops: <double>[0.42, 0.62, 1],
                                    ),
                                  ),
                                ),
                              ),
                            if (showCenterPlayIcon)
                              Positioned.fill(
                                child: Center(
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.45,
                                      ),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.graphic_eq_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            if ((playCount ?? '').trim().isNotEmpty)
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.42),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        formatCompactPlayCount(
                                          playCount!,
                                          locale,
                                        ),
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w500,
                                              fontSize:
                                                  _mediaGridOverlayFontSize,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (overlayText)
                              Align(
                                alignment: Alignment.bottomLeft,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    9,
                                    8,
                                    9,
                                    9,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              height: 1.1,
                                            ),
                                      ),
                                      if (showSubtitle) ...<Widget>[
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: Colors.white.withValues(
                                                  alpha: 0.82,
                                                ),
                                                fontSize: 11,
                                                height: 1.1,
                                              ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!overlayText) const SizedBox(height: 6),
                      if (!overlayText)
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      if (!overlayText && showSubtitle) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: subtitleStyle,
                        ),
                      ],
                      if (!overlayText && showCaption) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          caption!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: captionStyle,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaGridCover extends StatelessWidget {
  const _MediaGridCover({required this.url, required this.kind});

  final String url;
  final MediaGridCardKind kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAlbum = kind == MediaGridCardKind.album;
    final fallback = Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.72),
      alignment: Alignment.center,
      child: Icon(
        isAlbum ? Icons.album_rounded : Icons.queue_music_rounded,
        size: isAlbum ? 28 : 24,
        color: theme.hintColor,
      ),
    );
    if (url.trim().isEmpty) {
      return fallback;
    }
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        AppNetworkImage(
          url: url,
          fit: BoxFit.cover,
          cacheWidth: 420,
          filterQuality: FilterQuality.low,
          fallback: fallback,
        ),
        if (!isAlbum)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.16),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

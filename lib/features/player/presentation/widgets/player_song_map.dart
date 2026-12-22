import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/player/app_player_scene_palette.dart';
import '../../domain/song_map.dart';

class PlayerSongMap extends StatefulWidget {
  const PlayerSongMap({
    super.key,
    required this.terrain,
    required this.position,
    required this.duration,
    required this.enabled,
    required this.onSeek,
    required this.title,
    required this.sectionLabel,
  });

  final SongMapTerrain terrain;
  final ValueListenable<Duration> position;
  final Duration duration;
  final bool enabled;
  final Future<void> Function(Duration) onSeek;
  final String title;
  final String Function(SongMapKind) sectionLabel;

  @override
  State<PlayerSongMap> createState() => _PlayerSongMapState();
}

typedef _SongMapTimes = ({int elapsed, int increased, int decreased});

class _PlayerSongMapState extends State<PlayerSongMap> {
  final _focus = FocusNode();
  final _paths = _TerrainPaths();
  final _played = ValueNotifier<double?>(null);
  final _times = ValueNotifier<_SongMapTimes>((
    elapsed: 0,
    increased: 0,
    decreased: 0,
  ));
  double? _preview;
  double? _hover;
  bool _dragging = false;
  bool _showFocus = false;
  int _seekRevision = 0;

  int get _duration => widget.duration.inMilliseconds;
  bool get _enabled => widget.enabled && _duration > 0;
  double get _position => _duration <= 0
      ? 0
      : (widget.position.value.inMilliseconds / _duration).clamp(0.0, 1.0);
  int _millis(double fraction) =>
      (fraction.clamp(0.0, 1.0) * _duration).round();

  void _updatePosition() {
    final fraction = _preview ?? _position;
    _played.value = _duration > 0 ? fraction : null;
    _times.value = (
      elapsed: _millis(fraction) ~/ 1000,
      increased: _millis(_step(5000)) ~/ 1000,
      decreased: _millis(_step(-5000)) ~/ 1000,
    );
  }

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_updatePosition);
    _updatePosition();
  }

  @override
  void didUpdateWidget(PlayerSongMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      oldWidget.position.removeListener(_updatePosition);
      widget.position.addListener(_updatePosition);
    }
    if (oldWidget.duration != widget.duration || !widget.enabled) {
      _seekRevision++;
      _preview = _hover = null;
      _dragging = false;
    }
    _updatePosition();
  }

  @override
  void dispose() {
    widget.position.removeListener(_updatePosition);
    _played.dispose();
    _times.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _commit(double fraction) async {
    if (!_enabled) return;
    final revision = ++_seekRevision;
    setState(() {
      _dragging = false;
      _preview = fraction;
    });
    _updatePosition();
    try {
      await widget.onSeek(Duration(milliseconds: _millis(fraction)));
    } finally {
      if (mounted && revision == _seekRevision) {
        setState(() => _preview = null);
        _updatePosition();
      }
    }
  }

  double _step(int milliseconds) =>
      ((_preview ?? _position) + milliseconds / math.max(1, _duration)).clamp(
        0.0,
        1.0,
      );

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_enabled || _dragging || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final fraction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.arrowDown => _step(-5000),
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.arrowUp => _step(5000),
      LogicalKeyboardKey.home => 0.0,
      LogicalKeyboardKey.end => 1.0,
      _ => null,
    };
    if (fraction == null) return KeyEventResult.ignored;
    _commit(fraction);
    return KeyEventResult.handled;
  }

  void _cancelDrag() {
    if (!_dragging) return;
    setState(() {
      _preview = null;
      _dragging = false;
    });
    _updatePosition();
  }

  Widget _surface(Color accent, Color foreground, PlayerScenePalette? palette) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double fractionAt(double x) =>
            width <= 0 ? 0 : (x / width).clamp(0.0, 1.0);
        final inspect = _preview ?? _hover;
        final milliseconds = inspect == null ? null : _millis(inspect);
        final section = milliseconds == null
            ? null
            : widget.terrain.sectionAt(milliseconds);
        final panelWidth = math.min(width, 204.0);
        return MouseRegion(
          cursor: _enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onHover: _enabled
              ? (event) {
                  final fraction = fractionAt(event.localPosition.dx);
                  if (_hover != fraction) setState(() => _hover = fraction);
                }
              : null,
          onExit: (_) {
            if (_hover != null) setState(() => _hover = null);
          },
          child: Listener(
            // An accepted Flutter drag reports onEnd even for PointerCancelEvent.
            onPointerCancel: (_) => _cancelDrag(),
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTapUp: _enabled
                  ? (details) {
                      _focus.requestFocus();
                      _commit(fractionAt(details.localPosition.dx));
                    }
                  : null,
              onHorizontalDragStart: _enabled
                  ? (details) {
                      _focus.requestFocus();
                      setState(() {
                        _seekRevision++;
                        _dragging = true;
                        _preview = fractionAt(details.localPosition.dx);
                      });
                      _updatePosition();
                    }
                  : null,
              onHorizontalDragUpdate: _enabled
                  ? (details) {
                      if (_dragging) {
                        setState(
                          () => _preview = fractionAt(details.localPosition.dx),
                        );
                        _updatePosition();
                      }
                    }
                  : null,
              onHorizontalDragEnd: _enabled
                  ? (details) {
                      if (_dragging) {
                        _commit(fractionAt(details.localPosition.dx));
                      }
                    }
                  : null,
              onHorizontalDragCancel: _enabled ? _cancelDrag : null,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _SongMapLandscapePainter(
                        paths: _paths,
                        terrain: widget.terrain,
                        foreground: foreground,
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _SongMapPositionPainter(
                        paths: _paths,
                        terrain: widget.terrain,
                        played: _played,
                        accent: accent,
                        focused: _showFocus,
                      ),
                    ),
                  ),
                  if (_enabled && inspect != null && milliseconds != null)
                    Positioned(
                      left: (inspect * width - panelWidth / 2).clamp(
                        0.0,
                        width - panelWidth,
                      ),
                      bottom: 33,
                      width: panelWidth,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: _Inspector(
                            time: _formatTime(milliseconds ~/ 1000),
                            section: section == null || !section.showLabel
                                ? null
                                : widget.sectionLabel(section.kind),
                            lyric: section?.firstLine,
                            surface:
                                palette?.surfaceDeep ?? const Color(0xff202124),
                            foreground: foreground,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = PlayerScenePalette.maybeOf(context);
    final accent = palette?.accent ?? Colors.white;
    final foreground = palette?.foreground ?? Colors.white;
    final timeStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: palette?.secondaryForeground ?? Colors.white70,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final endTime = Text(_formatTime(_duration ~/ 1000), style: timeStyle);
    return ValueListenableBuilder<_SongMapTimes>(
      valueListenable: _times,
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _onKey,
        child: FocusableActionDetector(
          enabled: _enabled,
          focusNode: _focus,
          onShowFocusHighlight: (show) => setState(() => _showFocus = show),
          child: SizedBox(
            height: 44,
            child: _surface(accent, foreground, palette),
          ),
        ),
      ),
      builder: (context, times, surface) {
        final time = _formatTime(times.elapsed);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              slider: true,
              enabled: _enabled,
              label: widget.title,
              value: time,
              increasedValue: _enabled ? _formatTime(times.increased) : null,
              decreasedValue: _enabled ? _formatTime(times.decreased) : null,
              onIncrease: _enabled ? () => _commit(_step(5000)) : null,
              onDecrease: _enabled ? () => _commit(_step(-5000)) : null,
              child: surface,
            ),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(time, style: timeStyle),
                  endTime,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Inspector extends StatelessWidget {
  const _Inspector({
    required this.time,
    required this.section,
    required this.lyric,
    required this.surface,
    required this.foreground,
  });

  final String time;
  final String? section;
  final String? lyric;
  final Color surface;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: foreground);
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: foreground.withValues(alpha: 0.2)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                section == null ? time : '$time · $section',
                style: text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (lyric != null)
                Text(
                  lyric!,
                  style: text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatTime(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = (seconds % 60).toString().padLeft(2, '0');
  return minutes < 60
      ? '$minutes:$rest'
      : '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:$rest';
}

class _TerrainPaths {
  static double baseline(Size size) => size.height - 5;

  SongMapTerrain? _terrain;
  Size? _size;
  late List<Offset> _points;
  late Path ridge;
  late Path fill;

  void update(SongMapTerrain terrain, Size size) {
    if (identical(terrain, _terrain) && size == _size) return;
    _terrain = terrain;
    _size = size;
    _points = [
      for (final knot in terrain.knots)
        Offset(
          knot.x * size.width,
          baseline(size) - knot.height * (size.height - 9),
        ),
    ];
    var previous = _points.first;
    ridge = Path()..moveTo(previous.dx, previous.dy);
    for (final next in _points.skip(1)) {
      final dx = (next.dx - previous.dx) / 3;
      ridge.cubicTo(
        previous.dx + dx,
        previous.dy,
        next.dx - dx,
        next.dy,
        next.dx,
        next.dy,
      );
      previous = next;
    }
    fill = Path.from(ridge)
      ..lineTo(size.width, baseline(size))
      ..lineTo(0, baseline(size))
      ..close();
  }

  double ridgeY(double x) {
    if (x <= _points.first.dx) return _points.first.dy;
    if (x >= _points.last.dx) return _points.last.dy;
    var left = 0;
    var right = _points.length - 1;
    while (right - left > 1) {
      final middle = (left + right) ~/ 2;
      if (x < _points[middle].dx) {
        right = middle;
      } else {
        left = middle;
      }
    }
    final start = _points[left];
    final end = _points[right];
    final t = (x - start.dx) / (end.dx - start.dx);
    // The ridge cubic has evenly spaced x controls and flat end tangents.
    return lerpDouble(start.dy, end.dy, t * t * (3 - 2 * t))!;
  }
}

class _SongMapLandscapePainter extends CustomPainter {
  const _SongMapLandscapePainter({
    required this.paths,
    required this.terrain,
    required this.foreground,
  });

  final _TerrainPaths paths;
  final SongMapTerrain terrain;
  final Color foreground;

  @override
  void paint(Canvas canvas, Size size) {
    paths.update(terrain, size);
    canvas.drawPath(
      paths.fill,
      Paint()..color = foreground.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      paths.ridge,
      Paint()
        ..color = foreground.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(_SongMapLandscapePainter oldDelegate) =>
      terrain != oldDelegate.terrain || foreground != oldDelegate.foreground;
}

class _SongMapPositionPainter extends CustomPainter {
  _SongMapPositionPainter({
    required this.paths,
    required this.terrain,
    required this.played,
    required this.accent,
    required this.focused,
  }) : super(repaint: played);

  final _TerrainPaths paths;
  final SongMapTerrain terrain;
  final ValueListenable<double?> played;
  final Color accent;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    paths.update(terrain, size);
    final fraction = played.value;
    final x = (fraction ?? 0) * size.width;
    final paint = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    if (x > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, x, size.height));
      canvas.drawPath(
        paths.fill,
        paint..color = accent.withValues(alpha: 0.30),
      );
      canvas.drawPath(paths.ridge, line..color = accent);
      canvas.restore();
    }
    if (fraction != null) {
      canvas.drawCircle(Offset(x, paths.ridgeY(x)), 3, paint..color = accent);
    }
    if (focused) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(5),
        ),
        line..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_SongMapPositionPainter oldDelegate) =>
      terrain != oldDelegate.terrain ||
      played != oldDelegate.played ||
      accent != oldDelegate.accent ||
      focused != oldDelegate.focused;
}

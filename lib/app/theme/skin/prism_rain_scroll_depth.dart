import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Listens only to browsing surfaces that opt in, never to modal/player lists.
class PrismRainScrollScene extends StatefulWidget {
  const PrismRainScrollScene({
    required this.enabled,
    required this.alignment,
    required this.background,
    required this.child,
    super.key,
  });

  final bool enabled;
  final Alignment alignment;
  final Widget background;
  final Widget child;

  @override
  State<PrismRainScrollScene> createState() => _PrismRainScrollSceneState();
}

class _PrismRainScrollSceneState extends State<PrismRainScrollScene>
    with SingleTickerProviderStateMixin {
  AnimationController? _shift;
  bool _animationsAllowed = false;

  bool get _active => widget.enabled && _animationsAllowed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animationsAllowed =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    _updateShift();
  }

  @override
  void didUpdateWidget(covariant PrismRainScrollScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateShift();
  }

  void _updateShift() {
    if (_active) {
      _shift ??= AnimationController.unbounded(vsync: this);
    } else {
      _shift?.value = 0;
    }
  }

  @override
  void dispose() {
    _shift?.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification event, AnimationController shift) {
    // Home's vertical list lives inside a horizontal PageView (depth 1).
    if (event.depth > 1 || event.metrics.axis != Axis.vertical) return false;
    switch (event) {
      case ScrollStartNotification():
        shift.stop();
      case ScrollUpdateNotification(scrollDelta: final delta?) when delta != 0:
        final direction = event.metrics.axisDirection == AxisDirection.up
            ? -1
            : 1;
        // Amount of travel is expressed in logical pixels, not a percentage
        // of a screen or of the list's content height.
        shift.value = (shift.value - delta * direction * 0.062)
            .clamp(-7, 7)
            .toDouble();
      case ScrollEndNotification() when shift.value != 0:
        shift.animateTo(
          0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      default:
        break;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final shift = _active ? _shift : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.background,
        if (shift != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const ValueKey('prism-rain-scroll-depth'),
                  painter: _WindowDepthPainter(
                    shift,
                    alignment: widget.alignment,
                    dark: Theme.of(context).brightness == Brightness.dark,
                  ),
                ),
              ),
            ),
          ),
        _ScrollDepthScope(
          key: const ValueKey('skin-scene-content'),
          onScroll: shift == null ? null : (event) => _onScroll(event, shift),
          child: widget.child,
        ),
      ],
    );
  }
}

/// Use at the shell's scroll viewport so scroll input never becomes app state.
class PrismRainScrollContent extends StatelessWidget {
  const PrismRainScrollContent({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: context
            .dependOnInheritedWidgetOfExactType<_ScrollDepthScope>()
            ?.onScroll,
        child: child,
      );
}

class _ScrollDepthScope extends InheritedWidget {
  const _ScrollDepthScope({
    required this.onScroll,
    required super.child,
    super.key,
  });

  final NotificationListenerCallback<ScrollNotification>? onScroll;

  @override
  bool updateShouldNotify(_ScrollDepthScope oldWidget) =>
      oldWidget.onScroll != onScroll;
}

class _WindowDepthPainter extends CustomPainter {
  _WindowDepthPainter(this.shift, {required this.alignment, required this.dark})
    : super(repaint: shift);

  final Animation<double> shift;
  final Alignment alignment;
  final bool dark;

  // These glancing tracks follow the artwork's curved window panes, not the
  // screen edges. The exterior, including its Rive reflection, never moves.
  static const _artSize = Size(720, 1560);
  static const _tracks = <(Offset, Offset, Offset)>[
    (Offset(544, 396), Offset(522, 440), Offset(537, 503)),
    (Offset(588, 480), Offset(580, 523), Offset(591, 592)),
    (Offset(644, 352), Offset(626, 428), Offset(645, 529)),
    (Offset(608, 580), Offset(598, 639), Offset(614, 708)),
    (Offset(562, 589), Offset(554, 628), Offset(566, 668)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final pixels = shift.value;
    if (pixels.abs() < 0.12 || size.isEmpty) return;
    final fitted = applyBoxFit(BoxFit.cover, _artSize, size);
    final source = alignment.inscribe(fitted.source, Offset.zero & _artSize);
    final scale = fitted.destination.width / source.width;
    final strength = (pixels.abs() / 7).clamp(0.0, 1.0);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(-source.left * scale, -source.top * scale);
    canvas.scale(scale);
    for (final (index, track) in _tracks.indexed) {
      final (top, turn, bottom) = track;
      final slide = pixels * (index.isEven ? 1 : .72) / scale;
      final from = top.translate(0, slide);
      final to = bottom.translate(0, slide);
      final tint = dark
          ? (index.isEven ? const Color(0xFFFFC49D) : const Color(0xFFCBADFF))
          : (index.isEven ? const Color(0xFFFFFAF0) : const Color(0xFF845D9B));
      final trail = Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(turn.dx, turn.dy + slide, to.dx, to.dy);
      final shine = Paint()
        ..strokeWidth = index.isEven ? 3.1 : 2.1
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          from,
          to,
          [
            tint.withValues(alpha: 0),
            tint.withValues(alpha: strength * (dark ? .77 : .63)),
            tint.withValues(alpha: 0),
          ],
          const [0, .69, 1],
        );
      canvas.drawPath(trail, shine);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WindowDepthPainter oldDelegate) =>
      oldDelegate.shift != shift ||
      oldDelegate.dark != dark ||
      oldDelegate.alignment != alignment;
}

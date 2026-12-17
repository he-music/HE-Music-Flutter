import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'app_skin_input.dart';

/// Observes presses without competing with the SDK navigation gestures.
/// In the browsing scene [sceneImage] provides the artwork for a local lens.
class PrismRainTouchEffect extends StatefulWidget {
  const PrismRainTouchEffect({
    required this.child,
    this.bottomInset = 0,
    this.sceneImage,
    this.sceneTaps,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    super.key,
  });

  final Widget child;
  final double bottomInset;
  final ui.Image? sceneImage;
  final ValueListenable<AppSkinSceneTap?>? sceneTaps;
  final BoxFit fit;
  final Alignment alignment;

  @override
  State<PrismRainTouchEffect> createState() => _PrismRainTouchEffectState();
}

class _PrismRainTouchEffectState extends State<PrismRainTouchEffect>
    with SingleTickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this);
  final _origin = ValueNotifier<Offset?>(null);
  bool _reduced = false;
  bool get _isScene => widget.sceneTaps != null;

  @override
  void initState() {
    super.initState();
    widget.sceneTaps?.addListener(_onSceneTap);
  }

  @override
  void didUpdateWidget(covariant PrismRainTouchEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sceneTaps != widget.sceneTaps) {
      oldWidget.sceneTaps?.removeListener(_onSceneTap);
      widget.sceneTaps?.addListener(_onSceneTap);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled;
    if (_reduced == reduced) return;
    _reduced = reduced;
    _origin.value = null;
    _progress.value = 1;
  }

  @override
  void dispose() {
    widget.sceneTaps?.removeListener(_onSceneTap);
    _progress.dispose();
    _origin.dispose();
    super.dispose();
  }

  void _press(Offset origin) {
    final size = context.size;
    if (size == null ||
        origin.dy >= size.height - widget.bottomInset ||
        _reduced) {
      return;
    }
    _origin.value = origin;
    _progress.duration = Duration(milliseconds: _isScene ? 720 : 440);
    _progress.forward(from: 0);
  }

  void _onSceneTap() {
    final box = context.findRenderObject();
    final tap = widget.sceneTaps?.value;
    final image = widget.sceneImage;
    if (tap == null ||
        image == null ||
        box is! RenderBox ||
        !box.hasSize ||
        box.size.isEmpty) {
      return;
    }
    final point = box.globalToLocal(tap.position);
    final artSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(widget.fit, artSize, box.size);
    final destination = widget.alignment.inscribe(
      fitted.destination,
      Offset.zero & box.size,
    );
    if (!destination.contains(point)) return;
    final source = widget.alignment.inscribe(
      fitted.source,
      Offset.zero & artSize,
    );
    final relative = point - destination.topLeft;
    final inImage = Offset(
      (source.left + relative.dx / destination.width * source.width) /
          artSize.width,
      (source.top + relative.dy / destination.height * source.height) /
          artSize.height,
    );
    // The shop decides which part of the artwork responds. Input is not
    // filtered against the widgets painted in front of the scene.
    if (const Rect.fromLTRB(.65, .16, .99, .53).contains(inImage)) {
      _press(point);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced) return widget.child;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final layers = Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                key: ValueKey(
                  _isScene ? 'prism-rain-scene-touch' : 'prism-rain-nav-touch',
                ),
                painter: _TouchPainter(
                  progress: _progress,
                  origin: _origin,
                  scene: _isScene,
                  bottomInset: widget.bottomInset,
                  alignment: widget.alignment,
                  fit: widget.fit,
                  sceneImage: widget.sceneImage,
                  light: dark
                      ? const Color(0xFFFFE2B4)
                      : const Color(0xFFFFF6E2),
                  tint: dark ? colors.secondary : colors.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (_isScene) return layers;
    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kPrimaryButton) _press(event.localPosition);
      },
      child: layers,
    );
  }
}

class _TouchPainter extends CustomPainter {
  _TouchPainter({
    required this.progress,
    required this.origin,
    required this.scene,
    required this.bottomInset,
    required this.alignment,
    required this.fit,
    required this.sceneImage,
    required this.light,
    required this.tint,
  }) : super(repaint: Listenable.merge([progress, origin]));

  final Animation<double> progress;
  final ValueListenable<Offset?> origin;
  final bool scene;
  final double bottomInset;
  final Alignment alignment;
  final BoxFit fit;
  final ui.Image? sceneImage;
  final Color light;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    final point = origin.value;
    final t = progress.value;
    if (point == null || t >= 1) return;
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, 0, size.width, math.max(0, size.height - bottomInset)),
    );
    final radius = 6 + (scene ? 62 : 76) * Curves.easeOutCubic.transform(t);
    final opacity = math.pow(1 - t, scene ? 1.35 : 1.9).toDouble();
    final vertical = scene ? .64 : .32;
    if (sceneImage case final image? when scene) {
      _refract(canvas, size, image, point, radius * .87, opacity);
    }
    _ring(canvas, point, radius, radius * vertical, opacity);
    final next = ((t - .12) / .88).clamp(0.0, 1.0);
    if (next > 0) {
      final inner = 4 + (scene ? 54 : 55) * Curves.easeOutCubic.transform(next);
      _ring(canvas, point, inner, inner * vertical, opacity * .59);
    }
    if (scene) {
      for (var i = 0; i < 5; i++) {
        final flight = math.min(1.0, t * 2.0);
        final bead = point.translate(
          (i - 2) * (1 + flight * (12 + i % 2 * 5)),
          -4 * flight * (1 - flight) * (16 + i % 3 * 8) +
              flight * (i % 2 * 6 - 3),
        );
        canvas.drawCircle(
          bead,
          2.8 - i * .24,
          Paint()
            ..color = (i.isEven ? light : tint).withValues(
              alpha: opacity * (1 - flight),
            ),
        );
      }
    }
    canvas.restore();
  }

  void _ring(
    Canvas canvas,
    Offset point,
    double rx,
    double ry,
    double opacity,
  ) {
    final rect = Rect.fromCenter(center: point, width: rx * 2, height: ry * 2);
    final shimmer = ui.Gradient.sweep(
      point,
      [
        tint.withValues(alpha: .18 * opacity),
        light.withValues(alpha: .92 * opacity),
        tint.withValues(alpha: .63 * opacity),
        light.withValues(alpha: .76 * opacity),
        tint.withValues(alpha: .18 * opacity),
      ],
      const [0, .23, .48, .73, 1],
    );
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4)
        ..shader = shimmer,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.45
        ..shader = shimmer,
    );
  }

  void _refract(
    Canvas canvas,
    Size size,
    ui.Image image,
    Offset point,
    double radius,
    double opacity,
  ) {
    final sourceSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(fit, sourceSize, size);
    final source = alignment.inscribe(fitted.source, Offset.zero & sourceSize);
    final destination = alignment.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    final ratioX = source.width / destination.width;
    final ratioY = source.height / destination.height;
    final center =
        source.topLeft +
        Offset(
          (point.dx - destination.left) * ratioX,
          (point.dy - destination.top) * ratioY,
        );
    final bounds = Rect.fromCenter(
      center: point,
      width: radius * 2,
      height: radius * 2,
    );
    final sample = Rect.fromCenter(
      center: center.translate(2 * ratioX, -5 * ratioY),
      width: radius * 1.7 * ratioX,
      height: radius * 1.55 * ratioY,
    );
    if (!(Offset.zero & sourceSize).contains(sample.topLeft) ||
        !(Offset.zero & sourceSize).contains(sample.bottomRight)) {
      return;
    }
    canvas.saveLayer(
      bounds,
      Paint()..color = Colors.white.withValues(alpha: opacity * .82),
    );
    canvas.drawImageRect(
      image,
      sample,
      bounds,
      Paint()..filterQuality = FilterQuality.low,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(
          point,
          radius,
          const [Colors.white, Colors.white, Colors.transparent],
          const [0, .31, 1],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TouchPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.origin != origin ||
      oldDelegate.scene != scene ||
      oldDelegate.bottomInset != bottomInset ||
      oldDelegate.alignment != alignment ||
      oldDelegate.fit != fit ||
      oldDelegate.sceneImage != sceneImage ||
      oldDelegate.light != light ||
      oldDelegate.tint != tint;
}

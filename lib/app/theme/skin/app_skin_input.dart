import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Optional scene hook. A skin chooses how to interpret a tap and how to draw
/// its effect, whether with Flutter, Rive, or another scene-local renderer.
@immutable
class AppSkinSceneInteraction {
  const AppSkinSceneInteraction({
    required this.build,
    this.samplesWallpaper = false,
  });

  final bool samplesWallpaper;
  final Widget Function(BuildContext, AppSkinSceneInput) build;
}

class AppSkinSceneInput {
  const AppSkinSceneInput({
    required this.taps,
    required this.wallpaper,
    required this.fit,
    required this.alignment,
  });

  final ValueListenable<AppSkinSceneTap?> taps;
  // A borrowed handle to the already decoded image, not a screenshot of the UI.
  final ui.Image? wallpaper;
  final BoxFit fit;
  final Alignment alignment;
}

/// Coordinates are in logical screen pixels. Convert with the effect layer's
/// RenderBox.globalToLocal before mapping them into the artwork.
class AppSkinSceneTap {
  const AppSkinSceneTap(this.position);

  final Offset position;
}

class AppSkinInputScope extends InheritedWidget {
  const AppSkinInputScope({
    required this.onTap,
    required super.child,
    super.key,
  });

  final ValueChanged<AppSkinSceneTap>? onTap;

  @override
  bool updateShouldNotify(AppSkinInputScope oldWidget) =>
      oldWidget.onTap != onTap;
}

/// Observes completed taps on the browsing shell without adding a recognizer
/// to the gesture arena. Full-screen routes and modal controls aren't here.
class AppSkinInputSurface extends StatefulWidget {
  const AppSkinInputSurface({required this.child, super.key});

  final Widget child;

  @override
  State<AppSkinInputSurface> createState() => _AppSkinInputSurfaceState();
}

class _AppSkinInputSurfaceState extends State<AppSkinInputSurface> {
  ValueChanged<AppSkinSceneTap>? _onTap;
  PointerDownEvent? _down;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _down = null;
    _onTap = context
        .dependOnInheritedWidgetOfExactType<AppSkinInputScope>()
        ?.onTap;
  }

  void _start(PointerDownEvent event) {
    _down = _down == null && event.buttons == kPrimaryButton ? event : null;
  }

  void _move(PointerMoveEvent event) {
    final down = _down;
    if (down?.pointer == event.pointer && !_withinSlop(down!, event.position)) {
      _down = null;
    }
  }

  bool _withinSlop(PointerDownEvent down, Offset position) =>
      (down.position - position).distanceSquared <= kTouchSlop * kTouchSlop;

  void _end(PointerUpEvent event) {
    final down = _down;
    _down = null;
    if (down == null ||
        down.pointer != event.pointer ||
        !_withinSlop(down, event.position) ||
        event.timeStamp - down.timeStamp > kLongPressTimeout) {
      return;
    }
    _onTap?.call(AppSkinSceneTap(event.position));
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onTap == null ? null : _start,
    onPointerMove: _onTap == null ? null : _move,
    onPointerUp: _onTap == null ? null : _end,
    onPointerCancel: _onTap == null ? null : (_) => _down = null,
    child: widget.child,
  );
}

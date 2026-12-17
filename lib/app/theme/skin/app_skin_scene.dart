import 'package:material_ui/material_ui.dart';

import 'app_skin_background.dart';
import 'app_skin_input.dart';
import 'app_skin_models.dart';
import 'app_skin_registry.dart';
import 'prism_rain_scroll_depth.dart';

/// The backdrop and the Navigator keep their positions when skins change.
class AppSkinScene extends StatefulWidget {
  const AppSkinScene({
    required this.skin,
    required this.enableAnimation,
    required this.child,
    super.key,
  });

  final AppSkinPackage skin;
  final bool enableAnimation;
  final Widget child;

  @override
  State<AppSkinScene> createState() => _AppSkinSceneState();
}

class _AppSkinSceneState extends State<AppSkinScene> {
  final _taps = ValueNotifier<AppSkinSceneTap?>(null);

  void _receiveTap(AppSkinSceneTap tap) => _taps.value = tap;

  @override
  void dispose() {
    _taps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = widget.skin;
    final isPrismRain = skin.metadata.id == AppSkinRegistry.prismRainId;
    final interactive =
        skin.sceneInteraction != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    return AppSkinInputScope(
      onTap: interactive ? _receiveTap : null,
      child: PrismRainScrollScene(
        enabled: isPrismRain,
        alignment: skin
            .configFor(Theme.of(context).brightness)
            .background
            .alignment,
        background: AppSkinBackgroundLayer(
          skin: skin,
          enableAnimation: widget.enableAnimation,
          taps: interactive ? _taps : null,
        ),
        child: widget.child,
      ),
    );
  }
}

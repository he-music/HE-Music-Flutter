import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/player/app_player_scene_palette.dart';

class PlayerMetadataBadge extends StatelessWidget {
  const PlayerMetadataBadge({
    required this.label,
    required this.onTap,
    this.icon,
    this.compact = false,
    this.largeTapTarget = false,
    this.showPressFeedback = true,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool compact;
  final bool largeTapTarget;
  final bool showPressFeedback;

  @override
  Widget build(BuildContext context) {
    final palette = PlayerScenePalette.maybeOf(context);
    final foreground =
        palette?.secondaryForeground ?? Colors.white.withValues(alpha: 0.92);
    const radius = BorderRadius.all(Radius.circular(4));
    final badge = Ink(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 6,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: (palette?.foreground ?? Colors.white).withValues(alpha: 0.22),
          width: 0.7,
        ),
      ),
      child: icon == null
          ? Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
                fontSize: compact ? 8 : 10,
                height: 1,
              ),
            )
          : Icon(icon, color: foreground, size: 12, semanticLabel: label),
    );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashFactory: showPressFeedback ? null : NoSplash.splashFactory,
        overlayColor: showPressFeedback
            ? null
            : WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.pressed)
                    ? Colors.transparent
                    : null,
              ),
        child: largeTapTarget
            ? ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                child: Center(widthFactor: 1, heightFactor: 1, child: badge),
              )
            : badge,
      ),
    );
  }
}

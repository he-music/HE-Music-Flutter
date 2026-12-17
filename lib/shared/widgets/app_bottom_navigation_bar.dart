import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_ui_theme.dart';
import '../../app/theme/skin/app_skin_registry.dart';
import '../../app/theme/skin/app_skin_surface.dart';
import '../../app/theme/skin/app_skin_theme.dart';
import '../../app/theme/skin/prism_rain_touch_effect.dart';

class AppBottomNavigationBar extends StatelessWidget {
  const AppBottomNavigationBar({required this.child, super.key});

  final NavigationBar child;

  @override
  Widget build(BuildContext context) {
    final skinTheme = Theme.of(context).extension<AppSkinTheme>();
    final usesCupertino = AppUiTheme.usesCupertino(context);
    final bar = usesCupertino
        ? _cupertinoBar(context, skinTheme)
        : AppSkinSurface(
            role: AppSkinSurfaceRole.navigation,
            borderRadius: BorderRadius.zero,
            showDecoration: false,
            child: child,
          );
    if (skinTheme?.skinId != AppSkinRegistry.prismRainId) return bar;
    return PrismRainTouchEffect(
      bottomInset: usesCupertino || child.maintainBottomViewPadding
          ? MediaQuery.viewPaddingOf(context).bottom
          : MediaQuery.paddingOf(context).bottom,
      child: bar,
    );
  }

  Widget _cupertinoBar(BuildContext context, AppSkinTheme? skinTheme) {
    final colors = Theme.of(context).colorScheme;
    return CupertinoTabBar(
      currentIndex: child.selectedIndex,
      onTap: child.onDestinationSelected,
      backgroundColor:
          skinTheme?.navigationBackgroundColor ??
          CupertinoTheme.of(context).barBackgroundColor.withValues(alpha: 1),
      activeColor: colors.primary,
      inactiveColor: colors.onSurfaceVariant,
      items: [
        for (final destination
            in child.destinations.cast<NavigationDestination>())
          BottomNavigationBarItem(
            icon: destination.icon,
            activeIcon: destination.selectedIcon,
            label: destination.label,
          ),
      ],
    );
  }
}

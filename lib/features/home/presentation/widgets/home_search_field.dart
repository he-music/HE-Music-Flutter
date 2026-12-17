import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../../../app/theme/app_ui_theme.dart';
import '../../../../app/theme/skin/app_skin_icon.dart';
import '../../../../app/theme/skin/app_skin_models.dart';
import '../../../../app/theme/skin/app_skin_woodland_surfaces.dart';
import '../../../../shared/constants/layout_tokens.dart';
import '../../../../shared/widgets/app_search_field.dart';

class HomeSearchField extends StatelessWidget {
  const HomeSearchField({
    required this.placeholderPrimary,
    required this.onTap,
    this.placeholderSecondary,
    this.platformLabel,
    super.key,
  });

  static double heightFor(BuildContext context) =>
      AppSearchField.heightFor(context);

  final String placeholderPrimary;
  final String? placeholderSecondary;
  final VoidCallback onTap;
  final String? platformLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final platform = platformLabel?.trim() ?? '';
    final radius = AppSearchField.radiusFor(context);
    final content = AppSkinControlTexture(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: LayoutTokens.controlHorizontalPadding,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: AppSkinIcon(
                role: AppSkinIconRole.search,
                color: theme.colorScheme.primary,
                size: LayoutTokens.searchIconSize,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppSearchField.placeholder(
                context,
                placeholderPrimary,
                placeholderSecondary,
              ),
            ),
            if (platform.isNotEmpty) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  platform,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return SizedBox(
      height: heightFor(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (AppUiTheme.usesCupertino(context)) {
            return CupertinoButton(
              padding: EdgeInsets.zero,
              color: AppSearchField.materialFillColorFor(context),
              borderRadius: BorderRadius.circular(radius),
              onPressed: onTap,
              child: content,
            );
          }
          return Material(
            color: AppSearchField.materialFillColorFor(context),
            borderRadius: BorderRadius.circular(radius),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: content,
            ),
          );
        },
      ),
    );
  }
}

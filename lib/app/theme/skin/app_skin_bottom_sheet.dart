import 'package:material_ui/material_ui.dart';
import '../app_ui_theme.dart';
import 'app_skin_bottom_sheet_surface.dart';
import 'app_skin_theme.dart';

Future<T?> showAppThemedBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = true,
  bool useSafeArea = true,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  double heightFactor = 0.45,
  bool fitContent = false,
  // Optional single resting height, shared across rendering modes.
  double? fixedHeightFactor,
}) {
  final theme = Theme.of(context);
  final config = theme.extension<AppSkinTheme>()?.config;
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    isScrollControlled:
        fitContent || fixedHeightFactor != null || isScrollControlled,
    constraints: fixedHeightFactor == null
        ? BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * heightFactor,
          )
        : null,
    showDragHandle: showDragHandle,
    clipBehavior: Clip.antiAlias,
    backgroundColor:
        (config?.colors.bottomSheetBackground ?? theme.colorScheme.surface)
            .withValues(alpha: 1),
    shape: config == null
        ? null
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(
                AppUiTheme.usesCupertino(context)
                    ? 16
                    : config.geometry.bottomSheetRadius,
              ),
            ),
          ),
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: AppSkinBottomSheetSurface(
        child: fixedHeightFactor == null
            ? Builder(builder: builder)
            : FractionallySizedBox(
                heightFactor: fixedHeightFactor,
                child: Builder(builder: builder),
              ),
      ),
    ),
  );
}

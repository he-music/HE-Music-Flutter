import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/config/app_config_controller.dart';
import '../../app/i18n/app_i18n.dart';
import '../models/he_music_models.dart';

import '../../app/theme/app_ui_theme.dart';
import 'app_button.dart';

/// 平台加载失败提示行。
class PlazaPlatformsErrorView extends ConsumerWidget {
  const PlazaPlatformsErrorView({
    required this.onRetry,
    required this.i18nKey,
    super.key,
  });

  final VoidCallback onRetry;
  final String i18nKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    final theme = Theme.of(context);
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 12,
      overflowSpacing: 4,
      children: <Widget>[
        Text(
          AppI18n.tByLocaleCode(localeCode, i18nKey),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        AppButton.text(
          onPressed: onRetry,
          child: Text(AppI18n.tByLocaleCode(localeCode, 'common.retry')),
        ),
      ],
    );
  }
}

/// 居中错误信息 + 重试按钮。
class PlazaErrorView extends ConsumerWidget {
  const PlazaErrorView({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localeCode = ref.watch(
      appConfigProvider.select((config) => config.localeCode),
    );
    return _PlazaStatusView(
      icon: AppUiTheme.usesCupertino(context)
          ? CupertinoIcons.exclamationmark_circle
          : Icons.error_outline_rounded,
      message: message,
      action: AppButton.tonal(
        onPressed: onRetry,
        child: Text(AppI18n.tByLocaleCode(localeCode, 'common.retry')),
      ),
    );
  }
}

/// 居中空状态提示。
class PlazaEmptyState extends StatelessWidget {
  const PlazaEmptyState({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return _PlazaStatusView(
      icon: AppUiTheme.usesCupertino(context)
          ? CupertinoIcons.music_albums
          : Icons.library_music_outlined,
      message: label,
    );
  }
}

/// Bounded line length on desktop, with scrolling when text outgrows the viewport.
class _PlazaStatusView extends StatelessWidget {
  const _PlazaStatusView({
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExcludeSemantics(child: Icon(icon, size: 40, color: foreground)),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// 加载更多失败重试卡片。
class PlazaLoadMoreRetryCard extends ConsumerWidget {
  const PlazaLoadMoreRetryCard({
    required this.message,
    required this.onRetry,
    required this.fallbackI18nKey,
    super.key,
  });

  final String? message;
  final VoidCallback onRetry;
  final String fallbackI18nKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(appConfigProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: <Widget>[
          Text(
            message?.trim().isNotEmpty == true
                ? message!.trim()
                : AppI18n.t(config, fallbackI18nKey),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor),
          ),
          const SizedBox(height: 8),
          AppButton.tonal(
            onPressed: onRetry,
            child: Text(AppI18n.t(config, 'common.retry')),
          ),
        ],
      ),
    );
  }
}

/// 广场页二级筛选项，统一选中态与透明皮肤下的控件表面。
class PlazaChoiceChip extends StatelessWidget {
  const PlazaChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    if (AppUiTheme.usesCupertino(context)) {
      final style = TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        foregroundColor: selected
            ? colorScheme.primary
            : colorScheme.onSurfaceVariant,
      );
      return Semantics(
        selected: selected,
        child: selected
            ? AppButton.tonal(
                onPressed: onSelected,
                style: style,
                child: Text(label),
              )
            : AppButton.text(
                onPressed: onSelected,
                style: style,
                child: Text(label),
              ),
      );
    }
    return ChoiceChip(
      label: Text(label),
      showCheckmark: false,
      selectedColor: colorScheme.primary.withValues(alpha: 0.10),
      backgroundColor: colorScheme.surface.withValues(alpha: 0.18),
      side: BorderSide(
        color: selected
            ? colorScheme.primary.withValues(alpha: 0.30)
            : colorScheme.outlineVariant,
      ),
      labelStyle: theme.textTheme.labelLarge?.copyWith(
        color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      visualDensity: VisualDensity.compact,
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

/// 过滤器 ChoiceChip 行（用于 Artist、Video 的 FilterInfo 过滤面板）。
class PlazaFilterChipRow extends StatelessWidget {
  const PlazaFilterChipRow({
    required this.group,
    required this.selectedValue,
    required this.onSelect,
    super.key,
  });

  final FilterInfo group;
  final String? selectedValue;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: group.options
              .map((option) {
                final selected = option.value == selectedValue;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: AppUiTheme.usesCupertino(context)
                      ? PlazaChoiceChip(
                          label: option.label,
                          selected: selected,
                          onSelected: () => onSelect(option.value),
                        )
                      : ChoiceChip(
                          label: Text(option.label),
                          showCheckmark: false,
                          selected: selected,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          selectedColor: colorScheme.primary.withValues(
                            alpha: 0.10,
                          ),
                          backgroundColor: colorScheme.surface.withValues(
                            alpha: 0.18,
                          ),
                          side: BorderSide(
                            width: 0.9,
                            color: selected
                                ? colorScheme.primary.withValues(alpha: 0.30)
                                : colorScheme.outlineVariant,
                          ),
                          labelStyle: theme.textTheme.labelMedium?.copyWith(
                            color: selected
                                ? colorScheme.primary
                                : colorScheme.onSurfaceVariant,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 0,
                          ),
                          visualDensity: const VisualDensity(
                            horizontal: -2,
                            vertical: -3,
                          ),
                          onSelected: (_) => onSelect(option.value),
                        ),
                );
              })
              .toList(growable: false),
        ),
      ),
    );
  }
}

/// 过滤面板（多行 FilterInfo ChoiceChip）。
class PlazaFiltersPanel extends StatelessWidget {
  const PlazaFiltersPanel({
    required this.filterGroups,
    required this.selectedFilters,
    required this.onSelectFilter,
    super.key,
  });

  final List<FilterInfo> filterGroups;
  final Map<String, String> selectedFilters;
  final void Function(String groupId, String value) onSelectFilter;

  @override
  Widget build(BuildContext context) {
    if (filterGroups.isEmpty) {
      return const SizedBox.shrink();
    }
    final visibleGroups = filterGroups
        .where((group) => group.options.isNotEmpty)
        .toList(growable: false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: visibleGroups
              .asMap()
              .entries
              .map(
                (entry) => Padding(
                  padding: EdgeInsets.only(
                    bottom: entry.key == visibleGroups.length - 1 ? 0 : 6,
                  ),
                  child: PlazaFilterChipRow(
                    group: entry.value,
                    selectedValue: selectedFilters[entry.value.id],
                    onSelect: (value) => onSelectFilter(entry.value.id, value),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}

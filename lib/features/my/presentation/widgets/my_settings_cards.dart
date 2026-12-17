import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../app/theme/app_ui_theme.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/config/app_config_state.dart';
import '../../../../app/config/app_theme_mode.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../shared/widgets/app_panel.dart';

class MyThemeCard extends StatelessWidget {
  const MyThemeCard({
    required this.config,
    required this.controller,
    super.key,
  });

  final AppConfigState config;
  final AppConfigController controller;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      borderRadius: BorderRadius.circular(28),
      tintColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.42),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            AppI18n.t(config, 'my.theme'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          if (AppUiTheme.usesCupertino(context))
            CupertinoSlidingSegmentedControl<AppThemeMode>(
              groupValue: config.themeMode,
              children: <AppThemeMode, Widget>{
                AppThemeMode.system: Text(AppI18n.t(config, 'my.theme.system')),
                AppThemeMode.light: Text(AppI18n.t(config, 'my.theme.light')),
                AppThemeMode.dark: Text(AppI18n.t(config, 'my.theme.dark')),
              },
              onValueChanged: (value) {
                if (value != null) controller.setThemeMode(value);
              },
            )
          else
            SegmentedButton<AppThemeMode>(
              segments: <ButtonSegment<AppThemeMode>>[
                ButtonSegment<AppThemeMode>(
                  value: AppThemeMode.system,
                  label: Text(AppI18n.t(config, 'my.theme.system')),
                ),
                ButtonSegment<AppThemeMode>(
                  value: AppThemeMode.light,
                  label: Text(AppI18n.t(config, 'my.theme.light')),
                ),
                ButtonSegment<AppThemeMode>(
                  value: AppThemeMode.dark,
                  label: Text(AppI18n.t(config, 'my.theme.dark')),
                ),
              ],
              selected: <AppThemeMode>{config.themeMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  controller.setThemeMode(selection.first);
                }
              },
            ),
          const SizedBox(height: 8),
          AppSwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(AppI18n.t(config, 'my.monochrome')),
            value: config.isMonochrome,
            onChanged: (_) => controller.toggleMonochrome(),
          ),
        ],
      ),
    );
  }
}

class MyLanguageCard extends StatelessWidget {
  const MyLanguageCard({
    required this.config,
    required this.controller,
    super.key,
  });

  final AppConfigState config;
  final AppConfigController controller;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      borderRadius: BorderRadius.circular(28),
      tintColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.42),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            AppI18n.t(config, 'my.language'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          if (AppUiTheme.usesCupertino(context))
            CupertinoSlidingSegmentedControl<String>(
              groupValue: config.localeCode,
              children: <String, Widget>{
                'system': Text(AppI18n.t(config, 'my.language.system')),
                'zh': Text(AppI18n.t(config, 'my.language.zh')),
                'en': Text(AppI18n.t(config, 'my.language.en')),
              },
              onValueChanged: (value) {
                if (value != null) controller.setLocaleCode(value);
              },
            )
          else
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: Text(AppI18n.t(config, 'my.language.system')),
                  selected: config.localeCode == 'system',
                  onSelected: (_) => controller.setLocaleCode('system'),
                ),
                ChoiceChip(
                  label: Text(AppI18n.t(config, 'my.language.zh')),
                  selected: config.localeCode == 'zh',
                  onSelected: (_) => controller.setLocaleCode('zh'),
                ),
                ChoiceChip(
                  label: Text(AppI18n.t(config, 'my.language.en')),
                  selected: config.localeCode == 'en',
                  onSelected: (_) => controller.setLocaleCode('en'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

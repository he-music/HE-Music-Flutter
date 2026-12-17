import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/helpers/song_detail_navigation_helper.dart';
import '../../../../shared/widgets/app_back_button.dart';
import '../../../../shared/widgets/app_adaptive_controls.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import '../../../../shared/widgets/detail_page_shell.dart';
import '../../../../shared/widgets/app_list_tile.dart';
import '../../../../shared/widgets/app_panel.dart';
import '../../domain/entities/online_platform.dart';
import '../providers/online_providers.dart';

class ParseSourceUrlPage extends ConsumerStatefulWidget {
  const ParseSourceUrlPage({super.key});

  @override
  ConsumerState<ParseSourceUrlPage> createState() => _ParseSourceUrlPageState();
}

class _ParseSourceUrlPageState extends ConsumerState<ParseSourceUrlPage> {
  final _controller = TextEditingController();
  bool _loading = false;
  String? _error;
  SourceUrlParseResult? _result;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    try {
      final apiClient = ref.read(onlineApiClientProvider);
      final result = await apiClient.parseSourceUrl(text);
      if (!mounted) return;
      if (result.id.isEmpty || result.platform.isEmpty || result.type.isEmpty) {
        setState(() {
          _loading = false;
          _error = AppI18n.t(ref.read(appConfigProvider), 'parse.fail');
        });
        return;
      }
      setState(() {
        _loading = false;
        _result = result;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AppI18n.t(ref.read(appConfigProvider), 'parse.fail');
      });
    }
  }

  void _navigateToDetail() {
    final result = _result;
    if (result == null) return;

    if (result.type == 'song' &&
        !canOpenSongDetail(
          songId: result.id,
          platformId: result.platform,
          platforms:
              ref.read(onlinePlatformsProvider).value ??
              const <OnlinePlatform>[],
        )) {
      return;
    }
    final route = switch (result.type) {
      'song' => AppRoutes.songDetail,
      'playlist' => AppRoutes.playlistDetail,
      'album' => AppRoutes.albumDetail,
      'artist' => AppRoutes.artistDetail,
      'mv' => AppRoutes.videoDetail,
      _ => null,
    };
    if (route == null) return;

    context.push(
      Uri(
        path: route,
        queryParameters: <String, String>{
          'id': result.id,
          'platform': result.platform,
        },
      ).toString(),
    );
  }

  String _typeName(String type, String localeCode) {
    return switch (type) {
      'song' => AppI18n.tByLocaleCode(localeCode, 'search.type.song'),
      'playlist' => AppI18n.tByLocaleCode(localeCode, 'search.type.playlist'),
      'album' => AppI18n.tByLocaleCode(localeCode, 'search.type.album'),
      'artist' => AppI18n.tByLocaleCode(localeCode, 'search.type.artist'),
      'mv' => AppI18n.tByLocaleCode(localeCode, 'search.type.video'),
      _ => type,
    };
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final platforms =
        ref.watch(onlinePlatformsProvider).value ?? const <OnlinePlatform>[];
    final theme = Theme.of(context);
    return DetailPageShell(
      child: Scaffold(
        appBar: AppNavigationBar(
          leading: const AppBackButton(),
          title: Text(AppI18n.t(config, 'parse.title')),
        ),
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 输入框
                AppTextField(
                  controller: _controller,
                  maxLines: 4,
                  maxLength: 300,
                  decoration: InputDecoration(
                    hintText: AppI18n.t(config, 'parse.placeholder'),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // 解析按钮
                AppButton.filled(
                  onPressed: _loading ? null : _parse,
                  child: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: AppActivityIndicator(size: 18, strokeWidth: 2),
                        )
                      : Text(AppI18n.t(config, 'common.parse')),
                ),
                const SizedBox(height: 16),
                // 结果区域
                _buildResultArea(theme, config.localeCode, platforms),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultArea(
    ThemeData theme,
    String localeCode,
    List<OnlinePlatform> platforms,
  ) {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: AppActivityIndicator(),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            _error!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      );
    }

    final result = _result;
    if (result == null) {
      return const SizedBox.shrink();
    }
    final platformName = _platformDisplayName(result.platform, platforms);

    final canOpen =
        result.type != 'song' ||
        canOpenSongDetail(
          songId: result.id,
          platformId: result.platform,
          platforms: platforms,
        );
    final tile = AppListTile(
      title: Text('$platformName  ·  ${_typeName(result.type, localeCode)}'),
      subtitle: Text('ID: ${result.id}'),
      showChevron: canOpen,
      onTap: canOpen ? _navigateToDetail : null,
    );
    return AppUiTheme.usesCupertino(context)
        ? AppPanel(child: tile)
        : Card(child: tile);
  }

  String _platformDisplayName(
    String platformId,
    List<OnlinePlatform> platforms,
  ) {
    final shortName = platforms
        .where((platform) => platform.id == platformId)
        .firstOrNull
        ?.shortName
        .trim();
    return shortName == null || shortName.isEmpty ? platformId : shortName;
  }
}

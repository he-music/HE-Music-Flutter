import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_message_service.dart';
import '../../app/config/app_config_controller.dart';
import '../../app/i18n/app_i18n.dart';
import '../utils/share_link_builder.dart';
import 'music_detail_slivers.dart';

class MusicDetailShareButton extends ConsumerWidget {
  const MusicDetailShareButton({
    required this.resource,
    required this.id,
    required this.platform,
    super.key,
  });

  final ShareLinkResource resource;
  final String id;
  final String platform;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(appConfigProvider.select((config) => config.localeCode));
    final config = ref.read(appConfigProvider);
    return MusicDetailActionButton(
      icon: const Icon(Icons.link_rounded),
      tooltip: AppI18n.t(config, 'player.action.copy_share'),
      onPressed: () async {
        final link = buildShareLink(
          type: resource.name,
          id: id,
          platform: platform,
        );
        await Clipboard.setData(ClipboardData(text: link));
        if (context.mounted) {
          AppMessageService.showSuccess(
            AppI18n.t(config, 'player.copy.share_done'),
          );
        }
      },
    );
  }
}

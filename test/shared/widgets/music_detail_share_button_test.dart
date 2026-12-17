import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_config_controller.dart';
import 'package:he_music_flutter/app/config/app_config_state.dart';
import 'package:he_music_flutter/app/config/app_environment.dart';
import 'package:he_music_flutter/shared/utils/share_link_builder.dart';
import 'package:he_music_flutter/shared/widgets/music_detail_share_button.dart';

void main() {
  testWidgets('detail share copies a URL with the resource ID and platform', (
    tester,
  ) async {
    await AppEnvironment.initialize();
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copiedText;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if ((call.method, call.arguments) case (
        'Clipboard.setData',
        {'text': final String text},
      )) {
        copiedText = text;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appConfigProvider.overrideWith(_ShareConfigController.new)],
        child: const MaterialApp(
          home: Scaffold(
            body: MusicDetailShareButton(
              resource: ShareLinkResource.playlist,
              id: 'A/B & C',
              platform: 'music',
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Copy Share Link'));
    await tester.pumpAndSettle();
    expect(
      copiedText,
      'https://example.com/#/playlist?id=A%2FB+%26+C&platform=music',
    );
  });
}

class _ShareConfigController extends AppConfigController {
  @override
  AppConfigState build() => AppConfigState.initial.copyWith(localeCode: 'en');
}

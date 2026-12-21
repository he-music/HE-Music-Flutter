import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/app/config/app_ui_style.dart';
import 'package:he_music_flutter/app/theme/app_ui_theme.dart';
import 'package:he_music_flutter/features/online/presentation/pages/online_search_hot_panel.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final style in AppUiStyle.values) {
    testWidgets('$style history clear action follows the interface style', (
      tester,
    ) async {
      var clearCalls = 0;

      Future<void> pumpPanel({
        required bool loadingHistory,
        required List<String> historyKeywords,
      }) => tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: [AppUiTheme(style: style)]),
          home: Scaffold(
            body: OnlineSearchHotPanel(
              localeCode: 'en',
              historyKeywords: historyKeywords,
              hotKeywords: const [],
              loadingHistory: loadingHistory,
              loadingHot: false,
              onTapKeyword: (_) {},
              onClearHistory: () => clearCalls++,
            ),
          ),
        ),
      );

      final clearButton = find.byType(
        style == AppUiStyle.cupertino ? CupertinoButton : IconButton,
      );
      await pumpPanel(loadingHistory: true, historyKeywords: const []);
      expect(clearButton, findsOneWidget);
      await tester.tap(clearButton);
      expect(clearCalls, 1);

      await pumpPanel(
        loadingHistory: false,
        historyKeywords: const ['Yesterday'],
      );
      expect(find.text('Yesterday'), findsOneWidget);
      expect(clearButton, findsOneWidget);
      await tester.tap(clearButton);
      expect(clearCalls, 2);

      await pumpPanel(loadingHistory: false, historyKeywords: const []);
      expect(clearButton, findsNothing);
    });
  }
}

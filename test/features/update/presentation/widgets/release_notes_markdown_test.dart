import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/features/update/presentation/widgets/release_notes_markdown.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('release notes use the current Material theme', (tester) async {
    const color = Color(0xFFF3C2E0);
    const notes = 'Release notes';
    final darkTheme = ThemeData.dark();

    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme.copyWith(
          textTheme: darkTheme.textTheme.copyWith(
            bodyMedium: darkTheme.textTheme.bodyMedium!.copyWith(color: color),
          ),
        ),
        home: Scaffold(
          body: ReleaseNotesMarkdown(data: notes, onTapLink: (_, _, _) {}),
        ),
      ),
    );

    final paragraph = tester.widget<Text>(find.text(notes));
    expect(paragraph.textSpan?.style?.color, color);
  });

  testWidgets('inline code uses the current card background', (tester) async {
    const backgroundColor = Color(0xFF402D46);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          cardTheme: const CardThemeData(color: backgroundColor),
        ),
        home: Scaffold(
          body: ReleaseNotesMarkdown(
            data: 'Use `code`',
            onTapLink: (_, _, _) {},
          ),
        ),
      ),
    );

    final paragraph = tester.widget<Text>(find.text('Use code'));
    final code = (paragraph.textSpan! as TextSpan).children!
        .whereType<TextSpan>()
        .singleWhere((span) => span.text == 'code');
    expect(code.style?.backgroundColor, backgroundColor);
    expect(code.style?.fontFamily, 'monospace');
  });
}

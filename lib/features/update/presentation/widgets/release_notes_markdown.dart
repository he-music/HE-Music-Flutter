import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

class ReleaseNotesMarkdown extends StatelessWidget {
  const ReleaseNotesMarkdown({
    super.key,
    required this.data,
    required this.onTapLink,
  });

  final String data;
  final MarkdownTapLinkCallback onTapLink;

  @override
  Widget build(BuildContext context) {
    // The bridge maps text styles but not the card color used by Markdown code.
    final codeBackground = Theme.of(context).cardTheme.color;
    // flutter_markdown_plus still reads the SDK Material theme.
    // ignore: deprecated_member_use
    return MaterialUiCompatibilityBridge(
      child: MarkdownBody(
        data: data,
        onTapLink: onTapLink,
        styleSheet: MarkdownStyleSheet(
          code: TextStyle(backgroundColor: codeBackground),
        ),
        // Remote release notes display alt text instead of fetching images.
        imageBuilder: (_, _, alt) => Text(alt ?? ''),
      ),
    );
  }
}

import 'package:icu_collation/icu_collation.dart';

// Initialize ICU before SQLite installs its callback.
final Comparator<String> compareSongText = _createSongTextComparator();

Comparator<String> _createSongTextComparator() {
  compareChineseText('', '');
  return compareChineseText;
}

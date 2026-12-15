import 'package:flutter_test/flutter_test.dart';
import 'package:he_music_flutter/shared/utils/song_text_comparator.dart';

void main() {
  test('song text sorts Chinese characters by pinyin, not code point', () {
    final titles = ['张三', '王五', '李四', '阿明'];
    expect(titles..sort(compareSongText), ['阿明', '李四', '王五', '张三']);
  });

  test('song collation keeps lexical digits and canonical equivalence', () {
    expect(compareSongText('Live 10', 'Live 2'), lessThan(0));
    expect(compareSongText('café 🎵', 'cafe\u0301 🎵'), 0);
    expect(compareSongText('', '你好'), lessThan(0));
  });
}

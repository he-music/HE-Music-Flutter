import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Compares Chinese text using the ICU4X 2.2 collation defaults for zh-CN.
int compareChineseText(String left, String right, {bool numeric = false}) {
  return using((arena) {
    final leftUnits = _copyUtf16(left, arena);
    final rightUnits = _copyUtf16(right, arena);
    return _compareUtf16(
      leftUnits,
      left.length,
      rightUnits,
      right.length,
      numeric ? 1 : 0,
    );
  });
}

Pointer<Uint16> _copyUtf16(String text, Arena arena) {
  final units = arena<Uint16>(text.isEmpty ? 1 : text.length);
  units.asTypedList(text.length).setAll(0, text.codeUnits);
  return units;
}

@Native<
  Int32 Function(Pointer<Uint16>, UintPtr, Pointer<Uint16>, UintPtr, Uint8)
>(symbol: 'he_music_compare_zh_utf16')
external int _compareUtf16(
  Pointer<Uint16> left,
  int leftLength,
  Pointer<Uint16> right,
  int rightLength,
  int numeric,
);

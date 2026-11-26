import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'track_replay_gain.dart';

/// Standard track ReplayGain fields in native FLAC Vorbis comments.
abstract final class FlacReplayGain {
  static const _gainKey = 'REPLAYGAIN_TRACK_GAIN';
  static const _peakKey = 'REPLAYGAIN_TRACK_PEAK';

  static Future<TrackReplayGain?> read(File file) async {
    try {
      final layout = await _readLayout(file);
      final fields = _fields(layout?.comment);
      return TrackReplayGain.tryParse({
        'track_gain_db': fields.gain,
        'track_peak': fields.peak,
      });
    } on IOException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Protect existing ReplayGain when the ordinary tag writer replaces the
  /// comment block. Publish only after both writers succeed on a sibling file.
  static Future<void> update(
    File file, {
    TrackReplayGain? fallback,
    Future<void> Function(String path)? writeMetadata,
  }) async {
    if (!file.path.toLowerCase().endsWith('.flac')) {
      await writeMetadata?.call(file.path);
      return;
    }
    final layout = await _readLayout(file);
    if (layout == null) {
      await writeMetadata?.call(file.path);
      return;
    }
    final existing = _fields(layout.comment);
    final gain = existing.gain ?? fallback?.gainDb;
    final peak = existing.peak ?? fallback?.peak;
    if (gain == null && peak == null) {
      await writeMetadata?.call(file.path);
      return;
    }
    if (writeMetadata == null &&
        gain == existing.gain &&
        peak == existing.peak) {
      return;
    }

    final staging = await file.absolute.parent.createTemp('.replay-gain-');
    try {
      var input = file;
      var inputLayout = layout;
      if (writeMetadata != null) {
        input = await file.copy('${staging.path}/metadata.flac');
        await writeMetadata(input.path);
        inputLayout =
            await _readLayout(input) ??
            (throw const FormatException('Expected FLAC after tag edit'));
      }
      final updated = File('${staging.path}/updated.flac');
      final fields = _fields(inputLayout.comment);
      if (fields.gain == gain && fields.peak == peak) {
        await input.rename(file.path);
        return;
      }
      await _rewrite(input, updated, inputLayout, gain: gain, peak: peak);
      await updated.rename(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  static ({double? gain, double? peak}) _fields(_VorbisComment? block) {
    double? gain;
    double? peak;
    for (final comment in block?.entries ?? const <Uint8List>[]) {
      switch (_trackKey(comment)) {
        case _gainKey:
          final raw = utf8
              .decode(comment, allowMalformed: true)
              .substring(_gainKey.length + 1)
              .trim();
          final value = double.tryParse(
            raw.replaceFirst(RegExp(r'\s*dB$', caseSensitive: false), ''),
          );
          if (value != null && value.isFinite && value.abs() <= 60) {
            gain ??= value;
          }
        case _peakKey:
          final raw = utf8
              .decode(comment, allowMalformed: true)
              .substring(_peakKey.length + 1)
              .trim();
          final value = double.tryParse(raw);
          if (value != null && value.isFinite && value > 0 && value <= 10) {
            peak ??= value;
          }
      }
    }
    return (gain: gain, peak: peak);
  }

  static String? _trackKey(Uint8List comment) {
    final separator = comment.indexOf(0x3d);
    if (separator != _gainKey.length && separator != _peakKey.length) {
      return null;
    }
    return String.fromCharCodes(comment, 0, separator).toUpperCase();
  }

  static Future<_FlacLayout?> _readLayout(File file) async {
    final handle = await file.open();
    try {
      if (String.fromCharCodes(await handle.read(4)) != 'fLaC') return null;
      final size = await handle.length();
      _VorbisComment? comment;
      var offset = 4;
      for (var blocks = 0; blocks < 1024 && offset + 4 <= size; blocks++) {
        await handle.setPosition(offset);
        final header = await handle.read(4);
        if (header.length != 4) break;
        final type = header[0] & 0x7f;
        final length = (header[1] << 16) | (header[2] << 8) | header[3];
        final end = offset + 4 + length;
        if (end > size || (offset == 4 && (type != 0 || length != 34))) break;
        final last = header[0] & 0x80 != 0;
        if (type == 4) {
          if (comment != null || length > 4 * 1024 * 1024) break;
          comment = _VorbisComment.parse(
            await handle.read(length),
            offset,
            last,
          );
        }
        if (last) return _FlacLayout(comment, offset, end, header[0]);
        offset = end;
      }
      throw const FormatException('Invalid or oversized FLAC metadata');
    } finally {
      await handle.close();
    }
  }

  static Future<void> _rewrite(
    File input,
    File output,
    _FlacLayout layout, {
    required double? gain,
    required double? peak,
  }) async {
    final old = layout.comment;
    final body = BytesBuilder(copy: false);
    void addLength(int length) => body.add(
      (ByteData(4)..setUint32(0, length, Endian.little)).buffer.asUint8List(),
    );
    void addString(Uint8List bytes) {
      addLength(bytes.length);
      body.add(bytes);
    }

    addString(old?.vendor ?? utf8.encode('HE-Music'));
    final entries = [
      for (final entry in old?.entries ?? const <Uint8List>[])
        if (_trackKey(entry) != _gainKey && _trackKey(entry) != _peakKey) entry,
      if (gain != null) utf8.encode('$_gainKey=$gain dB'),
      if (peak != null) utf8.encode('$_peakKey=$peak'),
    ];
    addLength(entries.length);
    for (final entry in entries) {
      addString(entry);
    }
    final length = body.length;
    if (length > 4 * 1024 * 1024) {
      throw const FormatException('Oversized FLAC Vorbis comments');
    }
    final sink = output.openWrite();
    try {
      final before = old?.offset ?? layout.lastHeaderOffset;
      await sink.addStream(input.openRead(0, before));
      if (old == null) {
        sink.add([layout.lastHeaderType & 0x7f]);
        await sink.addStream(input.openRead(before + 1, layout.audioOffset));
      }
      sink.add([
        (old?.last ?? true) ? 0x84 : 0x04,
        length >> 16,
        (length >> 8) & 0xff,
        length & 0xff,
      ]);
      sink.add(body.takeBytes());
      await sink.addStream(input.openRead(old?.end ?? layout.audioOffset));
      await sink.flush();
    } finally {
      await sink.close();
    }
  }
}

final class _FlacLayout {
  const _FlacLayout(
    this.comment,
    this.lastHeaderOffset,
    this.audioOffset,
    this.lastHeaderType,
  );
  final _VorbisComment? comment;
  final int lastHeaderOffset;
  final int audioOffset;
  final int lastHeaderType;
}

final class _VorbisComment {
  const _VorbisComment(
    this.offset,
    this.last,
    this.end,
    this.vendor,
    this.entries,
  );

  factory _VorbisComment.parse(Uint8List bytes, int offset, bool last) {
    final data = ByteData.sublistView(bytes);
    var cursor = 0;
    int readLength() {
      if (cursor + 4 > bytes.length) {
        throw const FormatException('Truncated Vorbis comment');
      }
      final value = data.getUint32(cursor, Endian.little);
      cursor += 4;
      return value;
    }

    Uint8List readString() {
      final length = readLength();
      if (cursor + length > bytes.length) {
        throw const FormatException('Truncated Vorbis comment');
      }
      final result = Uint8List.sublistView(bytes, cursor, cursor + length);
      cursor += length;
      return result;
    }

    final vendor = readString();
    final count = readLength();
    if (count > 100000 || count > (bytes.length - cursor) ~/ 4) {
      throw const FormatException('Invalid Vorbis comment count');
    }
    final entries = List.generate(count, (_) => readString());
    if (cursor != bytes.length) {
      throw const FormatException('Invalid Vorbis comment size');
    }
    return _VorbisComment(
      offset,
      last,
      offset + 4 + bytes.length,
      vendor,
      entries,
    );
  }

  final int offset;
  final bool last;
  final int end;
  final Uint8List vendor;
  final List<Uint8List> entries;
}

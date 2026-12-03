import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'audio_samples.dart';

const _headerLimit = 4 * 1024 * 1024;

/// Reads only the complete boxes before the mdat payload. The consumed header
/// and remaining chunks can also reconstruct the original non-faststart file.
final class SampleAudioInput {
  SampleAudioInput(Stream<List<int>> input, {this.length})
    : _iterator = StreamIterator(input);

  final int? length;
  final StreamIterator<List<int>> _iterator;
  List<int> _pending = const [];
  int _offset = 0;
  int _received = 0;

  Future<({Uint8List bytes, int? mediaBytes})> readHeader() async {
    final prefix = BytesBuilder(copy: false);
    var hasMoov = false;
    while (prefix.length + 8 <= _headerLimit) {
      final box = await _take(8);
      prefix.add(box);
      final type = String.fromCharCodes(box, 4, 8);
      var size = ByteData.sublistView(box).getUint32(0);
      var headerSize = 8;
      if (size == 1) {
        if (prefix.length + 8 > _headerLimit) break;
        final extended = await _take(8);
        prefix.add(extended);
        final data = ByteData.sublistView(extended);
        if (data.getUint32(0) != 0) _invalid();
        size = data.getUint32(4);
        headerSize = 16;
        if (size < headerSize) _invalid();
      }
      if (size != 0 && size < headerSize) _invalid();
      if (type == 'mdat') {
        if (!hasMoov || (size == 0 && length == null)) break;
        final available = (length ?? maxAudioSampleFileSize) - prefix.length;
        final mediaBytes = size == 0 ? available : size - headerSize;
        if (mediaBytes < 0 || mediaBytes > available) _invalid();
        return (bytes: prefix.takeBytes(), mediaBytes: mediaBytes);
      }
      if (size == 0 || size - headerSize > _headerLimit - prefix.length) break;
      prefix.add(await _take(size - headerSize));
      hasMoov = hasMoov || type == 'moov';
    }
    return (bytes: prefix.takeBytes(), mediaBytes: null);
  }

  Future<Uint8List> _take(int count) async {
    final result = Uint8List(count);
    var pos = 0;
    while (pos < count) {
      if (_offset == _pending.length && !await _advance()) _invalid();
      final take = min(count - pos, _pending.length - _offset);
      result.setRange(pos, pos + take, _pending, _offset);
      _offset += take;
      pos += take;
    }
    return result;
  }

  Stream<Uint8List> remainingChunks() async* {
    while (_offset < _pending.length || await _advance()) {
      final chunk = _pending;
      final start = _offset;
      _offset = chunk.length;
      if (start < chunk.length) {
        yield chunk is Uint8List
            ? Uint8List.sublistView(chunk, start)
            : Uint8List.fromList(chunk.sublist(start));
      }
    }
  }

  Future<bool> _advance() async {
    if (!await _iterator.moveNext()) {
      if (length != null && _received != length) _invalid();
      return false;
    }
    _pending = _iterator.current;
    _offset = 0;
    _received += _pending.length;
    if (_received > (length ?? maxAudioSampleFileSize)) _invalid();
    return true;
  }

  Future<void> close() => _iterator.cancel();
}

Never _invalid() => throw const FormatException('Invalid sample audio stream');

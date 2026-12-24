import 'package:just_audio/just_audio.dart';

typedef PlaybackAudioInfo = ({
  String? codec,
  int? sampleRateHz,
  int? bitrateKbps,
  bool approximateBitrate,
});

PlaybackAudioInfo? playbackAudioInfoFromNative(NativeAudioTrackFormat? info) {
  if (info == null) return null;
  final codec = switch (info.sampleMimeType) {
    'audio/mp4a-latm' => 'AAC',
    'audio/mpeg' => 'MP3',
    'audio/mpeg-L2' => 'MP2',
    'audio/flac' => 'FLAC',
    'audio/opus' => 'Opus',
    'audio/vorbis' => 'Vorbis',
    'audio/alac' => 'ALAC',
    'audio/raw' => 'PCM',
    'audio/ac3' => 'AC-3',
    'audio/eac3' || 'audio/eac3-joc' => 'E-AC-3',
    _ => null,
  };
  final sampleRate = info.sampleRate;
  final bitrate = info.bitrate;
  final bitrateKbps = bitrate != null && bitrate >= 500
      ? (bitrate / 1000).round()
      : null;
  if (codec == null && sampleRate == null && bitrateKbps == null) return null;
  return (
    codec: codec,
    sampleRateHz: sampleRate,
    bitrateKbps: bitrateKbps,
    approximateBitrate: bitrateKbps != null && info.approximateBitrate,
  );
}

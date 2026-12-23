/// Supported output containers, independent of the requested service format.
const audioCacheFormats = <String>{
  'mp3',
  'flac',
  'm4a',
  'mp4',
  'aac',
  'ogg',
  'opus',
  'wav',
  'aiff',
  'alac',
};

typedef AudioFormatMappings = Map<String, Map<String, String>>;

/// Returns the output container expected for a service request, or null when
/// unsupported. The cache key must continue to use the requested format.
String? resolveAudioCacheFormat({
  required String platform,
  required String requestedFormat,
  AudioFormatMappings audioFormatMappings = const {},
}) {
  final requested = requestedFormat.trim().toLowerCase();
  final expected =
      audioFormatMappings[platform.trim().toLowerCase()]?[requested] ??
      requested;
  return audioCacheFormats.contains(expected) ? expected : null;
}

/// Equal supported formats remain valid; only a declared service mapping may
/// publish or restore a different container.
bool audioCacheFormatsCompatible({
  required String platform,
  required String requestedFormat,
  required String resolvedFormat,
  AudioFormatMappings audioFormatMappings = const {},
}) =>
    audioCacheFormats.contains(resolvedFormat) &&
    (requestedFormat == resolvedFormat ||
        resolveAudioCacheFormat(
              platform: platform,
              requestedFormat: requestedFormat,
              audioFormatMappings: audioFormatMappings,
            ) ==
            resolvedFormat);

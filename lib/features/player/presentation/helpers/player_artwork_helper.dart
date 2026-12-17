import 'dart:io';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

const miniPlayerArtworkSize = 46.0;

/// Shares the same physical-pixel cache key for display and adjacent prewarming.
ImageProvider<Object>? miniPlayerArtworkProvider(
  String? artworkUrl,
  Uint8List? artworkBytes, {
  required double devicePixelRatio,
}) {
  final provider = artworkProvider(artworkUrl, artworkBytes);
  if (provider == null) return null;
  final pixels = (miniPlayerArtworkSize * devicePixelRatio).ceil();
  return ResizeImage(
    provider,
    width: pixels,
    height: pixels,
    policy: ResizeImagePolicy.fit,
  );
}

/// 根据 artworkUrl 或 artworkBytes 构建图片 Provider。
///
/// artworkUrl 优先判断是否为本地文件路径（以 '/' 开头），
/// 是则使用 [FileImage]，否则按网络 URL 处理。
ImageProvider<Object>? artworkProvider(
  String? artworkUrl,
  Uint8List? artworkBytes,
) {
  if (artworkBytes != null && artworkBytes.isNotEmpty) {
    return MemoryImage(artworkBytes);
  }
  final value = artworkUrl?.trim() ?? '';
  if (value.isEmpty) {
    return null;
  }
  if (value.startsWith('/')) {
    return FileImage(File(value));
  }
  return CachedNetworkImageProvider(value);
}

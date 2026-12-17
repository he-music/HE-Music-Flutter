import 'package:material_ui/material_ui.dart';

import '../app_player_style_models.dart';

/// 歌手写真满屏背景，与前景封面样式独立。
const AppPlayerBackdropOption artistPhotoPlayerBackdrop =
    AppPlayerBackdropOption(
      metadata: AppPlayerStyleMetadata(
        id: 'artist_photo',
        labelKey: 'player.style.artist_photo',
        previewAsset: 'assets/player_styles/artist_photo/preview.webp',
      ),
      backdropKind: AppPlayerBackdropKind.artistPhoto,
      backgroundStart: Color(0xFF343A3B),
      backgroundEnd: Color(0xFF101313),
    );

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_message_service.dart';
import '../../../../app/config/app_config_controller.dart';
import '../../../../app/i18n/app_i18n.dart';
import '../../../../app/theme/app_ui_theme.dart';
import '../../../../app/theme/player/app_player_scene_palette.dart';
import '../../../../app/theme/player/app_player_style_bottom_sheet.dart';
import '../../../../shared/widgets/app_activity_indicator.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_list_tile.dart';
import '../../../../shared/widgets/app_sheet_header.dart';
import '../../../player/domain/entities/player_track.dart';
import '../../../player/presentation/helpers/player_artwork_helper.dart';
import '../../data/lyric_card_exporter.dart';
import '../../domain/entities/lyric_document.dart';
import '../../domain/entities/lyric_line.dart';

final lyricCardExporterProvider = Provider<LyricCardExporter>(
  (ref) => const LyricCardExporter(),
);

Future<void> showLyricCardSheet(
  BuildContext context, {
  required PlayerTrack track,
  required LyricDocument document,
  required Duration position,
}) {
  final lines = document.lines
      .where((line) => line.text.trim().isNotEmpty)
      .toList();
  if (lines.isEmpty) return Future<void>.value();
  final effectivePosition = position + Duration(milliseconds: document.offset);
  final currentLine = math.max(
    0,
    lines.lastIndexWhere((line) => line.start <= effectivePosition),
  );
  final accent =
      PlayerScenePalette.maybeOf(context)?.accent ?? const Color(0xff9bd9bf);
  return showPlayerStyledBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    fixedHeightFactor: .88,
    maxWidth: 600,
    builder: (_) => _LyricCardSheet(
      track: track,
      lines: lines,
      currentLine: currentLine,
      accent: accent,
    ),
  );
}

class _LyricCardSheet extends ConsumerStatefulWidget {
  const _LyricCardSheet({
    required this.track,
    required this.lines,
    required this.currentLine,
    required this.accent,
  });

  final PlayerTrack track;
  final List<LyricLine> lines;
  final int currentLine;
  final Color accent;

  @override
  ConsumerState<_LyricCardSheet> createState() => _LyricCardSheetState();
}

class _LyricCardSheetState extends ConsumerState<_LyricCardSheet> {
  static const _maxSelected = 4;
  static const _listCenter = ValueKey('lyric-card-list-center');
  final _artworkKey = GlobalKey();
  late final _selected = <int>{widget.currentLine};
  late final _image = artworkProvider(
    widget.track.artworkUrl,
    widget.track.artworkBytes,
  );
  bool _isPreview = false;
  bool _includeTranslation = false;
  bool _exporting = false;

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(
      appConfigProvider.select((state) => state.localeCode),
    );
    final exporter = ref.watch(lyricCardExporterProvider);
    String text(String key) =>
        AppI18n.tByLocaleCode(locale, 'player.lyric.card.$key');
    final cupertino = AppUiTheme.usesCupertino(context);
    final selected = (_selected.toList()..sort())
        .map((index) => widget.lines[index])
        .toList();
    final hasTranslation = selected.any(
      (line) => line.translation.trim().isNotEmpty,
    );

    void toggleTranslation(bool value) =>
        setState(() => _includeTranslation = value);

    return SafeArea(
      top: false,
      child: Column(
        children: [
          AppSheetHeader(title: text('title')),
          if (!_isPreview)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                '${text('select')} · ${_selected.length}/$_maxSelected',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
          if (_isPreview && hasTranslation)
            AppListTile(
              title: Text(text('translation')),
              onTap: _exporting
                  ? null
                  : () => toggleTranslation(!_includeTranslation),
              trailing: cupertino
                  ? CupertinoSwitch(
                      value: _includeTranslation,
                      onChanged: _exporting ? null : toggleTranslation,
                    )
                  : Switch(
                      value: _includeTranslation,
                      onChanged: _exporting ? null : toggleTranslation,
                    ),
            ),
          Expanded(
            child: _isPreview
                ? SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 410),
                        child: RepaintBoundary(
                          key: _artworkKey,
                          child: _LyricCardArtwork(
                            track: widget.track,
                            image: _image,
                            lines: selected,
                            accent: widget.accent,
                            includeTranslation: _includeTranslation,
                          ),
                        ),
                      ),
                    ),
                  )
                : _linePicker(cupertino),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                if (!_isPreview)
                  AppButton.filled(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => setState(() => _isPreview = true),
                    child: Text(text('preview')),
                  )
                else ...[
                  AppButton.text(
                    onPressed: _exporting
                        ? null
                        : () => setState(() => _isPreview = false),
                    child: Text(text('edit')),
                  ),
                  if (exporter.canSave)
                    AppButton.outlined(
                      onPressed: _exporting
                          ? null
                          : () => _export(exporter, text),
                      child: Text(text('save')),
                    ),
                  if (exporter.canShare)
                    Builder(
                      builder: (buttonContext) => AppButton.filled(
                        onPressed: _exporting
                            ? null
                            : () {
                                final box =
                                    buttonContext.findRenderObject()!
                                        as RenderBox;
                                final origin =
                                    box.localToGlobal(Offset.zero) & box.size;
                                _export(exporter, text, origin: origin);
                              },
                        child: Text(text('share')),
                      ),
                    ),
                  if (_exporting)
                    const SizedBox.square(
                      dimension: 20,
                      child: AppActivityIndicator(),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _linePicker(bool cupertino) {
    Widget row(int index) {
      final picked = _selected.contains(index);
      return Semantics(
        checked: picked,
        child: AppListTile(
          key: ValueKey('lyric-card-line-$index'),
          enabled: picked || _selected.length < _maxSelected,
          leading: Icon(
            picked
                ? (cupertino
                      ? CupertinoIcons.check_mark_circled_solid
                      : Icons.check_circle)
                : (cupertino
                      ? CupertinoIcons.circle
                      : Icons.radio_button_unchecked),
          ),
          title: Text(widget.lines[index].text.trim()),
          onTap: () => setState(() {
            if (picked) {
              _selected.remove(index);
            } else {
              _selected.add(index);
            }
          }),
        ),
      );
    }

    // Start at the playing line while keeping earlier lines scrollable above it.
    return CustomScrollView(
      key: const PageStorageKey('lyric-card-lines'),
      center: _listCenter,
      slivers: [
        SliverList.builder(
          itemCount: widget.currentLine,
          itemBuilder: (_, index) => row(widget.currentLine - index - 1),
        ),
        SliverList.builder(
          key: _listCenter,
          itemCount: widget.lines.length - widget.currentLine,
          itemBuilder: (_, index) => row(widget.currentLine + index),
        ),
      ],
    );
  }

  Future<void> _export(
    LyricCardExporter exporter,
    String Function(String) text, {
    Rect? origin,
  }) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      // Export the already painted preview, including its cover fallback.
      final boundary =
          _artworkKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: math.min(
          1080 / boundary.size.width,
          4096 / boundary.size.height,
        ),
      );
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      if (data == null) throw StateError('Unable to encode lyric card');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (origin != null) {
        await exporter.share(bytes, origin);
      } else {
        final result = await exporter.save(bytes);
        if (!mounted) return;
        switch (result) {
          case LyricCardSaveResult.saved:
            AppMessageService.showSuccess(text('saved'));
          case LyricCardSaveResult.permissionDenied:
            AppMessageService.showWarning(text('permission'));
          case LyricCardSaveResult.cancelled:
            break;
        }
      }
    } catch (_) {
      if (mounted) AppMessageService.showError(text('error'));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _LyricCardArtwork extends StatelessWidget {
  const _LyricCardArtwork({
    required this.track,
    required this.image,
    required this.lines,
    required this.accent,
    required this.includeTranslation,
  });

  final PlayerTrack track;
  final ImageProvider<Object>? image;
  final List<LyricLine> lines;
  final Color accent;
  final bool includeTranslation;

  @override
  Widget build(BuildContext context) {
    const paper = Color(0xfff7f3ea);
    const muted = Color(0xffcbc9c1);
    final ink = Color.lerp(const Color(0xff0f1112), accent, .15)!;
    final highlight = Color.lerp(accent, paper, .55)!;
    final artist = track.artist?.trim() ?? '';
    return MediaQuery.withNoTextScaling(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [ink, const Color(0xff141517)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox.square(
                      dimension: 54,
                      child: image == null
                          ? _coverPlaceholder(ink, highlight)
                          : Image(
                              image: image!,
                              fit: BoxFit.cover,
                              frameBuilder: (_, child, frame, _) =>
                                  frame == null
                                  ? _coverPlaceholder(ink, highlight)
                                  : child,
                              errorBuilder: (_, _, _) =>
                                  _coverPlaceholder(ink, highlight),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: paper,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (artist.isNotEmpty)
                          Text(
                            artist,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: muted, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(width: 28, height: 2, color: highlight),
              ),
              for (final line in lines) ...[
                const SizedBox(height: 14),
                Text(
                  line.text.trim(),
                  style: const TextStyle(
                    color: paper,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                if (includeTranslation &&
                    line.translation.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    line.translation.trim(),
                    style: const TextStyle(
                      color: muted,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 28),
              Text(
                'HE MUSIC',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: highlight,
                  fontSize: 10,
                  letterSpacing: 2.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverPlaceholder(Color ink, Color highlight) => ColoredBox(
    color: Color.lerp(ink, highlight, .15)!,
    child: Icon(Icons.music_note_rounded, color: highlight),
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../audio_playlist_player.dart';
import '../playlist_record.dart';
import 'bento_card_shell.dart';

class MusicPlaylistCardWidget extends ConsumerStatefulWidget {
  const MusicPlaylistCardWidget({
    super.key,
    required this.node,
    required this.payload,
    required this.theme,
    required this.relationHighlight,
    required this.showPaperGrain,
  });

  final BentoNode node;
  final MusicPlaylistPayload payload;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;

  @override
  ConsumerState<MusicPlaylistCardWidget> createState() =>
      _MusicPlaylistCardState();
}

class _MusicPlaylistCardState extends ConsumerState<MusicPlaylistCardWidget> {
  Timer? _carousel;
  int _index = 0;
  bool _showcaseEnabled = true;

  void _scheduleCarousel() {
    _carousel?.cancel();
    if (!_showcaseEnabled || widget.payload.tracks.length < 2) return;
    _carousel = Timer.periodic(const Duration(seconds: 6), (_) {
      setState(() => _index = (_index + 1) % widget.payload.tracks.length);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showcaseEnabled = TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    _scheduleCarousel();
  }

  @override
  void didUpdateWidget(covariant MusicPlaylistCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.payload.tracks.length;
    if (_index >= count) _index = 0;
    if (count != oldWidget.payload.tracks.length) _scheduleCarousel();
  }

  @override
  void dispose() {
    _carousel?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payload = widget.payload;
    final theme = widget.theme;
    final node = widget.node;
    final title = payload.title.isEmpty ? 'Playlist' : payload.title;
    final ink = theme.resolveNodePrimaryInk(node);
    final secondary = theme.resolveNodeSecondaryInk(node);
    final count = payload.tracks.length;
    final song = count == 0 ? null : payload.tracks[_index];
    final cover = song?.coverImageUrl ?? '';
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420);
    return BentoCardShell(
      node: node,
      theme: theme,
      backgroundColor: theme.resolveNodeBackground(node),
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(11),
      onTap: count == 0
          ? null
          : () => showAudioPlaylistSheet(
                context,
                title: title,
                subtitle: payload.subtitle,
                tracks: payload.tracks,
                autoAdvance: payload.playContinuously,
                theme: theme,
                songList: true,
                coverImageUrl: payload.coverImageUrl,
                initialSongIndex: _index,
              ),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(node.id),
      child: LayoutBuilder(builder: (context, box) {
        final stacked =
            box.maxHeight >= 180 && box.maxWidth < box.maxHeight * 1.35;
        final diskSize = stacked
            ? math.min(box.maxWidth * .76, box.maxHeight * .53)
            : math.min(96.0, math.min(box.maxWidth * .33, box.maxHeight));
        final record = AnimatedSwitcher(
          duration: duration,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: RotationTransition(
              turns: Tween(begin: -.13, end: 0.0).animate(animation),
              child: child,
            ),
          ),
          child: PlaylistRecord(
            key: ValueKey((song?.id, cover, payload.coverImageUrl)),
            size: diskSize,
            accent: theme.brandAccent,
            coverImageUrl: cover.isEmpty ? payload.coverImageUrl : cover,
          ),
        );
        final labels = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoAlignedText(
              title,
              node: node,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.resolveCardTitle(node.fontStyle, ink,
                  fontSize: (16 * node.titleScale).clamp(11.0, 19.0),
                  fontWeight:
                      node.isTitleBold ? FontWeight.w700 : FontWeight.w500),
            ),
            if (box.maxHeight >= 44)
              AnimatedSwitcher(
                duration: duration,
                transitionBuilder: playlistTrackTransition,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Column(
                  key: ValueKey(song?.id),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song?.title ?? 'Sin canciones',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            RochyTypography.sansBody(secondary, fontSize: 11)),
                    if (box.maxHeight >= 78 &&
                        (song?.artist.isNotEmpty ?? false))
                      Text(song!.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.metadata(secondary,
                              fontSize: 10)),
                  ],
                ),
              ),
          ],
        );
        return stacked
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  record,
                  const SizedBox(height: 10),
                  Flexible(child: labels),
                ],
              )
            : Row(children: [
                record,
                const SizedBox(width: 8),
                Expanded(child: labels),
              ]);
      }),
    );
  }
}

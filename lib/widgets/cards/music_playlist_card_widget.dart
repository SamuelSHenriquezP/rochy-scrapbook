import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../audio_playlist_player.dart';
import 'bento_card_shell.dart';

class MusicPlaylistCardWidget extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final title =
        payload.title.isEmpty ? 'Playlist de canciones' : payload.title;
    final ink = theme.resolveNodePrimaryInk(node);
    final secondary = theme.resolveNodeSecondaryInk(node);
    final count = payload.tracks.length;
    return BentoCardShell(
      node: node,
      theme: theme,
      backgroundColor: theme.resolveNodeBackground(node),
      relationHighlight: relationHighlight,
      showPaperGrain: showPaperGrain,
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
              ),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(node.id),
      child: LayoutBuilder(builder: (context, box) {
        final header = Row(
          children: [
            Icon(Icons.queue_music_rounded, size: 22, color: ink),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BentoAlignedText(
                    title,
                    node: node,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RochyTypography.resolveCardTitle(
                      node.fontStyle,
                      ink,
                      fontSize: 14 * node.titleScale,
                      fontWeight:
                          node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  Text(count == 1 ? '1 canción' : '$count canciones',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.metadata(secondary, fontSize: 10)),
                ],
              ),
            ),
          ],
        );
        if (box.maxHeight < 82 || count == 0) return Center(child: header);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header,
            const SizedBox(height: 6),
            Expanded(
              child: ClipRect(
                child: ListView(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  children: [
                    for (final song in payload.tracks.take(3))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          [song.title, if (song.artist.isNotEmpty) song.artist]
                              .join(' · '),
                          style:
                              RochyTypography.sansBody(secondary, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

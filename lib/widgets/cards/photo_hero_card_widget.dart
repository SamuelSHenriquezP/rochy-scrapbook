import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../../views/story_detail_view.dart';
import '../editorial_image.dart';
import 'bento_card_shell.dart';

/// Tarjeta fotográfica inmersiva con parallax sutil, gradiente orgánico inferior
/// y transición expansiva tipo Hero hacia el visor detallado de la historia.
class PhotoHeroCardWidget extends ConsumerStatefulWidget {
  const PhotoHeroCardWidget({
    super.key,
    required this.node,
    required this.payload,
    required this.theme,
    required this.relationHighlight,
    this.showPaperGrain = true,
  });

  final BentoNode node;
  final PhotoHeroPayload payload;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;

  @override
  ConsumerState<PhotoHeroCardWidget> createState() =>
      _PhotoHeroCardWidgetState();
}

class _PhotoHeroCardWidgetState extends ConsumerState<PhotoHeroCardWidget> {
  void _openStoryDetail() {
    HapticFeedback.lightImpact();
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 520),
        reverseTransitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: StoryDetailView(nodeId: widget.node.id),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleInk = widget.theme.resolveMediaOverlayInk(widget.node);
    final scrim = titleInk.computeLuminance() < .22
        ? const Color(0xFFFAF7F2)
        : const Color(0xFF1A110C);
    final showLabels = widget.node.showMediaLabels &&
        (widget.payload.title.isNotEmpty ||
            widget.payload.locationLabel.isNotEmpty ||
            widget.payload.dateLabel.isNotEmpty);

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      mediaFrame: true,
      backgroundColor: widget.theme.resolveNodeBackground(widget.node),
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      borderRadius: widget.node.borderRadius,
      onTap: _openStoryDetail,
      onLongPress: () => ref
          .read(bentoCanvasProvider.notifier)
          .toggleNodeFocus(widget.node.id),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Hero(
            tag: 'hero_photo_${widget.node.id}',
            child: EditorialImage(
              imageUrl: widget.payload.imageUrl,
              fallbackScene: EditorialFallbackScene.cafeSunlit,
              frame: widget.node.mediaFrame,
            ),
          ),

          // Gradiente orgánico inferior (solo si hay texto que resaltar)
          if (showLabels)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const <double>[0.35, 0.72, 1.0],
                  colors: <Color>[
                    Colors.transparent,
                    scrim.withValues(alpha: 0.30),
                    scrim.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),

          // Botón discreto de Foto Hablada (solo si tiene nota de voz adjunta)
          if (widget.payload.voiceNoteSource.trim().isNotEmpty)
            Positioned(
              top: 10,
              right: 10,
              child: Consumer(
                builder: (context, ref, _) {
                  final playing = ref.watch(
                    bentoCanvasProvider.select(
                      (s) =>
                          s.activeAudioNodeId == widget.node.id &&
                          s.isAudioPlaying,
                    ),
                  );
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(bentoCanvasProvider.notifier)
                          .toggleAudioPlayback(widget.node.id);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: playing
                            ? widget.theme.terracotta.withValues(alpha: 0.92)
                            : const Color(0xFF1F1612).withValues(alpha: 0.56),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.graphic_eq_rounded,
                            size: 14,
                            color: const Color(0xFFFAF7F2),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            playing ? 'Pausa' : 'Voz',
                            style: RochyTypography.metadata(
                              const Color(0xFFFAF7F2),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

          // Metadatos y título Serif incrustado (se adapta a tarjetas estrechas o verticales)
          if (showLabels)
            Positioned(
              left: 14,
              right: 14,
              bottom: 13,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 185;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (widget.payload.locationLabel.isNotEmpty ||
                          widget.payload.dateLabel.isNotEmpty)
                        Row(
                          children: <Widget>[
                            if (widget.payload.locationLabel.isNotEmpty)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: titleInk.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: titleInk.withValues(alpha: 0.30),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.location_on_rounded,
                                        size: 11,
                                        color: titleInk,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          widget.payload.locationLabel,
                                          maxLines: 2,
                                          softWrap: true,
                                          overflow: TextOverflow.ellipsis,
                                          style: RochyTypography.metadata(
                                            titleInk,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (!isNarrow &&
                                widget
                                    .payload.dateLabel.isNotEmpty) ...<Widget>[
                              if (widget.payload.locationLabel.isNotEmpty)
                                const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  widget.payload.dateLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.metadata(
                                    titleInk.withValues(alpha: 0.9),
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      if (isNarrow &&
                          widget.payload.dateLabel.isNotEmpty) ...<Widget>[
                        if (widget.payload.locationLabel.isNotEmpty)
                          const SizedBox(height: 4),
                        Text(
                          widget.payload.dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.metadata(
                            titleInk.withValues(alpha: 0.88),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                      if (widget.payload.title.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 6),
                        BentoAlignedText(
                          widget.payload.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          node: widget.node,
                          style: RochyTypography.resolveCardTitle(
                            widget.node.fontStyle,
                            titleInk,
                            fontSize:
                                (isNarrow ? 16 : 18.5) * widget.node.titleScale,
                            fontWeight: widget.node.isTitleBold
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

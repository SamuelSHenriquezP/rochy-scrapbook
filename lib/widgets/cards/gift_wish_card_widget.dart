import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../editorial_image.dart';
import 'bento_card_shell.dart';

/// Módulo táctil para ideas de regalo, flores o planes soñados juntos.
class GiftWishCardWidget extends ConsumerWidget {
  const GiftWishCardWidget({
    super.key,
    required this.node,
    required this.payload,
    required this.theme,
    required this.relationHighlight,
    this.showPaperGrain = true,
  });

  final BentoNode node;
  final GiftWishPayload payload;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bgColor = theme.resolveNodeBackground(node);
    final primaryInk = theme.resolveNodePrimaryInk(node);
    final secondaryInk = theme.resolveNodeSecondaryInk(node);

    final doneCount = payload.items.where((item) => item.isHighlighted).length;

    return BentoCardShell(
      theme: theme,
      node: node,
      backgroundColor: bgColor,
      relationHighlight: relationHighlight,
      showPaperGrain: showPaperGrain,
      padding: const EdgeInsets.all(15),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (payload.title.isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: primaryInk.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 14,
                    color: primaryInk,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BentoAlignedText(
                    payload.title,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    node: node,
                    style: RochyTypography.resolveCardTitle(
                      node.fontStyle,
                      primaryInk,
                      fontSize: 15.8 * node.titleScale,
                      fontWeight:
                          node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (payload.items.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: primaryInk.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$doneCount/${payload.items.length}',
                      style: RochyTypography.metadata(
                        secondaryInk,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 9),
          ],
          Expanded(
            child: ListView(
              primary: false,
              padding: EdgeInsets.zero,
              children: payload.items.asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(bentoCanvasProvider.notifier).toggleGiftWishItem(
                          node.id,
                          item.id,
                          index: index,
                        );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: <Widget>[
                        if (item.imageUrl.trim().isNotEmpty) ...<Widget>[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 34,
                              height: 34,
                              child: EditorialImage(
                                imageUrl: item.imageUrl,
                                fit: BoxFit.cover,
                                fallbackScene:
                                    EditorialFallbackScene.handsSunday,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Icon(
                          item.isHighlighted
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 15,
                          color: item.isHighlighted
                              ? (theme.nodeUsesLightInk(node)
                                  ? const Color(0xFFF3C69F)
                                  : theme.terracotta)
                              : secondaryInk,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.text,
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            style: RochyTypography.sansBody(
                              item.isHighlighted ? secondaryInk : primaryInk,
                              fontSize: 12.2,
                            ).copyWith(
                              decoration: item.isHighlighted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

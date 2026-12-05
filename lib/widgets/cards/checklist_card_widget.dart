import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import 'bento_card_shell.dart';

/// Tarjeta editorial tipo libreta de apuntes ("Detalles que amo") con
/// tipografía manuscrita y viñetas interactivas destacables.
class CheckListCardWidget extends ConsumerWidget {
  const CheckListCardWidget({
    super.key,
    required this.node,
    required this.payload,
    required this.theme,
    required this.relationHighlight,
    this.showPaperGrain = true,
  });

  final BentoNode node;
  final CheckListPayload payload;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bgColor = theme.resolveNodeBackground(node);
    final primaryInk = theme.resolveNodePrimaryInk(node);
    final secondaryInk = theme.resolveNodeSecondaryInk(node);

    final highlightedCount =
        payload.items.where((item) => item.isHighlighted).length;
    final accentMark = theme.nodeUsesLightInk(node)
        ? const Color(0xFFF3C69F)
        : theme.terracotta;

    return BentoCardShell(
      theme: theme,
      node: node,
      backgroundColor: bgColor,
      relationHighlight: relationHighlight,
      showPaperGrain: showPaperGrain,
      padding: const EdgeInsets.fromLTRB(15, 14, 14, 13),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (payload.title.isNotEmpty) ...<Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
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
                      fontSize: 18 * node.titleScale,
                      fontWeight:
                          node.isTitleBold ? FontWeight.w600 : FontWeight.w400,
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
                      '$highlightedCount/${payload.items.length}',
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
                    ref.read(bentoCanvasProvider.notifier).toggleCheckListItem(
                          node.id,
                          item.id,
                          index: index,
                        );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 1.5),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: Icon(
                              item.isHighlighted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              key: ValueKey<bool>(item.isHighlighted),
                              size: 15,
                              color: item.isHighlighted
                                  ? accentMark
                                  : primaryInk.withValues(alpha: 0.42),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: RochyTypography.sansBody(
                              item.isHighlighted ? primaryInk : secondaryInk,
                              fontSize: 12.6,
                              fontWeight: item.isHighlighted
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              height: 1.32,
                            ),
                            child: Text(
                              item.text,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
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
          if (payload.footerHint.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 11,
                  color: theme.brandAccent.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    payload.footerHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RochyTypography.metadata(
                      secondaryInk.withValues(alpha: 0.78),
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

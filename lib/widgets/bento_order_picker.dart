import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/bento_canvas_provider.dart';
import '../theme/rochy_theme.dart';

Future<void> showBentoOrderPicker(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _BentoOrderPicker(),
    );

class _BentoOrderPicker extends ConsumerWidget {
  const _BentoOrderPicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final notifier = ref.read(bentoCanvasProvider.notifier);
    final nodes = canvas.nodes;
    if (canvas.isActiveNotebookReadOnly) return const SizedBox.shrink();

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.74,
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.inkSecondary.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Orden de los módulos',
                        style: RochyTypography.brandTitle(theme.brandAccent)
                            .copyWith(fontSize: 21),
                      ),
                      Text(
                        'Arrastra o usa las flechas para acomodar tu cuaderno',
                        style: RochyTypography.metadata(
                          theme.inkSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent.withValues(alpha: 0.14),
                    foregroundColor: theme.brandAccent,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Listo'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
              buildDefaultDragHandles: false,
              itemCount: nodes.length,
              onReorderItem: (from, to) {
                HapticFeedback.selectionClick();
                notifier.moveNode(nodes[from].id, to - from);
              },
              itemBuilder: (context, index) {
                final node = nodes[index];
                final hidden = canvas.isHiddenSurpriseForViewer(node);
                return Container(
                  key: ValueKey('order_${node.id}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: theme.borderTint),
                  ),
                  child: Row(
                    children: <Widget>[
                      ReorderableDragStartListener(
                        index: index,
                        child: Tooltip(
                          message: 'Arrastrar módulo',
                          child: SizedBox(
                            width: 36,
                            height: 40,
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: theme.inkSecondary,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              hidden ? '🎁 Sorpresa sellada' : node.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.sansTitle(
                                theme.inkPrimary,
                                fontSize: 13.8,
                              ),
                            ),
                            Text(
                              '${node.type.displayName} · ${node.colSpan}×${node.rowSpan}',
                              style: RochyTypography.metadata(
                                theme.inkSecondary,
                                fontSize: 10.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Subir módulo',
                        visualDensity: VisualDensity.compact,
                        onPressed: index == 0
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                notifier.moveNode(node.id, -1);
                              },
                        icon: const Icon(Icons.keyboard_arrow_up_rounded),
                      ),
                      IconButton(
                        tooltip: 'Bajar módulo',
                        visualDensity: VisualDensity.compact,
                        onPressed: index == nodes.length - 1
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                notifier.moveNode(node.id, 1);
                              },
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/bento_canvas_provider.dart';

Future<void> showBentoOrderPicker(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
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
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Orden de los módulos',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Listo'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              buildDefaultDragHandles: false,
              itemCount: nodes.length,
              onReorderItem: (from, to) {
                notifier.moveNode(nodes[from].id, to - from);
              },
              itemBuilder: (context, index) {
                final node = nodes[index];
                final hidden = canvas.isHiddenSurpriseForViewer(node);
                return ListTile(
                  key: ValueKey('order_${node.id}'),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: ReorderableDragStartListener(
                    index: index,
                    child: Tooltip(
                      message: 'Arrastrar módulo',
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(Icons.drag_indicator_rounded,
                            color: theme.inkSecondary),
                      ),
                    ),
                  ),
                  title: Text(hidden ? 'Sorpresa' : node.displayTitle,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Subir módulo',
                        onPressed: index == 0
                            ? null
                            : () => notifier.moveNode(node.id, -1),
                        icon: const Icon(Icons.keyboard_arrow_up_rounded),
                      ),
                      IconButton(
                        tooltip: 'Bajar módulo',
                        onPressed: index == nodes.length - 1
                            ? null
                            : () => notifier.moveNode(node.id, 1),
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

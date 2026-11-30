import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/bento_canvas_provider.dart';

class BentoSizeControls extends StatelessWidget {
  const BentoSizeControls({
    super.key,
    required this.columns,
    required this.rows,
    required this.onChanged,
  });

  final int columns;
  final int rows;
  final void Function(int columns, int rows) onChanged;

  static const heights = ['Baja', 'Media', 'Alta', 'Muy alta', 'Extra alta'];

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final width in [1, 2])
                ChoiceChip(
                  avatar: Icon(width == 1
                      ? Icons.view_column_outlined
                      : Icons.view_agenda_outlined),
                  label: Text(width == 1 ? 'Medio ancho' : 'Ancho completo'),
                  selected: width == columns,
                  onSelected: (_) => onChanged(width, rows),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text('Altura · $rows de 20',
                    style: Theme.of(context).textTheme.labelLarge),
              ),
              IconButton.outlined(
                tooltip: 'Más bajo',
                icon: const Icon(Icons.remove_rounded),
                onPressed: rows > 1 ? () => onChanged(columns, rows - 1) : null,
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Más alto',
                icon: const Icon(Icons.add_rounded),
                onPressed:
                    rows < 20 ? () => onChanged(columns, rows + 1) : null,
              ),
            ],
          ),
        ],
      );
}

Future<void> showBentoSizePicker(BuildContext context, String nodeId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _BentoSizePicker(nodeId: nodeId),
    );

class _BentoSizePicker extends ConsumerWidget {
  const _BentoSizePicker({required this.nodeId});

  final String nodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canvas = ref.watch(bentoCanvasProvider);
    final nodes = canvas.nodes;
    final index = nodes.indexWhere((n) => n.id == nodeId);
    if (index < 0) return const SizedBox.shrink();
    final node = nodes[index];
    if (canvas.isActiveNotebookReadOnly ||
        canvas.isHiddenSurpriseForViewer(node)) {
      return const SizedBox.shrink();
    }
    final theme = ref.watch(activeRochyThemeProvider);
    void changeSize(int columns, int rows) {
      HapticFeedback.selectionClick();
      ref
          .read(bentoCanvasProvider.notifier)
          .resizeNode(nodeId, colSpan: columns, rowSpan: rows);
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
          child: Row(children: [
            const Expanded(
              child: Text('Tamaño de la tarjeta',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            ),
            IconButton(
              tooltip: 'Listo',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.check_rounded),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: BentoSizeControls(
            columns: node.colSpan,
            rows: node.rowSpan,
            onChanged: changeSize,
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: 100,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: 10,
            itemBuilder: (context, i) {
              final cols = i % 2 + 1;
              final rows = i ~/ 2 + 1;
              final selected = node.colSpan == cols && node.rowSpan == rows;
              final label =
                  '${cols == 1 ? 'Medio ancho' : 'Ancho completo'} · ${BentoSizeControls.heights[rows - 1]}';
              return Semantics(
                selected: selected,
                button: true,
                label: label,
                child: Material(
                  color: selected
                      ? theme.brandAccent.withValues(alpha: 0.12)
                      : theme.ivorySurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      width: selected ? 2 : 1,
                      color: selected ? theme.brandAccent : theme.borderTint,
                    ),
                  ),
                  child: InkWell(
                    key: ValueKey('bento_size_${cols}x$rows'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => changeSize(cols, rows),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(children: [
                        Expanded(
                          child: Center(
                            child: Container(
                              width: cols == 1 ? 32 : 68,
                              height: 12.0 + rows * 6,
                              decoration: BoxDecoration(
                                color: theme.brandAccent
                                    .withValues(alpha: selected ? 0.85 : 0.3),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: selected
                                  ? const Icon(Icons.check,
                                      size: 16, color: Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                        Text(label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            style: TextStyle(
                                fontSize: 12, color: theme.inkPrimary)),
                      ]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

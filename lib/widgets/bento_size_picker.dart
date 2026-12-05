import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/bento_canvas_provider.dart';
import '../theme/rochy_theme.dart';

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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final width in [1, 2])
              ChoiceChip(
                avatar: Icon(
                  width == 1
                      ? Icons.view_column_outlined
                      : Icons.view_agenda_outlined,
                  size: 16,
                ),
                label: Text(width == 1 ? 'Medio ancho' : 'Ancho completo'),
                selected: width == columns,
                onSelected: (_) => onChanged(width, rows),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Altura · $rows de 20',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton.outlined(
                tooltip: 'Más bajo',
                icon: const Icon(Icons.remove_rounded, size: 18),
                onPressed: rows > 1 ? () => onChanged(columns, rows - 1) : null,
              ),
              const SizedBox(width: 6),
              IconButton.outlined(
                tooltip: 'Más alto',
                icon: const Icon(Icons.add_rounded, size: 18),
                onPressed:
                    rows < 20 ? () => onChanged(columns, rows + 1) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> showBentoSizePicker(BuildContext context, String nodeId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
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

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.74,
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: theme.inkSecondary.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Tamaño de la tarjeta',
                    style: RochyTypography.brandTitle(
                      theme.brandAccent,
                    ).copyWith(fontSize: 22),
                  ),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent.withValues(alpha: 0.14),
                    foregroundColor: theme.brandAccent,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Listo'),
                ),
              ],
            ),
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
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 102,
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
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        width: selected ? 2 : 1,
                        color: selected ? theme.brandAccent : theme.borderTint,
                      ),
                    ),
                    child: InkWell(
                      key: ValueKey('bento_size_${cols}x$rows'),
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => changeSize(cols, rows),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: cols == 1 ? 34 : 72,
                                  height: 12.0 + rows * 6,
                                  decoration: BoxDecoration(
                                    color: theme.brandAccent.withValues(
                                      alpha: selected ? 0.88 : 0.26,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: selected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: RochyTypography.metadata(
                                selected ? theme.brandAccent : theme.inkPrimary,
                                fontSize: 11.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';

/// Buscador global que recorre todos los cuadernos visibles (títulos, lugares,
/// etiquetas y notas) y salta directamente al recuerdo encontrado.
Future<void> showGlobalSearchSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _GlobalSearchSheetBody(),
  );
}

class _GlobalSearchSheetBody extends ConsumerStatefulWidget {
  const _GlobalSearchSheetBody();

  @override
  ConsumerState<_GlobalSearchSheetBody> createState() =>
      _GlobalSearchSheetBodyState();
}

class _GlobalSearchSheetBodyState
    extends ConsumerState<_GlobalSearchSheetBody> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final q = _query.trim().toLowerCase();

    final matches = <({RochyNotebook book, BentoNode node})>[];
    for (final book in canvas.visibleNotebooks) {
      for (final node in book.nodes) {
        if (canvas.isHiddenSurpriseForViewer(node)) continue;
        if (q.isEmpty) {
          matches.add((book: book, node: node));
        } else if (node.searchableText.contains(q) ||
            book.entity.name.toLowerCase().contains(q)) {
          matches.add((book: book, node: node));
        }
      }
    }

    matches.sort(
      (a, b) => b.node.effectiveUpdatedAt.compareTo(a.node.effectiveUpdatedAt),
    );
    final shown = q.isEmpty ? matches.take(15).toList() : matches;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.82,
      padding: EdgeInsets.fromLTRB(18, 12, 18, 16 + bottomInset),
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.inkSecondary.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Buscar en tus cuadernos',
                  style: RochyTypography.brandTitle(theme.brandAccent)
                      .copyWith(fontSize: 22),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: theme.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Palabra, lugar, canción, etiqueta…',
              hintStyle: RochyTypography.metadata(
                theme.inkSecondary,
                fontSize: 12.5,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: theme.brandAccent,
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: theme.inkSecondary,
                      ),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: theme.ivorySurface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.borderTint),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.borderTint),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.brandAccent, width: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            q.isEmpty
                ? 'Recientes en todos los cuadernos'
                : '${shown.length} resultado(s)',
            style: RochyTypography.metadata(
              theme.inkSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                      'No encontramos recuerdos con “$_query”.',
                      textAlign: TextAlign.center,
                      style: RochyTypography.sansBody(
                        theme.inkSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  )
                : ListView.separated(
                    physics: const BouncingScrollPhysics(),
                    itemCount: shown.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final hit = shown[index];
                      final node = hit.node;
                      final book = hit.book;
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final notifier =
                              ref.read(bentoCanvasProvider.notifier);
                          if (canvas.activeNotebookId != book.entity.id) {
                            notifier.switchNotebook(book.entity.id);
                          }
                          notifier.setTabIndex(0);
                          notifier.toggleNodeFocus(node.id);
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: theme.ivorySurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: theme.borderTint),
                          ),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: theme.brandAccent
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.auto_awesome_mosaic_rounded,
                                  size: 16,
                                  color: theme.brandAccent,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      node.displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: RochyTypography.sansTitle(
                                        theme.inkPrimary,
                                        fontSize: 13.8,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${book.entity.name} · ${node.type.displayName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: RochyTypography.metadata(
                                        theme.inkSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 13,
                                color: theme.inkSecondary,
                              ),
                            ],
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

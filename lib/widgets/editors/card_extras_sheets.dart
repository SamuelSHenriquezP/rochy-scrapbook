import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../staggered_bento_grid.dart';

const List<String> _kQuickReactions = <String>[
  '❤️',
  '🥰',
  '🥹',
  '😂',
  '✨',
  '🔥',
];

/// Hoja privada de notas y reacciones de una tarjeta (sin ensuciar el lienzo).
Future<void> showCardNotesAndReactionsSheet(
  BuildContext context,
  WidgetRef ref,
  BentoNode initialNode,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CardNotesAndReactionsBody(nodeId: initialNode.id),
  );
}

class _CardNotesAndReactionsBody extends ConsumerStatefulWidget {
  const _CardNotesAndReactionsBody({required this.nodeId});

  final String nodeId;

  @override
  ConsumerState<_CardNotesAndReactionsBody> createState() =>
      _CardNotesAndReactionsBodyState();
}

class _CardNotesAndReactionsBodyState
    extends ConsumerState<_CardNotesAndReactionsBody> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _send() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.selectionClick();
    ref.read(bentoCanvasProvider.notifier).addNodeComment(
          nodeId: widget.nodeId,
          text: text,
        );
    _ctrl.clear();
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${local.day}/${local.month} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final node = canvas.nodes.where((n) => n.id == widget.nodeId).firstOrNull;
    if (node == null) return const SizedBox.shrink();

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final myReaction = node.reactions[canvas.viewerAuthor];
    final readOnly = canvas.isActiveNotebookReadOnly;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 18 + bottomInset),
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Notas y reacciones',
                      style: RochyTypography.brandTitle(theme.brandAccent)
                          .copyWith(fontSize: 21),
                    ),
                    Text(
                      node.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: theme.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Reacciones rápidas
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.borderTint),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: _kQuickReactions.map((emoji) {
                final selected = myReaction == emoji;
                return GestureDetector(
                  onTap: readOnly
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(bentoCanvasProvider.notifier)
                              .toggleNodeReaction(
                                nodeId: node.id,
                                emoji: emoji,
                              );
                        },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? theme.brandAccent.withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      border: selected
                          ? Border.all(
                              color: theme.brandAccent.withValues(alpha: 0.5),
                            )
                          : null,
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 20)),
                  ),
                );
              }).toList(),
            ),
          ),

          if (node.reactions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: node.reactions.entries.map((entry) {
                final who = canvas.authorLabelFor(entry.key);
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: theme.borderTint),
                  ),
                  child: Text(
                    '${entry.value} ${who.isNotEmpty ? who : entry.key}',
                    style: RochyTypography.metadata(
                      theme.inkPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 14),

          // Hilo de notas (solo visible aquí, nunca sobre el lienzo)
          Flexible(
            child: node.comments.isEmpty && node.partnerReplyText.trim().isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'Todavía no hay notas en esta tarjeta.\nLas notas se guardan aquí sin recargar el tablero.',
                        textAlign: TextAlign.center,
                        style: RochyTypography.sansBody(
                          theme.inkSecondary,
                          fontSize: 12.8,
                          height: 1.45,
                        ),
                      ),
                    ),
                  )
                : ListView(
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(),
                    children: <Widget>[
                      if (node.partnerReplyText.trim().isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.ivorySurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: theme.borderTint),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                canvas.authorLabelFor(node.partnerReplyAuthor),
                                style: RochyTypography.metadata(
                                  theme.terracotta,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                node.partnerReplyText.trim(),
                                style: RochyTypography.sansBody(
                                  theme.inkPrimary,
                                  fontSize: 13.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final comment in node.comments)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.fromLTRB(13, 10, 8, 10),
                          decoration: BoxDecoration(
                            color: theme.ivorySurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: theme.borderTint),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Text(
                                          canvas.authorLabelFor(
                                            comment.authorId,
                                          ),
                                          style: RochyTypography.metadata(
                                            comment.authorId == 'rochy'
                                                ? theme.terracotta
                                                : theme.espresso,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _formatDateTime(comment.createdAt),
                                          style: RochyTypography.metadata(
                                            theme.inkSecondary,
                                            fontSize: 10.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      comment.text,
                                      style: RochyTypography.sansBody(
                                        theme.inkPrimary,
                                        fontSize: 13.3,
                                        height: 1.38,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!readOnly &&
                                  comment.authorId == canvas.viewerAuthor)
                                IconButton(
                                  tooltip: 'Eliminar nota',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 17,
                                    color: theme.inkSecondary,
                                  ),
                                  onPressed: () {
                                    ref
                                        .read(bentoCanvasProvider.notifier)
                                        .deleteNodeComment(
                                          nodeId: node.id,
                                          commentId: comment.id,
                                        );
                                  },
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),

          if (!readOnly) ...<Widget>[
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: RochyTypography.sansBody(
                      theme.inkPrimary,
                      fontSize: 13.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Escribe una nota corta…',
                      hintStyle: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 12.5,
                      ),
                      filled: true,
                      fillColor: theme.ivorySurface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide(color: theme.borderTint),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide:
                            BorderSide(color: theme.brandAccent, width: 1.4),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                  ),
                  onPressed: _send,
                  icon: const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Hoja para mover o duplicar una tarjeta hacia otro cuaderno editable.
Future<void> showTransferNodeSheet(
  BuildContext context,
  WidgetRef ref,
  BentoNode node,
) async {
  final canvas = ref.read(bentoCanvasProvider);
  final theme = ref.read(activeRochyThemeProvider);
  final writableBooks = canvas.visibleNotebooks
      .where((b) => !b.entity.isReadOnlyFor(canvas.viewerAuthor))
      .toList();

  var copyMode = true;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
            decoration: BoxDecoration(
              color: theme.canvasBackground,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(30)),
              border: Border.all(color: theme.borderTint),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 14),
                Text(
                  'Mover o duplicar tarjeta',
                  style: RochyTypography.brandTitle(theme.brandAccent)
                      .copyWith(fontSize: 21),
                ),
                const SizedBox(height: 4),
                Text(
                  node.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.metadata(
                    theme.inkSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Duplicar')),
                        selected: copyMode,
                        onSelected: (_) => setSheetState(() => copyMode = true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Mover')),
                        selected: !copyMode,
                        onSelected: (_) =>
                            setSheetState(() => copyMode = false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final book in writableBooks)
                  if (copyMode || book.entity.id != canvas.activeNotebookId)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          final ok = ref
                              .read(bentoCanvasProvider.notifier)
                              .transferNodeToNotebook(
                                nodeId: node.id,
                                targetNotebookId: book.entity.id,
                                copy: copyMode,
                              );
                          Navigator.of(sheetContext).pop();
                          if (ok && context.mounted) {
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  copyMode
                                      ? 'Tarjeta duplicada en «${book.entity.name}».'
                                      : 'Tarjeta movida a «${book.entity.name}».',
                                ),
                              ),
                            );
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: theme.ivorySurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: theme.borderTint),
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                book.entity.id == canvas.activeNotebookId
                                    ? Icons.copy_all_rounded
                                    : Icons.book_rounded,
                                size: 18,
                                color: theme.brandAccent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  book.entity.id == canvas.activeNotebookId
                                      ? '${book.entity.name} (este cuaderno)'
                                      : book.entity.name,
                                  style: RochyTypography.sansTitle(
                                    theme.inkPrimary,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: theme.inkSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Exporta cualquier tarjeta como imagen PNG en alta calidad lista para compartir.
Future<void> showExportCardImageSheet(
  BuildContext context,
  WidgetRef ref,
  BentoNode node,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ExportCardImageSheetBody(node: node),
  );
}

class _ExportCardImageSheetBody extends ConsumerStatefulWidget {
  const _ExportCardImageSheetBody({required this.node});

  final BentoNode node;

  @override
  ConsumerState<_ExportCardImageSheetBody> createState() =>
      _ExportCardImageSheetBodyState();
}

class _ExportCardImageSheetBodyState
    extends ConsumerState<_ExportCardImageSheetBody> {
  final GlobalKey _repaintKey = GlobalKey();
  bool _exporting = false;

  Future<void> _exportAndShare() async {
    if (_exporting) return;
    HapticFeedback.lightImpact();
    setState(() => _exporting = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('No se pudo capturar la tarjeta.');
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) throw StateError('No se pudo codificar PNG.');
      final bytes = byteData.buffer.asUint8List();

      final safeName = 'us_card_${DateTime.now().millisecondsSinceEpoch}.png';
      if (kIsWeb) {
        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[
              XFile.fromData(
                bytes,
                mimeType: 'image/png',
                name: safeName,
              ),
            ],
            text: widget.node.displayTitle,
          ),
        );
        return;
      }

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path, mimeType: 'image/png')],
          text: widget.node.displayTitle,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('No se pudo exportar la tarjeta.')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final cardHeight = (widget.node.rowSpan * 92.0).clamp(180.0, 360.0);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 26),
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.inkSecondary.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Guardar o compartir tarjeta',
                  style: RochyTypography.brandTitle(theme.brandAccent)
                      .copyWith(fontSize: 20),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: theme.inkSecondary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          RepaintBoundary(
            key: _repaintKey,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    theme.canvasBackground,
                    theme.canvasSecondary,
                  ],
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(
                    height: cardHeight,
                    width: double.infinity,
                    child: IgnorePointer(
                      child: buildPolymorphicBentoCard(
                        node: widget.node.copyWith(colSpan: 2),
                        theme: theme,
                        showPaperGrain: canvas.showPaperGrain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'US · ${canvas.entity.name}',
                    style: RochyTypography.metadata(
                      theme.inkSecondary.withValues(alpha: 0.75),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: theme.brandAccent,
                foregroundColor: const Color(0xFFFAF7F2),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: const StadiumBorder(),
              ),
              onPressed: _exporting ? null : _exportAndShare,
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFFAF7F2),
                      ),
                    )
                  : const Icon(Icons.ios_share_rounded, size: 18),
              label: Text(
                _exporting ? 'Generando imagen…' : 'Compartir imagen en alta calidad',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

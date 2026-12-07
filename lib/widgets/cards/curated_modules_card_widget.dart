import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../editorial_image.dart';
import 'bento_card_shell.dart';

/// Renderizador dedicado para los 9 módulos curados con personalidad visual propia:
/// Proyectos Juntos, Por Ver & Leer, Nuestra Futura Casa, No Olvidar & Alergias,
/// Sus Flores & Plantas, Ciclo & Mimos, Sus Sueños, Muro de Orgullo y Subrayados.
class CuratedModulesCardWidget extends ConsumerStatefulWidget {
  const CuratedModulesCardWidget({
    super.key,
    required this.node,
    required this.theme,
    required this.relationHighlight,
    this.showPaperGrain = true,
  });

  final BentoNode node;
  final RochyThemeData theme;
  final BentoRelationHighlight relationHighlight;
  final bool showPaperGrain;

  @override
  ConsumerState<CuratedModulesCardWidget> createState() =>
      _CuratedModulesCardWidgetState();
}

class _CuratedModulesCardWidgetState
    extends ConsumerState<CuratedModulesCardWidget> {
  String _watchStatusTab = 'todo';
  int _selectedRoomIndex = 0;
  int _selectedHighlightIndex = 0;
  int _selectedProudIndex = 0;

  void _openDetailDialog({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color accent,
    required List<Widget> children,
    List<Widget>? actions,
  }) {
    final theme = widget.theme;
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: theme.ivorySurface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: theme.borderTint),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, size: 18, color: accent),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        title,
                        style: RochyTypography.cardSerifTitle(
                          theme.inkPrimary,
                          fontSize: 19.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ...children,
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (actions != null) ...actions,
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: Text(
                        'Cerrar',
                        style: RochyTypography.sansTitle(
                          theme.brandAccent,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final theme = widget.theme;
    final bgColor = theme.resolveNodeBackground(node);
    final primaryInk = theme.resolveNodePrimaryInk(node);
    final secondaryInk = theme.resolveNodeSecondaryInk(node);

    return switch (node.payload) {
      final TogetherProjectsPayload p =>
        _buildTogetherProjects(context, p, bgColor, primaryInk, secondaryInk),
      final WatchReadListPayload p =>
        _buildWatchReadList(context, p, bgColor, primaryInk, secondaryInk),
      final DreamHomePayload p =>
        _buildDreamHome(context, p, bgColor, primaryInk, secondaryInk),
      final CareNotesPayload p =>
        _buildCareNotes(context, p, bgColor, primaryInk, secondaryInk),
      final HerFlowersPayload p =>
        _buildHerFlowers(context, p, bgColor, primaryInk, secondaryInk),
      final CareCyclePayload p =>
        _buildCareCycle(context, p, bgColor, primaryInk, secondaryInk),
      final HerDreamsPayload p =>
        _buildHerDreams(context, p, bgColor, primaryInk, secondaryInk),
      final ProudMomentsPayload p =>
        _buildProudMoments(context, p, bgColor, primaryInk, secondaryInk),
      final BookHighlightsPayload p =>
        _buildBookHighlights(context, p, bgColor, primaryInk, secondaryInk),
      _ => const SizedBox.shrink(),
    };
  }

  // 1. PROYECTOS JUNTOS: Estilo taller/estudio con medidor de ganas de 5 puntos
  Widget _buildTogetherProjects(
    BuildContext context,
    TogetherProjectsPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final items = payload.items;
    final doneCount = items.where((e) => e.isDone).length;
    final dotAccent = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0xFFF3C69F)
        : widget.theme.terracotta;

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(5.5),
                decoration: BoxDecoration(
                  color: dotAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.handyman_rounded, size: 14, color: dotAccent),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15.2 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryInk.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$doneCount/${items.length}',
                  style: RochyTypography.metadata(
                    secondaryInk,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Expanded(
            child: ListView.separated(
              primary: false,
              padding: EdgeInsets.zero,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (_, i) {
                final item = items[i];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    final next = List<TogetherProjectItem>.of(items);
                    next[i] = item.copyWith(isDone: !item.isDone);
                    ref.read(bentoCanvasProvider.notifier).updateNode(
                          widget.node.copyWith(
                            payload: payload.copyWith(items: next),
                          ),
                        );
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: primaryInk.withValues(alpha: 0.055),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          item.isDone
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 15,
                          color: item.isDone ? widget.theme.sage : secondaryInk,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RochyTypography.sansBody(
                              item.isDone ? secondaryInk : primaryInk,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ).copyWith(
                              decoration: item.isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List<Widget>.generate(5, (d) {
                            final filled = d < item.eagerness;
                            return Container(
                              width: 5,
                              height: 5,
                              margin: const EdgeInsets.only(left: 2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: filled
                                    ? dotAccent
                                    : primaryInk.withValues(alpha: 0.16),
                              ),
                            );
                          }),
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

  // 2. POR VER & LEER JUNTOS: Estantería interactiva con 3 pestañas de estado
  Widget _buildWatchReadList(
    BuildContext context,
    WatchReadListPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final all = payload.entries;
    final filtered = all.where((e) => e.status == _watchStatusTab).toList();
    const tabs = <({String key, String label})>[
      (key: 'todo', label: 'Por ver'),
      (key: 'watching', label: 'Viendo'),
      (key: 'done', label: 'Vistos'),
    ];

    String nextStatus(String current) => switch (current) {
          'todo' => 'watching',
          'watching' => 'done',
          _ => 'todo',
        };

    IconData kindIcon(String kind) => switch (kind) {
          'book' => Icons.menu_book_rounded,
          'series' => Icons.tv_rounded,
          _ => Icons.movie_rounded,
        };

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.local_movies_rounded, size: 15, color: primaryInk),
              const SizedBox(width: 6),
              Expanded(
                child: BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15.2 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: primaryInk.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: tabs.map((tab) {
                final selected = _watchStatusTab == tab.key;
                final count = all.where((e) => e.status == tab.key).length;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _watchStatusTab = tab.key);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: selected
                            ? bgColor.withValues(alpha: 0.92)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${tab.label} ($count)',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RochyTypography.metadata(
                          selected ? primaryInk : secondaryInk,
                          fontSize: 9.8,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'Nada en esta pestaña todavía.',
                      style: RochyTypography.metadata(
                        secondaryInk.withValues(alpha: 0.8),
                        fontSize: 11,
                      ),
                    ),
                  )
                : ListView.builder(
                    primary: false,
                    padding: EdgeInsets.zero,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final entry = filtered[i];
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (ref
                              .read(bentoCanvasProvider)
                              .isActiveNotebookReadOnly) {
                            return;
                          }
                          HapticFeedback.selectionClick();
                          final updated = all
                              .map(
                                (e) => e.id == entry.id
                                    ? e.copyWith(status: nextStatus(e.status))
                                    : e,
                              )
                              .toList();
                          ref.read(bentoCanvasProvider.notifier).updateNode(
                                widget.node.copyWith(
                                  payload: payload.copyWith(entries: updated),
                                ),
                              );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                kindIcon(entry.kind),
                                size: 14,
                                color: secondaryInk,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  entry.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.sansBody(
                                    primaryInk,
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 13,
                                color: secondaryInk.withValues(alpha: 0.65),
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

  // 3. NUESTRA FUTURA CASA: Moodboard arquitectónico con pestañas por ambiente + foto
  Widget _buildDreamHome(
    BuildContext context,
    DreamHomePayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final ideas = payload.ideas;
    final rooms = <String>[];
    for (final idea in ideas) {
      if (!rooms.contains(idea.room)) rooms.add(idea.room);
    }
    final safeIdx =
        rooms.isEmpty ? 0 : _selectedRoomIndex.clamp(0, rooms.length - 1);
    final activeRoom = rooms.isEmpty ? null : rooms[safeIdx];
    final roomIdeas = activeRoom == null
        ? ideas
        : ideas.where((e) => e.room == activeRoom).toList();
    final photo = roomIdeas
        .map((e) => e.imageUrl)
        .firstWhere((u) => u.trim().isNotEmpty, orElse: () => '');

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: ideas.isEmpty
          ? null
          : () => _openDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.home_work_rounded,
                accent: widget.theme.brandAccent,
                children: ideas
                    .map(
                      (item) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: widget.theme.canvasBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: widget.theme.borderTint),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              item.room.toUpperCase(),
                              style: RochyTypography.metadata(
                                widget.theme.brandAccent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ).copyWith(letterSpacing: 0.8),
                            ),
                            const SizedBox(height: 4),
                            if (item.imageUrl.trim().isNotEmpty) ...<Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  height: 130,
                                  width: double.infinity,
                                  child: EditorialImage(
                                    imageUrl: item.imageUrl,
                                    fit: BoxFit.cover,
                                    fallbackScene:
                                        EditorialFallbackScene.cafeSunlit,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              item.idea,
                              style: RochyTypography.sansBody(
                                widget.theme.inkPrimary,
                                fontSize: 13.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.home_work_rounded, size: 15, color: primaryInk),
              const SizedBox(width: 6),
              Expanded(
                child: BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15.2 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (rooms.isNotEmpty) ...<Widget>[
            const SizedBox(height: 7),
            SizedBox(
              height: 24,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: rooms.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final selected = i == safeIdx;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedRoomIndex = i);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? primaryInk.withValues(alpha: 0.16)
                            : primaryInk.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        rooms[i],
                        style: RochyTypography.metadata(
                          primaryInk,
                          fontSize: 10.2,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (photo.isNotEmpty) ...<Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: double.infinity,
                  child: EditorialImage(
                    imageUrl: photo,
                    fit: BoxFit.cover,
                    fallbackScene: EditorialFallbackScene.cafeSunlit,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              roomIdeas.map((e) => e.idea).join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.sansBody(secondaryInk, fontSize: 11.6),
            ),
          ] else
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.zero,
                children: roomIdeas
                    .map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '⌜ ',
                              style: TextStyle(
                                color: secondaryInk,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                e.idea,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: RochyTypography.sansBody(
                                  primaryInk,
                                  fontSize: 12,
                                  height: 1.32,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }

  // 4. NO OLVIDAR & ALERGIAS: Tarjeta de cuidado con franja lateral y etiquetas de color
  Widget _buildCareNotes(
    BuildContext context,
    CareNotesPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final lightInk = widget.theme.nodeUsesLightInk(widget.node);

    ({String label, Color color}) badgeFor(String cat) => switch (cat) {
          'allergy' => (
              label: 'Alergia',
              color: lightInk ? const Color(0xFFFFB5A0) : widget.theme.terracotta
            ),
          'dislike' => (
              label: 'No le gusta',
              color: lightInk ? const Color(0xFFE5D2C2) : widget.theme.espresso
            ),
          _ => (
              label: 'Recordar',
              color: lightInk ? const Color(0xFFCDE3C6) : widget.theme.sage
            ),
        };

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.fromLTRB(0, 14, 14, 14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      child: Row(
        children: <Widget>[
          Container(
            width: 4,
            margin: const EdgeInsets.only(right: 11),
            decoration: BoxDecoration(
              color: widget.theme.terracotta.withValues(alpha: 0.72),
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(999),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.shield_outlined,
                      size: 15,
                      color: widget.theme.terracotta,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: BentoAlignedText(
                        payload.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        node: widget.node,
                        style: RochyTypography.resolveCardTitle(
                          widget.node.fontStyle,
                          primaryInk,
                          fontSize: 15.2 * widget.node.titleScale,
                          fontWeight: widget.node.isTitleBold
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    primary: false,
                    padding: EdgeInsets.zero,
                    itemCount: payload.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final item = payload.items[i];
                      final badge = badgeFor(item.category);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badge.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge.label,
                              style: RochyTypography.metadata(
                                badge.color,
                                fontSize: 9.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              item.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.sansBody(
                                primaryInk,
                                fontSize: 11.8,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 5. SUS FLORES & PLANTAS: Herbario botánico con foto, flores y nota de floristería
  Widget _buildHerFlowers(
    BuildContext context,
    HerFlowersPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final hasPhoto = payload.imageUrl.trim().isNotEmpty;
    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: () => _openDetailDialog(
        context: context,
        title: payload.title,
        icon: Icons.local_florist_rounded,
        accent: widget.theme.sage,
        children: <Widget>[
          if (hasPhoto) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 170,
                width: double.infinity,
                child: EditorialImage(
                  imageUrl: payload.imageUrl,
                  fit: BoxFit.cover,
                  fallbackScene: EditorialFallbackScene.cafeSunlit,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (payload.favoriteFlowers.isNotEmpty) ...<Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: payload.favoriteFlowers
                  .map(
                    (f) => Chip(
                      avatar: Icon(
                        Icons.local_florist_rounded,
                        size: 15,
                        color: widget.theme.sage,
                      ),
                      label: Text(f),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
          ],
          if (payload.preferredColors.isNotEmpty)
            Text(
              'Colores preferidos: ${payload.preferredColors}',
              style: RochyTypography.sansBody(
                widget.theme.inkPrimary,
                fontSize: 13.5,
              ),
            ),
          if (payload.floristNote.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              payload.floristNote,
              style: RochyTypography.sansBody(
                widget.theme.inkSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.local_florist_rounded,
                size: 15,
                color: widget.theme.sage,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15.2 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (hasPhoto)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: EditorialImage(
                      imageUrl: payload.imageUrl,
                      fit: BoxFit.cover,
                      fallbackScene: EditorialFallbackScene.cafeSunlit,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: payload.favoriteFlowers.map((flower) {
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: widget.theme.sage.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: widget.theme.sage.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      '✿ $flower',
                      style: RochyTypography.sansBody(
                        primaryInk,
                        fontSize: 11.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          if (payload.preferredColors.isNotEmpty ||
              payload.floristNote.isNotEmpty) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              payload.floristNote.isNotEmpty
                  ? payload.floristNote
                  : payload.preferredColors,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.metadata(secondaryInk, fontSize: 10.4),
            ),
          ],
        ],
      ),
    );
  }

  // 6. CICLO & MIMOS: Anillo lunar/circular de progreso + fase suave + antojos
  Widget _buildCareCycle(
    BuildContext context,
    CareCyclePayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final day = payload.currentCycleDay;
    final progress = (day / payload.cycleLengthDays).clamp(0.05, 1.0);
    final ringColor = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0xFFF3C69F)
        : widget.theme.terracotta;

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: () => _openDetailDialog(
        context: context,
        title: payload.title,
        icon: Icons.nightlight_round,
        accent: widget.theme.terracotta,
        children: <Widget>[
          Text(
            'Día $day de ${payload.cycleLengthDays} · ${payload.gentlePhaseLabel}',
            style: RochyTypography.sansTitle(
              widget.theme.terracotta,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Próximo ciclo estimado en ${payload.daysUntilNext} día(s).',
            style: RochyTypography.metadata(
              widget.theme.inkSecondary,
              fontSize: 12,
            ),
          ),
          if (payload.comfortCravings.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: payload.comfortCravings
                  .map((c) => Chip(label: Text(c)))
                  .toList(),
            ),
          ],
          if (payload.careNote.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              payload.careNote,
              style: RochyTypography.sansBody(
                widget.theme.inkPrimary,
                fontSize: 13.2,
                height: 1.45,
              ),
            ),
          ],
        ],
        actions: <Widget>[
          if (!ref.read(bentoCanvasProvider).isActiveNotebookReadOnly)
            FilledButton.tonal(
              onPressed: () {
                HapticFeedback.selectionClick();
                ref.read(bentoCanvasProvider.notifier).updateNode(
                      widget.node.copyWith(
                        payload: payload.copyWith(
                          lastStartDate: DateTime.now(),
                        ),
                      ),
                    );
                Navigator.of(context).pop();
              },
              child: const Text('Empezó hoy'),
            ),
        ],
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 60,
            height: 60,
            child: CustomPaint(
              painter: _CycleRingPainter(
                progress: progress,
                trackColor: primaryInk.withValues(alpha: 0.12),
                activeColor: ringColor,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '$day',
                      style: RochyTypography.cardSerifTitle(
                        primaryInk,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      'día',
                      style: RochyTypography.metadata(
                        secondaryInk,
                        fontSize: 9.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  payload.gentlePhaseLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.sansBody(
                    ringColor,
                    fontSize: 11.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (payload.comfortCravings.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 5),
                  Text(
                    payload.comfortCravings.take(3).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RochyTypography.metadata(
                      secondaryInk,
                      fontSize: 10.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 7. SUS SUEÑOS PERSONALES: Tarjeta estelar con "cómo apoyarla" y celebración al toque
  Widget _buildHerDreams(
    BuildContext context,
    HerDreamsPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final dreams = payload.dreams;
    final starAccent = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0xFFF6D58E)
        : const Color(0xFFC27B1E);

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 15, color: starAccent),
              const SizedBox(width: 6),
              Expanded(
                child: BentoAlignedText(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  node: widget.node,
                  style: RochyTypography.resolveCardTitle(
                    widget.node.fontStyle,
                    primaryInk,
                    fontSize: 15.2 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              primary: false,
              padding: EdgeInsets.zero,
              itemCount: dreams.length,
              separatorBuilder: (_, __) => Divider(
                height: 10,
                color: primaryInk.withValues(alpha: 0.09),
              ),
              itemBuilder: (_, i) {
                final item = dreams[i];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    final next = List<PersonalDreamItem>.of(dreams);
                    next[i] = item.copyWith(isAchieved: !item.isAchieved);
                    ref.read(bentoCanvasProvider.notifier).updateNode(
                          widget.node.copyWith(
                            payload: payload.copyWith(dreams: next),
                          ),
                        );
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          item.isAchieved
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          size: 16,
                          color: item.isAchieved ? starAccent : secondaryInk,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              item.dream,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.sansBody(
                                item.isAchieved ? secondaryInk : primaryInk,
                                fontSize: 12.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (item.howToSupport.isNotEmpty)
                              Text(
                                'Apoyo: ${item.howToSupport}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: RochyTypography.metadata(
                                  secondaryInk,
                                  fontSize: 10.4,
                                ),
                              ),
                          ],
                        ),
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

  // 8. MURO DE ORGULLO: Vitrina celebratoria con cinta dorada y foto destacada
  Widget _buildProudMoments(
    BuildContext context,
    ProudMomentsPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final entries = payload.entries;
    final safeIdx =
        entries.isEmpty ? 0 : _selectedProudIndex.clamp(0, entries.length - 1);
    final active = entries.isEmpty ? null : entries[safeIdx];
    final goldAccent = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0xFFF6D58E)
        : const Color(0xFFB8761A);

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: entries.isEmpty
          ? null
          : () => _openDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.emoji_events_rounded,
                accent: goldAccent,
                children: entries
                    .map(
                      (e) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: widget.theme.canvasBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: widget.theme.borderTint),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (e.imageUrl.trim().isNotEmpty) ...<Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  height: 140,
                                  width: double.infinity,
                                  child: EditorialImage(
                                    imageUrl: e.imageUrl,
                                    fit: BoxFit.cover,
                                    fallbackScene:
                                        EditorialFallbackScene.cafeSunlit,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Text(
                              e.title,
                              style: RochyTypography.cardSerifTitle(
                                widget.theme.inkPrimary,
                                fontSize: 16.5,
                              ),
                            ),
                            if (e.dateLabel.isNotEmpty)
                              Text(
                                e.dateLabel,
                                style: RochyTypography.metadata(
                                  goldAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            if (e.note.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 4),
                              Text(
                                e.note,
                                style: RochyTypography.sansBody(
                                  widget.theme.inkSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: goldAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.emoji_events_rounded, size: 12, color: goldAccent),
                    const SizedBox(width: 4),
                    Text(
                      'ORGULLO',
                      style: RochyTypography.metadata(
                        goldAccent,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ).copyWith(letterSpacing: 0.8),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (entries.length > 1)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(
                      () => _selectedProudIndex =
                          (_selectedProudIndex + 1) % entries.length,
                    );
                  },
                  child: Text(
                    '${safeIdx + 1}/${entries.length} ›',
                    style: RochyTypography.metadata(
                      secondaryInk,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (active != null && active.imageUrl.trim().isNotEmpty) ...<Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: SizedBox(
                  width: double.infinity,
                  child: EditorialImage(
                    imageUrl: active.imageUrl,
                    fit: BoxFit.cover,
                    fallbackScene: EditorialFallbackScene.cafeSunlit,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
          ] else
            const Spacer(),
          if (active != null) ...<Widget>[
            BentoAlignedText(
              active.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              node: widget.node,
              style: RochyTypography.resolveCardTitle(
                widget.node.fontStyle,
                primaryInk,
                fontSize: 16 * widget.node.titleScale,
                fontWeight:
                    widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (active.dateLabel.isNotEmpty || active.note.isNotEmpty) ...<Widget>[
              const SizedBox(height: 3),
              Text(
                active.note.isNotEmpty ? active.note : active.dateLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.metadata(secondaryInk, fontSize: 10.8),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // 9. SUBRAYADOS DE LIBROS: Página abierta con marca de resaltador cálido sobre la cita
  Widget _buildBookHighlights(
    BuildContext context,
    BookHighlightsPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final entries = payload.entries;
    final safeIdx = entries.isEmpty
        ? 0
        : _selectedHighlightIndex.clamp(0, entries.length - 1);
    final active = entries.isEmpty ? null : entries[safeIdx];
    final markerTint = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0x44F3C69F)
        : const Color(0x55F1D07A);

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(15),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: () {
        if (entries.length > 1) {
          HapticFeedback.selectionClick();
          setState(
            () => _selectedHighlightIndex =
                (_selectedHighlightIndex + 1) % entries.length,
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_stories_outlined, size: 14, color: secondaryInk),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  payload.title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.metadata(
                    secondaryInk,
                    fontSize: 9.8,
                    fontWeight: FontWeight.w700,
                  ).copyWith(letterSpacing: 0.8),
                ),
              ),
              if (entries.length > 1)
                Text(
                  '${safeIdx + 1}/${entries.length}',
                  style: RochyTypography.metadata(
                    secondaryInk,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const Spacer(),
          if (active != null) ...<Widget>[
            Text(
              '“${active.quote}”',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.editorialQuote(
                primaryInk,
                fontSize: 14.5 * widget.node.titleScale,
              ).copyWith(
                backgroundColor: markerTint,
                height: 1.45,
              ),
            ),
            const Spacer(),
            Text(
              <String>[
                if (active.bookTitle.isNotEmpty) active.bookTitle,
                if (active.author.isNotEmpty) active.author,
                if (active.page.isNotEmpty) 'p. ${active.page}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.metadata(
                secondaryInk,
                fontSize: 10.6,
                fontWeight: FontWeight.w600,
              ),
            ),
          ] else ...<Widget>[
            Text(
              'Agrega pasajes subrayados de sus libros favoritos.',
              style: RochyTypography.sansBody(secondaryInk, fontSize: 12.2),
            ),
            const Spacer(),
          ],
        ],
      ),
    );
  }
}

class _CycleRingPainter extends CustomPainter {
  const _CycleRingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 8) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0;
    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CycleRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

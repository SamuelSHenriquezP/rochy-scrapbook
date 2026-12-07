import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../editorial_image.dart';
import 'bento_card_shell.dart';

/// Renderizador unificado para los 6 módulos personales íntimos:
/// Botiquín Emocional, Manual de Ella/Él, Me Recordó a Ti, Diccionario Nuestro,
/// Sueños & Metas y Tarro de Razones.
class PersonalKeepsakeCardWidget extends ConsumerStatefulWidget {
  const PersonalKeepsakeCardWidget({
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
  ConsumerState<PersonalKeepsakeCardWidget> createState() =>
      _PersonalKeepsakeCardWidgetState();
}

class _PersonalKeepsakeCardWidgetState
    extends ConsumerState<PersonalKeepsakeCardWidget> {
  int _selectedComfortIndex = 0;
  int _selectedReasonIndex = 0;
  int _selectedDictIndex = 0;
  final math.Random _rng = math.Random();

  void _drawNextReason(int total) {
    if (total <= 1) return;
    HapticFeedback.lightImpact();
    setState(() {
      var next = _rng.nextInt(total);
      if (next == _selectedReasonIndex) {
        next = (_selectedReasonIndex + 1) % total;
      }
      _selectedReasonIndex = next;
    });
  }

  void _openEditorialDetailDialog({
    required BuildContext context,
    required String title,
    required IconData icon,
    required List<Widget> children,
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
                        color: theme.brandAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, size: 18, color: theme.brandAccent),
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
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(
                      'Cerrar',
                      style: RochyTypography.sansTitle(
                        theme.brandAccent,
                        fontSize: 13,
                      ),
                    ),
                  ),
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
      final ComfortKitPayload p =>
        _buildComfortKit(context, p, bgColor, primaryInk, secondaryInk),
      final HerManualPayload p =>
        _buildHerManual(context, p, bgColor, primaryInk, secondaryInk),
      final RemindsMeOfYouPayload p =>
        _buildRemindsMe(context, p, bgColor, primaryInk, secondaryInk),
      final OurDictionaryPayload p =>
        _buildDictionary(context, p, bgColor, primaryInk, secondaryInk),
      final BucketListPayload p =>
        _buildBucketList(context, p, bgColor, primaryInk, secondaryInk),
      final ReasonJarPayload p =>
        _buildReasonJar(context, p, bgColor, primaryInk, secondaryInk),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildComfortKit(
    BuildContext context,
    ComfortKitPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final entries = payload.entries;
    final safeIdx =
        entries.isEmpty ? 0 : _selectedComfortIndex.clamp(0, entries.length - 1);
    final active = entries.isEmpty ? null : entries[safeIdx];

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
          : () => _openEditorialDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.healing_rounded,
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
                            Text(
                              '${e.emoji}  ${e.moodLabel}',
                              style: RochyTypography.sansTitle(
                                widget.theme.brandAccent,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.whatHelps,
                              style: RochyTypography.sansBody(
                                widget.theme.inkPrimary,
                                fontSize: 13.2,
                                height: 1.45,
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
              Icon(Icons.healing_rounded, size: 15, color: primaryInk),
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
                    fontSize: 15.5 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (entries.isNotEmpty)
            SizedBox(
              height: 26,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final e = entries[i];
                  final selected = i == safeIdx;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedComfortIndex = i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? primaryInk.withValues(alpha: 0.16)
                            : primaryInk.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: primaryInk.withValues(
                            alpha: selected ? 0.35 : 0.12,
                          ),
                        ),
                      ),
                      child: Text(
                        '${e.emoji} ${e.moodLabel}',
                        style: RochyTypography.metadata(
                          primaryInk,
                          fontSize: 10.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Align(
                key: ValueKey<int>(safeIdx),
                alignment: Alignment.topLeft,
                child: Text(
                  active?.whatHelps ??
                      'Agrega qué la calma o alegra en cada momento.',
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.sansBody(
                    secondaryInk,
                    fontSize: 12.4,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHerManual(
    BuildContext context,
    HerManualPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final entries = payload.entries;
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
          : () => _openEditorialDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.auto_stories_rounded,
                children: entries
                    .map(
                      (e) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(
                              width: 112,
                              child: Text(
                                e.label,
                                style: RochyTypography.metadata(
                                  widget.theme.brandAccent,
                                  fontSize: 11.8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                e.value,
                                style: RochyTypography.sansBody(
                                  widget.theme.inkPrimary,
                                  fontSize: 13.2,
                                ),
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
              Icon(Icons.auto_stories_rounded, size: 15, color: primaryInk),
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
                    fontSize: 15.5 * widget.node.titleScale,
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
              itemCount: entries.length,
              separatorBuilder: (_, __) => Divider(
                height: 8,
                color: primaryInk.withValues(alpha: 0.10),
              ),
              itemBuilder: (_, i) {
                final item = entries[i];
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.label,
                      style: RochyTypography.metadata(
                        secondaryInk,
                        fontSize: 10.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.value,
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: RochyTypography.sansBody(
                          primaryInk,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w500,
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
    );
  }

  Widget _buildRemindsMe(
    BuildContext context,
    RemindsMeOfYouPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final items = payload.items;
    final first = items.isEmpty ? null : items.first;

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      onTap: items.isEmpty
          ? null
          : () => _openEditorialDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.wb_twilight_rounded,
                children: items
                    .map(
                      (item) => Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: widget.theme.canvasBackground,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: widget.theme.borderTint),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            if (item.imageUrl.trim().isNotEmpty) ...<Widget>[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  height: 150,
                                  width: double.infinity,
                                  child: EditorialImage(
                                    imageUrl: item.imageUrl,
                                    fit: BoxFit.cover,
                                    fallbackScene:
                                        EditorialFallbackScene.cafeSunlit,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            Text(
                              item.note,
                              style: RochyTypography.sansBody(
                                widget.theme.inkPrimary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            if (item.dateLabel.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 4),
                              Text(
                                item.dateLabel,
                                style: RochyTypography.metadata(
                                  widget.theme.inkSecondary,
                                  fontSize: 11,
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
              Icon(Icons.wb_twilight_rounded, size: 15, color: primaryInk),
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
              if (items.length > 1)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: primaryInk.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${items.length}',
                    style: RochyTypography.metadata(
                      primaryInk,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (first != null && first.imageUrl.trim().isNotEmpty) ...<Widget>[
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: double.infinity,
                  child: EditorialImage(
                    imageUrl: first.imageUrl,
                    fit: BoxFit.cover,
                    fallbackScene: EditorialFallbackScene.cafeSunlit,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              first.note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.sansBody(
                secondaryInk,
                fontSize: 11.8,
                height: 1.3,
              ),
            ),
          ] else
            Expanded(
              child: ListView(
                primary: false,
                padding: EdgeInsets.zero,
                children: items
                    .take(4)
                    .map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          '• ${item.note}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.sansBody(
                            secondaryInk,
                            fontSize: 12,
                            height: 1.32,
                          ),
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

  Widget _buildDictionary(
    BuildContext context,
    OurDictionaryPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final entries = payload.entries;
    final safeIdx =
        entries.isEmpty ? 0 : _selectedDictIndex.clamp(0, entries.length - 1);
    final active = entries.isEmpty ? null : entries[safeIdx];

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
          : () => _openEditorialDetailDialog(
                context: context,
                title: payload.title,
                icon: Icons.menu_book_rounded,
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
                            Text(
                              e.term,
                              style: RochyTypography.cardSerifTitle(
                                widget.theme.brandAccent,
                                fontSize: 17,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              e.meaning,
                              style: RochyTypography.sansBody(
                                widget.theme.inkPrimary,
                                fontSize: 13.2,
                                height: 1.4,
                              ),
                            ),
                            if (e.origin.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 4),
                              Text(
                                'Origen: ${e.origin}',
                                style: RochyTypography.metadata(
                                  widget.theme.inkSecondary,
                                  fontSize: 11,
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
              Icon(Icons.menu_book_rounded, size: 14, color: secondaryInk),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  payload.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.metadata(
                    secondaryInk,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (entries.length > 1)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(
                      () => _selectedDictIndex =
                          (_selectedDictIndex + 1) % entries.length,
                    );
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: primaryInk.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${safeIdx + 1}/${entries.length}',
                      style: RochyTypography.metadata(
                        primaryInk,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          if (active != null) ...<Widget>[
            Text(
              active.term,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.cardSerifTitle(
                primaryInk,
                fontSize: 19 * widget.node.titleScale,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              active.meaning,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.sansBody(
                secondaryInk,
                fontSize: 12.2,
                height: 1.35,
              ),
            ),
            if (active.origin.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                '— ${active.origin}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.metadata(
                  secondaryInk.withValues(alpha: 0.8),
                  fontSize: 10.2,
                ),
              ),
            ],
          ],
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildBucketList(
    BuildContext context,
    BucketListPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final goals = payload.goals;
    final doneCount = goals.where((g) => g.isDone).length;
    final progress = goals.isEmpty ? 0.0 : doneCount / goals.length;
    final accentMark = widget.theme.nodeUsesLightInk(widget.node)
        ? const Color(0xFFF3C69F)
        : widget.theme.sage;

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
              Icon(Icons.flag_rounded, size: 15, color: primaryInk),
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
                    fontSize: 15.5 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              Text(
                '$doneCount/${goals.length}',
                style: RochyTypography.metadata(
                  secondaryInk,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: primaryInk.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(accentMark),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              primary: false,
              padding: EdgeInsets.zero,
              itemCount: goals.length,
              itemBuilder: (_, index) {
                final goal = goals[index];
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) {
                      return;
                    }
                    HapticFeedback.selectionClick();
                    final nextGoals = List<BucketGoalItem>.of(goals);
                    nextGoals[index] = goal.copyWith(isDone: !goal.isDone);
                    ref.read(bentoCanvasProvider.notifier).updateNode(
                          widget.node.copyWith(
                            payload: payload.copyWith(goals: nextGoals),
                          ),
                        );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.5),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          goal.isDone
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 15,
                          color: goal.isDone ? accentMark : secondaryInk,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            goal.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: RochyTypography.sansBody(
                              goal.isDone ? secondaryInk : primaryInk,
                              fontSize: 12,
                            ).copyWith(
                              decoration: goal.isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        if (goal.stage.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryInk.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              goal.stage,
                              style: RochyTypography.metadata(
                                secondaryInk,
                                fontSize: 9.2,
                              ),
                            ),
                          ),
                        ],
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

  Widget _buildReasonJar(
    BuildContext context,
    ReasonJarPayload payload,
    Color bgColor,
    Color primaryInk,
    Color secondaryInk,
  ) {
    final reasons = payload.reasons;
    final safeIdx =
        reasons.isEmpty ? 0 : _selectedReasonIndex.clamp(0, reasons.length - 1);
    final current = reasons.isEmpty
        ? 'Agrega razones bonitas para sacar un papelito al azar.'
        : reasons[safeIdx];

    return BentoCardShell(
      theme: widget.theme,
      node: widget.node,
      backgroundColor: bgColor,
      relationHighlight: widget.relationHighlight,
      showPaperGrain: widget.showPaperGrain,
      padding: const EdgeInsets.all(14),
      onTap: () => _drawNextReason(reasons.length),
      onLongPress: () =>
          ref.read(bentoCanvasProvider.notifier).toggleNodeFocus(widget.node.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: primaryInk.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.volunteer_activism_rounded,
                  size: 14,
                  color: primaryInk,
                ),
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
                    fontSize: 15 * widget.node.titleScale,
                    fontWeight:
                        widget.node.isTitleBold ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (reasons.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: primaryInk.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${reasons.length} papelitos',
                    style: RochyTypography.metadata(
                      secondaryInk,
                      fontSize: 9.8,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: Container(
                  key: ValueKey<int>(safeIdx),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: primaryInk.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: primaryInk.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Text(
                    '“$current”',
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: RochyTypography.editorialQuote(
                      primaryInk,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              reasons.length > 1 ? 'Toca para sacar otra razón' : 'Tarro de razones',
              style: RochyTypography.metadata(
                secondaryInk.withValues(alpha: 0.8),
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

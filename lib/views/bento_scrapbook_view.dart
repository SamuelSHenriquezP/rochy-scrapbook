import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../services/rochy_backup_service.dart';
import '../services/rochy_share_receiver.dart';
import '../theme/rochy_theme.dart';
import '../widgets/bento_order_picker.dart';
import '../widgets/editors/couple_sync_sheet.dart';
import '../widgets/editors/entity_editor_sheet.dart';
import '../widgets/editors/global_search_sheet.dart';
import '../widgets/editors/module_picker_sheet.dart';
import '../widgets/editors/node_editor_sheet.dart';
import '../widgets/editors/notebook_switcher_sheet.dart';
import '../widgets/editors/rochy_photo_crop_sheet.dart';
import '../widgets/rochy_real_map_tab.dart';
import '../widgets/editorial_image.dart';
import '../widgets/staggered_bento_grid.dart';
import 'notebook_calendar_view.dart';

/// Pantalla principal de "US".
///
/// Combina el lienzo Bento Scrapbook en la pestaña [Home] con vistas finitas y
/// coherentes para [Moments] (grafo por etiquetas), [Map] (lugares con historia)
/// y [Settings] (temas editoriales, textura de papel y perfil de entidad).
class BentoScrapbookView extends ConsumerStatefulWidget {
  const BentoScrapbookView({super.key});

  @override
  ConsumerState<BentoScrapbookView> createState() => _BentoScrapbookViewState();
}

class _BentoScrapbookViewState extends ConsumerState<BentoScrapbookView> {
  @override
  void initState() {
    super.initState();
    RochyShareReceiver.attachListener(_handleIncomingShare);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await RochyShareReceiver.consumeInitialShare();
      if (initial != null && mounted) {
        _handleIncomingShare(initial);
      }
    });
  }

  void _handleIncomingShare(IncomingSharePayload share) {
    if (!mounted) return;
    showIncomingShareSheet(context, ref, share);
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);

    if (canvas.isBiometricEnabled && !canvas.isUnlocked) {
      return _BiometricLockScreen(theme: theme, entityName: canvas.entity.name);
    }

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(canvas.textScaleFactor),
      ),
      child: Scaffold(
        backgroundColor: theme.canvasBackground,
        extendBody: true,
        body: _CanvasAtmosphereBackdrop(
          theme: theme,
          atmosphere: canvas.entity.canvasAtmosphere,
          coverImageUrl: canvas.entity.coverImageUrl,
          child: SafeArea(
            bottom: false,
            child: Stack(
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () =>
                      ref.read(bentoCanvasProvider.notifier).clearNodeFocus(),
                  child: _SmoothTabStack(
                    index: canvas.activeTabIndex,
                    children: const <Widget>[
                      _HomeScrapbookTab(),
                      _MomentsGraphTab(),
                      RochyRealMapTab(),
                      _SettingsThemesTab(),
                      NotebookCalendarView(),
                    ],
                  ),
                ),
                // Velo superior muy sutil para que las tarjetas se desvanezcan al subir
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 16,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            theme.canvasBackground.withValues(alpha: 0.72),
                            theme.canvasBackground.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: _MinimalBottomNavBar(
          theme: theme,
          currentIndex: canvas.activeTabIndex,
          onSelect: (index) {
            HapticFeedback.selectionClick();
            ref.read(bentoCanvasProvider.notifier).setTabIndex(index);
          },
        ),
      ),
    );
  }
}

/// Pestaña 0: Lienzo principal Bento Scrapbook personalizable por el usuario.
class _HomeScrapbookTab extends ConsumerWidget {
  const _HomeScrapbookTab();

  Future<void> _openAddModule(BuildContext context, WidgetRef ref) async {
    if (ref.read(bentoCanvasProvider).isActiveNotebookReadOnly) return;
    final chosenType = await showModulePickerSheet(context, ref);
    if (chosenType == null || !context.mounted) return;
    await showNodeEditorSheet(context, ref, type: chosenType);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final selectedNode = canvas.selectedNode;
    final visibleNodes = canvas.visibleCanvasNodes;

    return CustomScrollView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (canvas.isActiveNotebookReadOnly)
                      const SizedBox(width: 40)
                    else
                      _HeaderActionButton(
                        icon: canvas.isEditMode
                            ? Icons.check_rounded
                            : Icons.tune_rounded,
                        tooltip: canvas.isEditMode
                            ? 'Terminar edición'
                            : 'Editar y reordenar tarjetas',
                        active: canvas.isEditMode,
                        theme: theme,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(bentoCanvasProvider.notifier)
                              .toggleEditMode();
                        },
                      ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          showNotebookSwitcherSheet(context, ref);
                        },
                        onLongPress: canvas.isActiveNotebookReadOnly
                            ? null
                            : () => showEntityEditorSheet(context, ref),
                        child: Column(
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (canvas.isNosotrosActive) ...<Widget>[
                                  Icon(
                                    Icons.favorite_rounded,
                                    size: 16,
                                    color: theme.terracotta,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: Text(
                                    canvas.entity.name,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: RochyTypography.brandTitle(
                                      theme.brandAccent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color:
                                      theme.brandAccent.withValues(alpha: 0.7),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (canvas.isActiveNotebookReadOnly)
                      const SizedBox(width: 40)
                    else
                      _HeaderActionButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Añadir módulo',
                        active: true,
                        theme: theme,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _openAddModule(context, ref);
                        },
                      ),
                  ],
                ),
                if (canvas.isActiveNotebookReadOnly)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.sage.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: theme.sage.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '👁 Solo vista · Compartido por ${canvas.authorLabelFor(canvas.entity.ownerAuthorId).isNotEmpty ? canvas.authorLabelFor(canvas.entity.ownerAuthorId) : canvas.otherPartnerDisplayName}',
                        style: RochyTypography.metadata(
                          theme.sage,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (canvas.isEditMode && !canvas.isActiveNotebookReadOnly)
                  TextButton.icon(
                    onPressed: canvas.nodes.length < 2
                        ? null
                        : () => showBentoOrderPicker(context),
                    icon: const Icon(Icons.reorder_rounded),
                    label: const Text('Ordenar módulos'),
                  ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  child: selectedNode == null
                      ? const SizedBox(height: 4)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 2),
                          child: _RelationFocusBanner(
                            theme: theme,
                            selectedNode: selectedNode,
                            linkedCount: canvas.relatedNodeIds.length,
                            isConnectingMode: canvas.isConnectingMode,
                            canEdit: !canvas.isActiveNotebookReadOnly,
                            onEdit: () {
                              if (canvas
                                  .isHiddenSurpriseForViewer(selectedNode)) {
                                final who = canvas
                                    .authorLabelFor(selectedNode.authorId);
                                ScaffoldMessenger.maybeOf(context)
                                    ?.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      '🎁 Esta sorpresa de $who se revelará cuando te la entregue',
                                    ),
                                  ),
                                );
                                return;
                              }
                              showNodeEditorSheet(
                                context,
                                ref,
                                type: selectedNode.type,
                                existingNode: selectedNode,
                              );
                            },
                            onClear: () => ref
                                .read(bentoCanvasProvider.notifier)
                                .clearNodeFocus(),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        if (canvas.entity.showWelcomeBanner)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: theme.ivorySurface.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: theme.borderTint),
                ),
                child: Row(
                  children: <Widget>[
                    ClipOval(
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: canvas.entity.coverImageUrl.trim().isNotEmpty
                            ? EditorialImage(
                                imageUrl: canvas.entity.coverImageUrl,
                                fit: BoxFit.cover,
                                fallbackScene:
                                    EditorialFallbackScene.cafeSunlit,
                              )
                            : Container(
                                color:
                                    theme.brandAccent.withValues(alpha: 0.14),
                                child: Icon(
                                  Icons.favorite_rounded,
                                  size: 20,
                                  color: theme.brandAccent,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            canvas.entity.subtitle.trim().isNotEmpty
                                ? canvas.entity.subtitle
                                : canvas.entity.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RochyTypography.cardSerifTitle(
                              theme.inkPrimary,
                              fontSize: 15.5,
                            ),
                          ),
                          if (canvas.entity.shortBio.trim().isNotEmpty)
                            Text(
                              canvas.entity.shortBio,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.sansBody(
                                theme.inkSecondary,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (canvas.nodes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      color: theme.brandAccent.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.brandAccent.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Icon(
                      canvas.isNosotrosActive
                          ? Icons.favorite_rounded
                          : Icons.auto_awesome_mosaic_rounded,
                      size: 34,
                      color: theme.brandAccent,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    canvas.isNosotrosActive
                        ? 'Lienzo compartido para ${canvas.partnerBName} & ${canvas.partnerAName}'
                        : 'Tu lienzo de ${canvas.entity.name} está listo',
                    textAlign: TextAlign.center,
                    style: RochyTypography.cardSerifTitle(
                      theme.inkPrimary,
                      fontSize: 21,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    canvas.isNosotrosActive
                        ? 'Agreguen fotos, lugares, promesas, cartas o preguntas para llenar este espacio juntos.'
                        : (canvas.isTalkingAboutHim
                            ? 'Elige los módulos que quieras: fotos, frases, cafés favoritos, cartas, tallas o lugares de él.'
                            : 'Elige los módulos que quieras: fotos, frases, cafés favoritos, cartas, colores o lugares.'),
                    textAlign: TextAlign.center,
                    style: RochyTypography.sansBody(
                      theme.inkSecondary,
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (!canvas.isActiveNotebookReadOnly)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.brandAccent,
                        foregroundColor: const Color(0xFFFAF7F2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 13.5,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => _openAddModule(context, ref),
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text('Añadir primer módulo'),
                    ),
                ],
              ),
            ),
          )
        else if (visibleNodes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(
                    Icons.filter_none_rounded,
                    size: 40,
                    color: theme.brandAccent.withValues(alpha: 0.65),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No hay tarjetas en este filtro todavía',
                    textAlign: TextAlign.center,
                    style: RochyTypography.cardSerifTitle(
                      theme.inkPrimary,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref
                        .read(bentoCanvasProvider.notifier)
                        .setAuthorFilter(null),
                    child: const Text('Ver todo el tablero'),
                  ),
                ],
              ),
            ),
          )
        else ...<Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: StaggeredBentoGrid(nodes: visibleNodes),
                ),
              ),
            ),
          ),
          if (!canvas.isActiveNotebookReadOnly)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                child: Center(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.brandAccent,
                      backgroundColor:
                          theme.ivorySurface.withValues(alpha: 0.7),
                      side: BorderSide(
                        color: theme.brandAccent.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _openAddModule(context, ref);
                    },
                    icon:
                        const Icon(Icons.add_circle_outline_rounded, size: 17),
                    label: Text(
                      'Añadir otro módulo',
                      style: RochyTypography.sansTitle(
                        theme.brandAccent,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 92)),
      ],
    );
  }
}

class _SettingsIdentityPill extends StatelessWidget {
  const _SettingsIdentityPill({
    required this.label,
    required this.selected,
    required this.accent,
    required this.theme,
    required this.onTap,
    this.avatarUrl = '',
    this.initial = 'S',
  });

  final String label;
  final bool selected;
  final Color accent;
  final RochyThemeData theme;
  final VoidCallback onTap;
  final String avatarUrl;
  final String initial;

  @override
  Widget build(BuildContext context) {
    final hasAvatar = avatarUrl.trim().isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? accent : theme.canvasBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? accent : theme.borderTint,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.white.withValues(alpha: 0.22)
                    : accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.7)
                      : accent.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: hasAvatar
                  ? ClipOval(
                      child: SizedBox.expand(
                        child: EditorialImage(
                          imageUrl: avatarUrl,
                          fallbackScene: EditorialFallbackScene.handsSunday,
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        initial,
                        style: RochyTypography.cardSerifTitle(
                          selected ? const Color(0xFFFAF7F2) : accent,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.sansTitle(
                  selected ? const Color(0xFFFAF7F2) : theme.inkPrimary,
                  fontSize: 12.8,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  const _HeaderActionButton({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.theme,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: active ? theme.brandAccent : theme.ivorySurface,
            shape: BoxShape.circle,
            border: Border.all(
              color: active ? theme.brandAccent : theme.borderTint,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF2D1E16).withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 19,
            color: active ? const Color(0xFFFAF7F2) : theme.inkPrimary,
          ),
        ),
      ),
    );
  }
}

class _RelationFocusBanner extends StatelessWidget {
  const _RelationFocusBanner({
    required this.theme,
    required this.selectedNode,
    required this.linkedCount,
    required this.isConnectingMode,
    required this.onEdit,
    required this.canEdit,
    required this.onClear,
  });

  final RochyThemeData theme;
  final BentoNode selectedNode;
  final int linkedCount;
  final bool isConnectingMode;
  final VoidCallback onEdit;
  final bool canEdit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 7, 10, 7),
      decoration: BoxDecoration(
        color: isConnectingMode ? theme.brandAccent : theme.ivorySurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isConnectingMode
              ? theme.brandAccent
              : theme.haloColor.withValues(alpha: 0.65),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: theme.haloColor.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            isConnectingMode ? Icons.link_rounded : Icons.hub_rounded,
            size: 14,
            color:
                isConnectingMode ? const Color(0xFFFAF7F2) : theme.brandAccent,
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              isConnectingMode
                  ? 'Toca otra tarjeta para unir ($linkedCount)'
                  : '${selectedNode.displayTitle} · $linkedCount vínculos',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: RochyTypography.metadata(
                isConnectingMode ? const Color(0xFFFAF7F2) : theme.inkPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (!isConnectingMode && canEdit) ...<Widget>[
            GestureDetector(
              onTap: onEdit,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.brandAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Editar',
                  style: RochyTypography.metadata(
                    theme.brandAccent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          GestureDetector(
            onTap: onClear,
            child: Container(
              padding: isConnectingMode
                  ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
                  : EdgeInsets.zero,
              decoration: isConnectingMode
                  ? BoxDecoration(
                      color: const Color(0xFFFAF7F2).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    )
                  : null,
              child: isConnectingMode
                  ? Text(
                      'Listo',
                      style: RochyTypography.metadata(
                        const Color(0xFFFAF7F2),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: theme.inkSecondary,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pestaña 1: Explorador relacional filtrado por etiquetas del cuaderno.
class _MomentsGraphTab extends ConsumerWidget {
  const _MomentsGraphTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final activeTag = canvas.activeTagFilter;
    final favCount = canvas.nodes.where((n) => n.isFavorite).length;

    final filtered = activeTag == null
        ? canvas.nodes
        : activeTag == '__favorites__'
            ? canvas.nodes.where((n) => n.isFavorite).toList()
            : canvas.nodes.where((n) => n.tags.contains(activeTag)).toList();

    final now = DateTime.now();
    final onThisDay = <({RochyNotebook book, BentoNode node})>[];
    for (final book in canvas.visibleNotebooks) {
      for (final node in book.nodes) {
        if (canvas.isHiddenSurpriseForViewer(node)) continue;
        final created = node.createdAt.toLocal();
        if (created.day == now.day &&
            created.month == now.month &&
            created.year < now.year) {
          onThisDay.add((book: book, node: node));
        }
      }
    }

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 108),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Momentos & Hilos',
                style: RochyTypography.brandTitle(theme.brandAccent).copyWith(
                  fontSize: 25,
                ),
              ),
            ),
            IconButton.outlined(
              tooltip: 'Buscar en todos los cuadernos',
              style: IconButton.styleFrom(
                foregroundColor: theme.brandAccent,
                side: BorderSide(color: theme.borderTint),
                backgroundColor: theme.ivorySurface,
              ),
              onPressed: () {
                HapticFeedback.selectionClick();
                showGlobalSearchSheet(context, ref);
              },
              icon: const Icon(Icons.search_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Explora cómo se entrelazan sus hábitos, lugares y frases.',
          style: RochyTypography.sansBody(theme.inkSecondary, fontSize: 13),
        ),
        if (onThisDay.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: theme.terracotta.withValues(alpha: 0.30),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: theme.terracotta,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Un día como hoy',
                      style: RochyTypography.sansTitle(
                        theme.terracotta,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final item in onThisDay.take(3))
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      final notifier = ref.read(bentoCanvasProvider.notifier);
                      notifier.switchNotebook(item.book.entity.id);
                      notifier.setTabIndex(0);
                      notifier.toggleNodeFocus(item.node.id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${item.node.displayTitle} (${item.node.createdAt.year})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.sansBody(
                                theme.inkPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: theme.inkSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: <Widget>[
              _FilterChipPill(
                label: 'Todos (${canvas.nodes.length})',
                selected: activeTag == null,
                theme: theme,
                onTap: () => ref
                    .read(bentoCanvasProvider.notifier)
                    .toggleTagFilter(null),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: _FilterChipPill(
                  label: '♥ Favoritos ($favCount)',
                  selected: activeTag == '__favorites__',
                  theme: theme,
                  onTap: () => ref
                      .read(bentoCanvasProvider.notifier)
                      .toggleTagFilter('__favorites__'),
                ),
              ),
              ...canvas.allTags.map((tag) {
                return Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: _FilterChipPill(
                    label: '#$tag',
                    selected: activeTag == tag,
                    theme: theme,
                    onTap: () => ref
                        .read(bentoCanvasProvider.notifier)
                        .toggleTagFilter(tag),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...filtered.map((node) {
          final cardBg = theme.cardSurface(node.colorTheme);
          final primaryInk = theme.cardPrimaryText(node.colorTheme);
          final secondaryInk = theme.cardSecondaryText(node.colorTheme);
          final isHiddenSurprise = canvas.isHiddenSurpriseForViewer(node);
          final authorLabel = canvas.authorLabelFor(node.authorId);

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                HapticFeedback.selectionClick();
                if (isHiddenSurprise) {
                  final who =
                      authorLabel.isNotEmpty ? authorLabel : 'tu pareja';
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(
                      content: Text(
                        '🎁 Sorpresa sellada de $who · Se revelará en su momento especial',
                      ),
                    ),
                  );
                  return;
                }
                final notifier = ref.read(bentoCanvasProvider.notifier);
                notifier.setTabIndex(0);
                notifier.toggleNodeFocus(node.id);
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: theme.borderTint),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFF2D1E16).withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: primaryInk.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isHiddenSurprise
                                  ? '🎁 Sorpresa sellada'
                                  : _typeLabel(node.type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RochyTypography.metadata(
                                primaryInk,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        if (authorLabel.isNotEmpty) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: secondaryInk.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'De $authorLabel',
                              style: RochyTypography.metadata(
                                secondaryInk,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        Icon(
                          Icons.hub_rounded,
                          size: 13,
                          color: secondaryInk,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${node.linkedNodeIds.length} vínculos',
                          style: RochyTypography.metadata(
                            secondaryInk,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isHiddenSurprise
                          ? 'Regalo guardado de ${authorLabel.isNotEmpty ? authorLabel : "tu pareja"}'
                          : node.displayTitle,
                      style: RochyTypography.cardSerifTitle(
                        primaryInk,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: node.tags.map((tag) {
                        return Text(
                          '#$tag',
                          style: RochyTypography.metadata(
                            secondaryInk,
                            fontSize: 11,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  String _typeLabel(BentoNodeType type) => type.displayName;
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final RochyThemeData theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? theme.brandAccent : theme.ivorySurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? theme.brandAccent : theme.borderTint,
          ),
        ),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: RochyTypography.metadata(
              selected ? const Color(0xFFFAF7F2) : theme.inkPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Pestaña 3: Personalización editorial, temas de color, tipografía y respaldo JSON.
class _SettingsThemesTab extends ConsumerWidget {
  const _SettingsThemesTab();

  Future<void> _confirmSwitchIdentity(
    BuildContext context,
    WidgetRef ref,
    String targetAuthorId,
    String targetName,
    RochyThemeData theme,
  ) async {
    final current = ref.read(bentoCanvasProvider).viewerAuthor;
    if (current == targetAuthorId) return;
    HapticFeedback.selectionClick();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.ivorySurface,
        title: Text(
          '¿Cambiar perfil a $targetName?',
          style: RochyTypography.cardSerifTitle(theme.inkPrimary, fontSize: 19),
        ),
        content: Text(
          'Este teléfono quedará configurado como $targetName para firmar tus tarjetas, recibir avisos y manejar sorpresas.',
          style: RochyTypography.sansBody(theme.inkSecondary, fontSize: 12.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: theme.brandAccent,
              foregroundColor: const Color(0xFFFAF7F2),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('Sí, soy $targetName'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.read(bentoCanvasProvider.notifier).setViewerAuthor(targetAuthorId);
    }
  }

  Future<void> _pickProfilePhoto(
    BuildContext context,
    WidgetRef ref,
    String authorId,
    RochyThemeData theme,
  ) async {
    HapticFeedback.selectionClick();
    final service = ref.read(mediaAndAuthServiceProvider);
    final rawPath = await service.pickAndPersistImage(
      source: ImageSource.gallery,
    );
    if (rawPath == null || !context.mounted) return;

    final cropped = await showRochyPhotoCropSheet(
      context,
      ref,
      sourcePath: rawPath,
      theme: theme,
      startSquare: true,
    );
    if (cropped == null || !context.mounted) return;
    ref.read(bentoCanvasProvider.notifier).setPartnerAvatar(
          authorId: authorId,
          imagePath: cropped,
        );
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      const SnackBar(content: Text('Foto de perfil actualizada ♥')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final entity = canvas.entity;
    final activeAvatar = canvas.viewerAuthor == 'rochy'
        ? canvas.partnerBAvatarUrl
        : canvas.partnerAAvatarUrl;
    final initA = canvas.partnerAName.isNotEmpty
        ? canvas.partnerAName.substring(0, 1).toUpperCase()
        : 'S';
    final initB = canvas.partnerBName.isNotEmpty
        ? canvas.partnerBName.substring(0, 1).toUpperCase()
        : 'R';

    final activeInitial = canvas.viewerAuthor == 'rochy' ? initB : initA;
    final activeAccent =
        canvas.viewerAuthor == 'rochy' ? theme.terracotta : theme.espresso;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 108),
      children: <Widget>[
        // Encabezado limpio con acceso rápido a cuadernos
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Text(
                'Ajustes',
                style: RochyTypography.brandTitle(theme.brandAccent).copyWith(
                  fontSize: 27,
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                HapticFeedback.selectionClick();
                showNotebookSwitcherSheet(context, ref);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: theme.ivorySurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: theme.borderTint),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.bookmarks_rounded,
                      size: 14,
                      color: theme.brandAccent,
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 125),
                      child: Text(
                        entity.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RochyTypography.metadata(
                          theme.inkPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: theme.inkSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // 1. Perfil y Sincronización (tarjeta unificada, sin duplicados)
        _SettingsSectionLabel(
          title: 'Perfil y sincronización',
          theme: theme,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.ivorySurface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: theme.terracotta.withValues(alpha: 0.24),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF2D1E16).withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  GestureDetector(
                    onTap: () => _pickProfilePhoto(
                      context,
                      ref,
                      canvas.viewerAuthor,
                      theme,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: <Widget>[
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: activeAccent.withValues(alpha: 0.14),
                            border: Border.all(
                              color: activeAccent.withValues(alpha: 0.45),
                              width: 1.6,
                            ),
                          ),
                          child: ClipOval(
                            child: activeAvatar.trim().isNotEmpty
                                ? EditorialImage(
                                    imageUrl: activeAvatar,
                                    fit: BoxFit.cover,
                                    fallbackScene:
                                        EditorialFallbackScene.cafeSunlit,
                                  )
                                : Center(
                                    child: Text(
                                      activeInitial,
                                      style: RochyTypography.cardSerifTitle(
                                        activeAccent,
                                        fontSize: 22,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: theme.brandAccent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.ivorySurface,
                                width: 1.8,
                              ),
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              size: 11,
                              color: Color(0xFFFAF7F2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${canvas.partnerAName} y ${canvas.partnerBName}',
                          style: RochyTypography.cardSerifTitle(
                            theme.inkPrimary,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Usando este teléfono como ${canvas.viewerDisplayName}',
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
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.brandAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => _pickProfilePhoto(
                      context,
                      ref,
                      canvas.viewerAuthor,
                      theme,
                    ),
                    child: Text(
                      activeAvatar.trim().isNotEmpty ? 'Foto' : 'Añadir foto',
                      style: RochyTypography.metadata(
                        theme.brandAccent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _SettingsIdentityPill(
                      label: 'Soy ${canvas.partnerAName}',
                      selected: canvas.viewerAuthor == 'samuel',
                      accent: theme.espresso,
                      theme: theme,
                      avatarUrl: canvas.partnerAAvatarUrl,
                      initial: initA,
                      onTap: () => _confirmSwitchIdentity(
                        context,
                        ref,
                        'samuel',
                        canvas.partnerAName,
                        theme,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SettingsIdentityPill(
                      label: 'Soy ${canvas.partnerBName}',
                      selected: canvas.viewerAuthor == 'rochy',
                      accent: theme.terracotta,
                      theme: theme,
                      avatarUrl: canvas.partnerBAvatarUrl,
                      initial: initB,
                      onTap: () => _confirmSwitchIdentity(
                        context,
                        ref,
                        'rochy',
                        canvas.partnerBName,
                        theme,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                    padding: const EdgeInsets.symmetric(vertical: 11.5),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => showCoupleSyncSheet(context, ref),
                  icon: const Icon(Icons.sync_rounded, size: 17),
                  label: Text(
                    'Sincronizar con ${canvas.otherPartnerDisplayName} y Drive',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 2. Cuaderno activo
        _SettingsSectionLabel(
          title: 'Cuaderno activo',
          theme: theme,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.ivorySurface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: theme.borderTint),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF2D1E16).withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/icon/us_wave.png',
                      width: 46,
                      height: 46,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return CircleAvatar(
                          radius: 23,
                          backgroundColor:
                              theme.terracotta.withValues(alpha: 0.16),
                          child: Text(
                            entity.name.isNotEmpty
                                ? entity.name.substring(0, 1)
                                : 'U',
                            style: RochyTypography.cardSerifTitle(
                              theme.brandAccent,
                              fontSize: 20,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          entity.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RochyTypography.cardSerifTitle(
                            theme.inkPrimary,
                            fontSize: 18.5,
                          ),
                        ),
                        Text(
                          entity.subtitle.isNotEmpty
                              ? entity.subtitle
                              : '${canvas.nodes.length} tarjeta(s) en este cuaderno',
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
                  if (canvas.isActiveNotebookReadOnly)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.inkSecondary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Solo vista',
                        style: RochyTypography.metadata(
                          theme.inkSecondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              if (entity.shortBio.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  entity.shortBio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RochyTypography.sansBody(
                    theme.inkSecondary,
                    fontSize: 12.8,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.brandAccent,
                        side: BorderSide(
                          color: theme.brandAccent.withValues(alpha: 0.45),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: canvas.isActiveNotebookReadOnly
                          ? null
                          : () => showEntityEditorSheet(context, ref),
                      icon: const Icon(Icons.edit_rounded, size: 15),
                      label: const Text('Editar'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.inkPrimary,
                        side: BorderSide(color: theme.borderTint),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => showNotebookSwitcherSheet(context, ref),
                      icon: const Icon(Icons.bookmarks_rounded, size: 15),
                      label: const Text('Cuadernos'),
                    ),
                  ),
                  if (!canvas.isActiveNotebookReadOnly) ...<Widget>[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Vaciar cuaderno',
                      style: IconButton.styleFrom(
                        foregroundColor: theme.inkSecondary,
                        side: BorderSide(color: theme.borderTint),
                      ),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            backgroundColor: theme.ivorySurface,
                            title: Text(
                              '¿Vaciar este cuaderno?',
                              style: RochyTypography.cardSerifTitle(
                                theme.inkPrimary,
                                fontSize: 18,
                              ),
                            ),
                            content: const Text(
                              'Se quitarán todas las tarjetas de este cuaderno para dejar el lienzo en blanco.',
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(false),
                                child: const Text('Cancelar'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: theme.terracotta,
                                  foregroundColor: const Color(0xFFFAF7F2),
                                ),
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(true),
                                child: const Text('Vaciar'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          HapticFeedback.mediumImpact();
                          ref.read(bentoCanvasProvider.notifier).clearCanvas();
                          ref.read(bentoCanvasProvider.notifier).setTabIndex(0);
                        }
                      },
                      icon: const Icon(Icons.layers_clear_rounded, size: 17),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 3. Atmósfera cromática (carrusel compacto de vistas previas)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _SettingsSectionLabel(
              title: 'Atmósfera cromática',
              theme: theme,
            ),
            Text(
              theme.name,
              style: RochyTypography.metadata(
                theme.brandAccent,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: RochyThemes.all.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final candidate = RochyThemes.all[index];
              final isActive = candidate.id == theme.id;
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(bentoCanvasProvider.notifier)
                      .selectTheme(candidate.id);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 114,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: theme.ivorySurface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive ? theme.brandAccent : theme.borderTint,
                      width: isActive ? 2.0 : 1.0,
                    ),
                    boxShadow: isActive
                        ? <BoxShadow>[
                            BoxShadow(
                              color:
                                  theme.brandAccent.withValues(alpha: 0.16),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // Mini vista previa del lienzo bento
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: candidate.canvasBackground,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Stack(
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    flex: 3,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: candidate.ivorySurface,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      children: <Widget>[
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: candidate.terracotta,
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: candidate.sage,
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (isActive)
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: candidate.brandAccent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_rounded,
                                      size: 12,
                                      color: Color(0xFFFAF7F2),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        candidate.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RochyTypography.sansTitle(
                          theme.inkPrimary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: <Color>[
                          candidate.terracotta,
                          candidate.sage,
                          candidate.espresso,
                        ].map((swatch) {
                          return Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black.withValues(alpha: 0.10),
                                width: 0.7,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),

        // 4. Lectura y privacidad
        _SettingsSectionLabel(
          title: 'Lectura y privacidad',
          theme: theme,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: theme.ivorySurface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: theme.borderTint),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: <Widget>[
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: theme.brandAccent,
                  secondary: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: theme.brandAccent.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.texture_rounded,
                      size: 17,
                      color: theme.brandAccent,
                    ),
                  ),
                  title: Text(
                    'Textura de papel artesanal',
                    style: RochyTypography.sansTitle(
                      theme.inkPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    'Grano sutil de fibra sobre cada tarjeta',
                    style: RochyTypography.metadata(
                      theme.inkSecondary,
                      fontSize: 11.2,
                    ),
                  ),
                  value: canvas.showPaperGrain,
                  onChanged: (value) {
                    HapticFeedback.selectionClick();
                    ref
                        .read(bentoCanvasProvider.notifier)
                        .togglePaperGrain(value);
                  },
                ),
                Divider(height: 14, color: theme.borderTint),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: theme.brandAccent,
                  secondary: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: theme.terracotta.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.fingerprint_rounded,
                      size: 18,
                      color: theme.terracotta,
                    ),
                  ),
                  title: Text(
                    'Bloqueo privado (Huella / Face ID)',
                    style: RochyTypography.sansTitle(
                      theme.inkPrimary,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    'Protege tus cuadernos al abrir la app',
                    style: RochyTypography.metadata(
                      theme.inkSecondary,
                      fontSize: 11.2,
                    ),
                  ),
                  value: canvas.isBiometricEnabled,
                  onChanged: (value) async {
                    HapticFeedback.selectionClick();
                    if (value) {
                      final ok = await ref
                          .read(mediaAndAuthServiceProvider)
                          .authenticate(
                            reason: 'Activa el bloqueo privado en US',
                          );
                      if (ok) {
                        ref
                            .read(bentoCanvasProvider.notifier)
                            .setBiometricEnabled(true);
                      }
                    } else {
                      ref
                          .read(bentoCanvasProvider.notifier)
                          .setBiometricEnabled(false);
                    }
                  },
                ),
                Divider(height: 14, color: theme.borderTint),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: theme.sage.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.text_fields_rounded,
                          size: 17,
                          color: theme.sage,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Tamaño de letra',
                          style: RochyTypography.sansTitle(
                            theme.inkPrimary,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.brandAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${(canvas.textScaleFactor * 100).round()}%',
                          style: RochyTypography.metadata(
                            theme.brandAccent,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Slider(
                  value: canvas.textScaleFactor,
                  min: 0.92,
                  max: 1.12,
                  divisions: 4,
                  activeColor: theme.brandAccent,
                  onChanged: (value) {
                    ref
                        .read(bentoCanvasProvider.notifier)
                        .setTextScaleFactor(value);
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // 5. Respaldos portables
        _SettingsSectionLabel(
          title: 'Respaldos',
          theme: theme,
        ),
        const SizedBox(height: 8),
        _PortableBackupCard(theme: theme),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(
            color: theme.ivorySurface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: theme.terracotta.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: <Widget>[
              Icon(
                Icons.favorite_rounded,
                size: 18,
                color: theme.terracotta,
              ),
              const SizedBox(height: 10),
              Text(
                '“Para la Rochy original, quien inspiró la creación de esta aplicación, y quien me anima todos los días a ser mejor”',
                textAlign: TextAlign.center,
                style: RochyTypography.cardSerifTitle(
                  theme.inkPrimary,
                  fontSize: 15,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w500,
                ).copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({
    required this.title,
    required this.theme,
  });

  final String title;
  final RochyThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: RochyTypography.metadata(
          theme.inkSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ).copyWith(letterSpacing: 0.8),
      ),
    );
  }
}

/// Barra de navegación inferior minimalista idéntica al lenguaje visual de Rochy.
class _MinimalBottomNavBar extends StatelessWidget {
  const _MinimalBottomNavBar({
    required this.theme,
    required this.currentIndex,
    required this.onSelect,
  });

  final RochyThemeData theme;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  static const _items = <({IconData icon, IconData activeIcon, String label})>[
    (
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Inicio',
    ),
    (
      icon: Icons.photo_library_outlined,
      activeIcon: Icons.photo_library_rounded,
      label: 'Momentos',
    ),
    (
      icon: Icons.location_on_outlined,
      activeIcon: Icons.location_on_rounded,
      label: 'Mapa',
    ),
    (
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      label: 'Ajustes',
    ),
    (
      icon: Icons.calendar_month_outlined,
      activeIcon: Icons.calendar_month_rounded,
      label: 'Calendario',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.navBarBackground.withValues(alpha: 0.88),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(
                  color: theme.borderTint.withValues(alpha: 0.9),
                  width: 1.0,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: const Color(0xFF2D1E16).withValues(alpha: 0.10),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: SizedBox(
                height: 62,
                child: Stack(
                  children: <Widget>[
                    // Filo superior de luz sutil sobre el dock flotante
                    Positioned(
                      left: 22,
                      right: 22,
                      top: 0,
                      height: 1.0,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                Colors.white.withValues(alpha: 0.0),
                                Colors.white.withValues(alpha: 0.55),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: List<Widget>.generate(_items.length, (index) {
                        final item = _items[index];
                        final isActive = index == currentIndex;
                        final color =
                            isActive ? theme.brandAccent : theme.inkSecondary;

                        return Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => onSelect(index),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutBack,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isActive ? 13 : 6,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? theme.brandAccent
                                            .withValues(alpha: 0.14)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Icon(
                                    isActive ? item.activeIcon : item.icon,
                                    size: 20,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.metadata(
                                    color,
                                    fontSize: 10.4,
                                    fontWeight: isActive
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fondo atmosférico opcional por cuaderno (por defecto 'clean' mantiene el lienzo intacto).
class _CanvasAtmosphereBackdrop extends StatelessWidget {
  const _CanvasAtmosphereBackdrop({
    required this.theme,
    required this.atmosphere,
    required this.coverImageUrl,
    required this.child,
  });

  final RochyThemeData theme;
  final String atmosphere;
  final String coverImageUrl;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final baseGradient = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            theme.canvasBackground,
            theme.canvasSecondary,
          ],
        ),
      ),
      child: child,
    );

    if (atmosphere == 'clean') return baseGradient;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                theme.canvasBackground,
                theme.canvasSecondary,
              ],
            ),
          ),
        ),
        if (atmosphere == 'cover_blur' && coverImageUrl.trim().isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Opacity(
                  opacity: 0.22,
                  child: EditorialImage(
                    imageUrl: coverImageUrl,
                    fit: BoxFit.cover,
                    fallbackScene: EditorialFallbackScene.cafeSunlit,
                  ),
                ),
              ),
            ),
          )
        else if (atmosphere == 'dotted' || atmosphere == 'lined')
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _AtmospherePatternPainter(
                  mode: atmosphere,
                  color: theme.inkSecondary.withValues(alpha: 0.11),
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class _AtmospherePatternPainter extends CustomPainter {
  const _AtmospherePatternPainter({
    required this.mode,
    required this.color,
  });

  final String mode;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.8;
    if (mode == 'dotted') {
      const gap = 22.0;
      for (var y = 14.0; y < size.height; y += gap) {
        for (var x = 14.0; x < size.width; x += gap) {
          canvas.drawCircle(Offset(x, y), 1.15, paint);
        }
      }
    } else if (mode == 'lined') {
      const gap = 28.0;
      for (var y = 24.0; y < size.height; y += gap) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AtmospherePatternPainter oldDelegate) =>
      oldDelegate.mode != mode || oldDelegate.color != color;
}

/// Mantiene vivas las 5 pestañas preservando scroll y mapa con [IndexedStack]
/// (solo se dibuja una pestaña a la vez) y una entrada suave al cambiar.
class _SmoothTabStack extends StatefulWidget {
  const _SmoothTabStack({
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<_SmoothTabStack> createState() => _SmoothTabStackState();
}

class _SmoothTabStackState extends State<_SmoothTabStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
    value: 1.0,
  );
  late final Animation<double> _opacity = Tween<double>(
    begin: 0.72,
    end: 1.0,
  ).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
  );

  @override
  void didUpdateWidget(covariant _SmoothTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: IndexedStack(
        index: widget.index,
        children: widget.children,
      ),
    );
  }
}

/// Pantalla de bloqueo biométrico íntimo cuando está activado en Ajustes.
class _BiometricLockScreen extends ConsumerWidget {
  const _BiometricLockScreen({
    required this.theme,
    required this.entityName,
  });

  final RochyThemeData theme;
  final String entityName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: theme.canvasBackground,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Image.asset(
                    'assets/icon/us_wave.png',
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return CircleAvatar(
                        radius: 40,
                        backgroundColor:
                            theme.brandAccent.withValues(alpha: 0.14),
                        child: Icon(
                          Icons.lock_rounded,
                          size: 32,
                          color: theme.brandAccent,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  entityName,
                  style: RochyTypography.brandTitle(theme.brandAccent),
                ),
                const SizedBox(height: 8),
                Text(
                  'Este cuaderno está protegido de forma privada.',
                  textAlign: TextAlign.center,
                  style: RochyTypography.sansBody(
                    theme.inkSecondary,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 26),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    final ok = await ref
                        .read(mediaAndAuthServiceProvider)
                        .authenticate();
                    if (ok) {
                      ref
                          .read(bentoCanvasProvider.notifier)
                          .unlockWithBiometrics();
                    }
                  },
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  label: const Text('Desbloquear cuaderno'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PortableBackupCard extends ConsumerStatefulWidget {
  const _PortableBackupCard({required this.theme});

  final RochyThemeData theme;

  @override
  ConsumerState<_PortableBackupCard> createState() =>
      _PortableBackupCardState();
}

class _PortableBackupCardState extends ConsumerState<_PortableBackupCard> {
  bool _isExporting = false;
  bool _isImporting = false;

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).ceil()} KB';
  }

  Future<void> _handleExport() async {
    if (_isExporting || _isImporting) return;
    HapticFeedback.lightImpact();
    setState(() => _isExporting = true);

    try {
      final canvas = ref.read(bentoCanvasProvider);
      final backupService = ref.read(rochyBackupServiceProvider);
      final result = await backupService.createPortableBackup(
        notebooks: canvas.visibleNotebooks,
        activeNotebookId: canvas.activeNotebookId,
        showPaperGrain: canvas.showPaperGrain,
        textScaleFactor: canvas.textScaleFactor,
      );

      if (!mounted) return;
      await backupService.shareBackupFile(result.file);

      if (!mounted) return;
      final sizeLabel = _formatBytes(result.sizeBytes);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            'Respaldo listo ($sizeLabel · ${result.notebookCount} cuaderno(s) · ${result.mediaCount} archivos multimedia).',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('No se pudo generar el respaldo .rochy.zip'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _handleImport() async {
    if (_isExporting || _isImporting) return;
    HapticFeedback.lightImpact();
    setState(() => _isImporting = true);

    RochyParsedBackup? parsed;
    try {
      final backupService = ref.read(rochyBackupServiceProvider);
      final picked = await backupService.pickBackupFile();
      if (picked == null || !mounted) return;

      parsed = await backupService.parseBackupPlatformFile(picked);
      if (!mounted) return;

      setState(() => _isImporting = false);

      final theme = widget.theme;
      final bool? replaceAll = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: theme.ivorySurface,
          title: Text(
            'Restaurar respaldo completo',
            style: RochyTypography.cardSerifTitle(
              theme.inkPrimary,
              fontSize: 18,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Contenido encontrado:',
                style:
                    RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                '• ${parsed!.notebooks.length} cuaderno(s)\n'
                '• ${parsed.totalNodeCount} módulo(s)\n'
                '• ${parsed.mediaEntryCount} archivo(s) multimedia (fotos, videos y audios)',
                style: RochyTypography.sansBody(
                  theme.inkSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '¿Quieres añadirlos junto a tus cuadernos actuales o reemplazarlo todo?',
                style:
                    RochyTypography.metadata(theme.inkSecondary, fontSize: 12),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Añadir'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.brandAccent,
                foregroundColor: const Color(0xFFFAF7F2),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Reemplazar todo'),
            ),
          ],
        ),
      );

      if (replaceAll == null || !mounted) return;
      setState(() => _isImporting = true);

      final bundle = await backupService.materializeBackupMedia(parsed);
      if (!mounted) return;

      ref.read(bentoCanvasProvider.notifier).restorePortableBackup(
            notebooks: bundle.notebooks,
            activeNotebookId: bundle.activeNotebookId,
            showPaperGrain: bundle.showPaperGrain,
            textScaleFactor: bundle.textScaleFactor,
            mergeWithExisting: !replaceAll,
          );
      ref.read(bentoCanvasProvider.notifier).setTabIndex(0);

      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            'Restaurado: ${bundle.notebooks.length} cuaderno(s) y ${bundle.restoredMediaCount} archivo(s) multimedia.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'Archivo inválido. Elige un respaldo .rochy.zip o .json de US.',
          ),
        ),
      );
    } finally {
      await parsed?.close();
      if (mounted) {
        setState(() => _isImporting = false);
      }
    }
  }

  void _openCopyJsonDialog() {
    final theme = widget.theme;
    final snapshot = ref.read(bentoRepositoryProvider).exportJsonSnapshot();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.ivorySurface,
        title: Text(
          'Respaldo solo texto (JSON)',
          style: RochyTypography.cardSerifTitle(theme.inkPrimary, fontSize: 18),
        ),
        content: SingleChildScrollView(
          child: SelectableText(
            snapshot,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: snapshot));
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Copiar JSON'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPasteJsonDialog() async {
    final theme = widget.theme;
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.ivorySurface,
        title: Text(
          'Pegar respaldo JSON',
          style: RochyTypography.cardSerifTitle(theme.inkPrimary, fontSize: 18),
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Pega aquí el JSON exportado…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: theme.brandAccent),
            onPressed: () {
              try {
                ref
                    .read(bentoCanvasProvider.notifier)
                    .importJsonSnapshot(ctrl.text);
                Navigator.of(dialogContext).pop();
                ref.read(bentoCanvasProvider.notifier).setTabIndex(0);
              } catch (_) {
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(content: Text('JSON inválido o incompleto')),
                );
              }
            },
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final canvas = ref.watch(bentoCanvasProvider);
    final backupService = ref.read(rochyBackupServiceProvider);
    final notebookCount = canvas.notebooks.length;
    final nodeCount =
        canvas.notebooks.fold<int>(0, (sum, b) => sum + b.nodes.length);
    final mediaCount = backupService.countLocalMediaFiles(canvas.notebooks);
    final busy = _isExporting || _isImporting;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.ivorySurface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.borderTint),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF2D1E16).withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: theme.brandAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.archive_rounded,
                  color: theme.brandAccent,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Copia completa (.rochy.zip)',
                      style: RochyTypography.sansTitle(
                        theme.inkPrimary,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      '$notebookCount cuaderno(s) · $nodeCount tarjetas · $mediaCount archivo(s)',
                      style: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 11.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.brandAccent,
                    foregroundColor: const Color(0xFFFAF7F2),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: busy ? null : _handleExport,
                  icon: _isExporting
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFFAF7F2),
                          ),
                        )
                      : const Icon(Icons.upload_file_rounded, size: 17),
                  label: Text(_isExporting ? 'Creando…' : 'Exportar'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.brandAccent,
                    side: BorderSide(
                      color: theme.brandAccent.withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: busy ? null : _handleImport,
                  icon: _isImporting
                      ? SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: theme.brandAccent,
                          ),
                        )
                      : const Icon(Icons.unarchive_rounded, size: 17),
                  label: Text(_isImporting ? 'Abriendo…' : 'Restaurar'),
                ),
              ),
            ],
          ),
          Divider(height: 20, color: theme.borderTint),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Solo texto (JSON)',
                  style: RochyTypography.metadata(
                    theme.inkSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: theme.inkSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _openCopyJsonDialog,
                icon: const Icon(Icons.data_object_rounded, size: 14),
                label: const Text('Copiar', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: theme.inkSecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _openPasteJsonDialog,
                icon: const Icon(Icons.restore_page_rounded, size: 14),
                label: const Text('Pegar', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

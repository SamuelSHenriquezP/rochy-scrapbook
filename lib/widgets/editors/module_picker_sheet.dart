import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';

enum _ModuleCategory {
  all('Todos', Icons.apps_rounded),
  media('Fotos y Video', Icons.photo_library_rounded),
  writing('Escritura', Icons.edit_note_rounded),
  us('Nosotros', Icons.favorite_rounded),
  places('Planes y Lugares', Icons.explore_rounded),
  lifestyle('Estilo y Gustos', Icons.auto_awesome_rounded);

  const _ModuleCategory(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Catálogo editorial de módulos disponibles para construir el cuaderno.
Future<BentoNodeType?> showModulePickerSheet(
  BuildContext context,
  WidgetRef ref,
) {
  final theme = ref.read(activeRochyThemeProvider);
  final canvas = ref.read(bentoCanvasProvider);
  if (canvas.isActiveNotebookReadOnly) {
    return Future.value(null);
  }
  final aboutHim = canvas.isTalkingAboutHim;

  return showModalBottomSheet<BentoNodeType>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        initialChildSize: 0.84,
        minChildSize: 0.52,
        maxChildSize: 0.94,
        builder: (context, scrollController) {
          return _ModulePickerBody(
            theme: theme,
            aboutHim: aboutHim,
            scrollController: scrollController,
            onSelect: (type) {
              HapticFeedback.selectionClick();
              Navigator.of(sheetContext).pop(type);
            },
            onClose: () => Navigator.of(sheetContext).pop(),
          );
        },
      );
    },
  );
}

class _ModulePickerBody extends StatefulWidget {
  const _ModulePickerBody({
    required this.theme,
    required this.aboutHim,
    required this.scrollController,
    required this.onSelect,
    required this.onClose,
  });

  final RochyThemeData theme;
  final bool aboutHim;
  final ScrollController scrollController;
  final ValueChanged<BentoNodeType> onSelect;
  final VoidCallback onClose;

  @override
  State<_ModulePickerBody> createState() => _ModulePickerBodyState();
}

class _ModulePickerBodyState extends State<_ModulePickerBody> {
  final TextEditingController _searchCtrl = TextEditingController();
  _ModuleCategory _selectedCategory = _ModuleCategory.all;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<BentoNodeType> _filteredTypes() {
    final normalizedQuery = _query.trim().toLowerCase();
    return BentoNodeType.values.where((type) {
      final meta = _moduleMeta(type, widget.theme);
      if (_selectedCategory != _ModuleCategory.all &&
          meta.category != _selectedCategory) {
        return false;
      }
      if (normalizedQuery.isEmpty) return true;
      final title =
          type.displayNameFor(aboutHim: widget.aboutHim).toLowerCase();
      final desc =
          type.shortDescriptionFor(aboutHim: widget.aboutHim).toLowerCase();
      final cat = meta.category.label.toLowerCase();
      return title.contains(normalizedQuery) ||
          desc.contains(normalizedQuery) ||
          cat.contains(normalizedQuery);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final items = _filteredTypes();

    return Container(
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(30),
        ),
        border: Border.all(color: theme.borderTint),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF2D1E16).withValues(alpha: 0.16),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: theme.inkSecondary.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          // Encabezado
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Añadir módulo',
                        style: RochyTypography.brandTitle(
                          theme.brandAccent,
                        ).copyWith(fontSize: 24),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.aboutHim
                            ? 'Elige una pieza para guardar lo que le gusta, momentos o planes juntos.'
                            : 'Elige una pieza para guardar recuerdos, detalles o planes juntos.',
                        style: RochyTypography.sansBody(
                          theme.inkSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: widget.onClose,
                  icon: Icon(
                    Icons.close_rounded,
                    color: theme.inkSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Barra de búsqueda
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _query = value),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Buscar módulo (foto, carta, mapa, música…)',
                hintStyle: RochyTypography.metadata(
                  theme.inkSecondary.withValues(alpha: 0.8),
                  fontSize: 12.5,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 19,
                  color: theme.inkSecondary,
                ),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: theme.inkSecondary,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: theme.ivorySurface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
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
          ),

          // Categorías horizontales
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: _ModuleCategory.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = _ModuleCategory.values[index];
                final selected = category == _selectedCategory;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedCategory = category);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? theme.brandAccent : theme.ivorySurface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? theme.brandAccent : theme.borderTint,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          category.icon,
                          size: 14,
                          color: selected
                              ? const Color(0xFFFAF7F2)
                              : theme.inkSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          category.label,
                          style: RochyTypography.metadata(
                            selected
                                ? const Color(0xFFFAF7F2)
                                : theme.inkPrimary,
                            fontSize: 11.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),

          // Rejilla de módulos
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.search_off_rounded,
                            size: 38,
                            color: theme.inkSecondary.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No encontramos módulos con “$_query”',
                            textAlign: TextAlign.center,
                            style: RochyTypography.sansTitle(
                              theme.inkPrimary,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _query = '';
                                _selectedCategory = _ModuleCategory.all;
                              });
                            },
                            child: Text(
                              'Ver todos los módulos',
                              style: RochyTypography.sansTitle(
                                theme.brandAccent,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : GridView.builder(
                    controller: widget.scrollController,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 11,
                      crossAxisSpacing: 11,
                      childAspectRatio: 1.18,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final type = items[index];
                      final meta = _moduleMeta(type, theme);

                      return Material(
                        color: theme.ivorySurface,
                        borderRadius: BorderRadius.circular(22),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(22),
                          onTap: () => widget.onSelect(type),
                          child: Ink(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.ivorySurface,
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: meta.accent.withValues(alpha: 0.22),
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: const Color(0xFF2D1E16)
                                      .withValues(alpha: 0.045),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: meta.accent
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        meta.icon,
                                        size: 19,
                                        color: meta.accent,
                                      ),
                                    ),
                                    const Spacer(),
                                    Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 16,
                                      color: theme.inkSecondary
                                          .withValues(alpha: 0.45),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                Text(
                                  type.displayNameFor(
                                    aboutHim: widget.aboutHim,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.sansTitle(
                                    theme.inkPrimary,
                                    fontSize: 13.8,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  type.shortDescriptionFor(
                                    aboutHim: widget.aboutHim,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: RochyTypography.metadata(
                                    theme.inkSecondary,
                                    fontSize: 10.8,
                                  ).copyWith(height: 1.25),
                                ),
                              ],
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

({IconData icon, Color accent, _ModuleCategory category}) _moduleMeta(
  BentoNodeType type,
  RochyThemeData theme,
) {
  return switch (type) {
    BentoNodeType.travelPassport => (
        icon: Icons.public_rounded,
        accent: theme.sage,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.savedChat => (
        icon: Icons.forum_outlined,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.vintageTicket => (
        icon: Icons.receipt_long_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.photoHero => (
        icon: Icons.photo_camera_back_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.videoMemory => (
        icon: Icons.videocam_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.flipDetail => (
        icon: Icons.flip_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.writing,
      ),
    BentoNodeType.quote => (
        icon: Icons.format_quote_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.writing,
      ),
    BentoNodeType.audioNote => (
        icon: Icons.graphic_eq_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.musicPlaylist => (
        icon: Icons.queue_music_rounded,
        accent: theme.sage,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.checkList => (
        icon: Icons.checklist_rounded,
        accent: theme.charcoal,
        category: _ModuleCategory.writing,
      ),
    BentoNodeType.locationPin => (
        icon: Icons.location_on_rounded,
        accent: theme.sage,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.countdown => (
        icon: Icons.calendar_month_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.paletteMood => (
        icon: Icons.palette_rounded,
        accent: theme.sage,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.bookMovie => (
        icon: Icons.menu_book_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.giftWish => (
        icon: Icons.card_giftcard_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.loveLetter => (
        icon: Icons.mail_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.writing,
      ),
    BentoNodeType.habitChips => (
        icon: Icons.auto_awesome_rounded,
        accent: theme.sage,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.photoStrip => (
        icon: Icons.photo_library_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.moodPulse => (
        icon: Icons.wb_sunny_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.cravingRecipe => (
        icon: Icons.restaurant_menu_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.planTicket => (
        icon: Icons.confirmation_number_rounded,
        accent: theme.sage,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.sketchDoodle => (
        icon: Icons.brush_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.polaroidThread => (
        icon: Icons.photo_size_select_large_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.aboutHer => (
        icon: Icons.auto_awesome_mosaic_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.wardrobeCloset => (
        icon: Icons.checkroom_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.coupleQuestion => (
        icon: Icons.question_answer_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.comfortKit => (
        icon: Icons.healing_rounded,
        accent: theme.sage,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.herManual => (
        icon: Icons.auto_stories_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.remindsMeOfYou => (
        icon: Icons.wb_twilight_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.ourDictionary => (
        icon: Icons.menu_book_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.writing,
      ),
    BentoNodeType.bucketList => (
        icon: Icons.flag_rounded,
        accent: theme.sage,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.reasonJar => (
        icon: Icons.volunteer_activism_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.togetherProjects => (
        icon: Icons.handyman_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.watchReadList => (
        icon: Icons.local_movies_rounded,
        accent: theme.espresso,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.dreamHome => (
        icon: Icons.home_work_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.places,
      ),
    BentoNodeType.careNotes => (
        icon: Icons.shield_outlined,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.herFlowers => (
        icon: Icons.local_florist_rounded,
        accent: theme.sage,
        category: _ModuleCategory.lifestyle,
      ),
    BentoNodeType.careCycle => (
        icon: Icons.nightlight_round,
        accent: theme.terracotta,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.herDreams => (
        icon: Icons.auto_awesome_rounded,
        accent: theme.brandAccent,
        category: _ModuleCategory.us,
      ),
    BentoNodeType.proudMoments => (
        icon: Icons.emoji_events_rounded,
        accent: theme.terracotta,
        category: _ModuleCategory.media,
      ),
    BentoNodeType.bookHighlights => (
        icon: Icons.auto_stories_outlined,
        accent: theme.espresso,
        category: _ModuleCategory.writing,
      ),
  };
}

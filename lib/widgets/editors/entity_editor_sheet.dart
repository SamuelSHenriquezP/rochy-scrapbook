import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/bento_node.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../theme/rochy_theme.dart';
import '../editorial_image.dart';
import 'rochy_photo_crop_sheet.dart';

/// Editor del perfil central de la persona ([BentoEntity]).
Future<void> showEntityEditorSheet(BuildContext context, WidgetRef ref) async {
  final state = ref.read(bentoCanvasProvider);
  if (state.isActiveNotebookReadOnly) return;
  final theme = ref.read(activeRochyThemeProvider);
  final entity = state.entity;
  final aboutHim = state.isTalkingAboutHim;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return _EntityEditorForm(
        entity: entity,
        theme: theme,
        aboutHim: aboutHim,
        onSave: (updated) {
          ref.read(bentoCanvasProvider.notifier).updateEntity(updated);
          Navigator.of(sheetContext).pop();
        },
      );
    },
  );
}

class _EntityEditorForm extends ConsumerStatefulWidget {
  const _EntityEditorForm({
    required this.entity,
    required this.theme,
    required this.aboutHim,
    required this.onSave,
  });

  final BentoEntity entity;
  final RochyThemeData theme;
  final bool aboutHim;
  final ValueChanged<BentoEntity> onSave;

  @override
  ConsumerState<_EntityEditorForm> createState() => _EntityEditorFormState();
}

class _EntityEditorFormState extends ConsumerState<_EntityEditorForm> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _subtitleCtrl;
  late final TextEditingController _bioCtrl;
  late DateTime _birthDate;
  late DateTime _anniversaryDate;
  late String _coverImageUrl;
  late String _canvasAtmosphere;
  late bool _showWelcomeBanner;

  static const _atmospheres = <({String id, String label, IconData icon})>[
    (id: 'clean', label: 'Limpio', icon: Icons.crop_square_rounded),
    (id: 'dotted', label: 'Punteado', icon: Icons.grain_rounded),
    (id: 'lined', label: 'Libreta', icon: Icons.notes_rounded),
    (id: 'cover_blur', label: 'Portada suave', icon: Icons.blur_on_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.entity.name);
    _subtitleCtrl = TextEditingController(text: widget.entity.subtitle);
    _bioCtrl = TextEditingController(text: widget.entity.shortBio);
    _birthDate = widget.entity.birthDate;
    _anniversaryDate = widget.entity.anniversaryDate;
    _coverImageUrl = widget.entity.coverImageUrl;
    _canvasAtmosphere = widget.entity.canvasAtmosphere;
    _showWelcomeBanner = widget.entity.showWelcomeBanner;
  }

  Future<void> _pickCoverPhoto() async {
    HapticFeedback.selectionClick();
    final service = ref.read(mediaAndAuthServiceProvider);
    final raw = await service.pickAndPersistImage(source: ImageSource.gallery);
    if (raw == null || !mounted) return;
    final cropped = await showRochyPhotoCropSheet(
      context,
      ref,
      sourcePath: raw,
      theme: widget.theme,
    );
    if (cropped == null || !mounted) return;
    setState(() => _coverImageUrl = cropped);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subtitleCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isBirth}) async {
    final initial = isBirth ? _birthDate : _anniversaryDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: DateTime(2040),
    );
    if (picked == null) return;
    setState(() {
      if (isBirth) {
        _birthDate = picked;
      } else {
        _anniversaryDate = picked;
      }
    });
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(22, 16, 22, 24 + bottomInset),
      decoration: BoxDecoration(
        color: theme.canvasBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: theme.borderTint),
      ),
      child: SingleChildScrollView(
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
              'Perfil de la persona',
              style: RochyTypography.brandTitle(theme.brandAccent)
                  .copyWith(fontSize: 23),
            ),
            const SizedBox(height: 14),
            _fieldLabel('Nombre o apodo', theme),
            TextField(
              controller: _nameCtrl,
              decoration: _inputDeco('Ej. Rochy, Camila…', theme),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Subtítulo del cuaderno', theme),
            TextField(
              controller: _subtitleCtrl,
              decoration: _inputDeco('Ej. Su mundo en pequeñas piezas', theme),
            ),
            const SizedBox(height: 12),
            _fieldLabel('Biografía breve / esencia', theme),
            TextField(
              controller: _bioCtrl,
              maxLines: 3,
              decoration: _inputDeco(
                'Qué ${widget.aboutHim ? 'lo' : 'la'} hace especial…',
                theme,
              ),
            ),
            const SizedBox(height: 14),
            _fieldLabel('Portada y atmósfera del cuaderno', theme),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.ivorySurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: theme.borderTint),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: _coverImageUrl.trim().isNotEmpty
                              ? EditorialImage(
                                  imageUrl: _coverImageUrl,
                                  fit: BoxFit.cover,
                                  fallbackScene:
                                      EditorialFallbackScene.cafeSunlit,
                                )
                              : Container(
                                  color: theme.brandAccent
                                      .withValues(alpha: 0.12),
                                  child: Icon(
                                    Icons.image_outlined,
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
                              'Foto de portada',
                              style: RochyTypography.sansTitle(
                                theme.inkPrimary,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              _coverImageUrl.trim().isNotEmpty
                                  ? 'Activa para portada y fondo difuminado'
                                  : 'Opcional · personaliza este cuaderno',
                              style: RochyTypography.metadata(
                                theme.inkSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _pickCoverPhoto,
                        child: Text(
                          _coverImageUrl.trim().isNotEmpty
                              ? 'Cambiar'
                              : 'Elegir',
                        ),
                      ),
                      if (_coverImageUrl.trim().isNotEmpty)
                        IconButton(
                          tooltip: 'Quitar portada',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() {
                            _coverImageUrl = '';
                            if (_canvasAtmosphere == 'cover_blur') {
                              _canvasAtmosphere = 'clean';
                            }
                          }),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: theme.inkSecondary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _atmospheres.map((opt) {
                      final selected = _canvasAtmosphere == opt.id;
                      final disabled = opt.id == 'cover_blur' &&
                          _coverImageUrl.trim().isEmpty;
                      return ChoiceChip(
                        avatar: Icon(opt.icon, size: 15),
                        label: Text(opt.label),
                        selected: selected,
                        onSelected: disabled
                            ? null
                            : (_) {
                                HapticFeedback.selectionClick();
                                setState(() => _canvasAtmosphere = opt.id);
                              },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: theme.brandAccent,
                    title: Text(
                      'Mostrar portada íntima arriba',
                      style: RochyTypography.sansTitle(
                        theme.inkPrimary,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      'Encabezado breve con portada y dedicatoria al abrir',
                      style: RochyTypography.metadata(
                        theme.inkSecondary,
                        fontSize: 11,
                      ),
                    ),
                    value: _showWelcomeBanner,
                    onChanged: (v) => setState(() => _showWelcomeBanner = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.inkPrimary,
                      side: BorderSide(color: theme.borderTint),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _pickDate(isBirth: true),
                    icon: Icon(
                      Icons.cake_rounded,
                      size: 16,
                      color: theme.terracotta,
                    ),
                    label: Text(
                      'Cumple: ${_formatDate(_birthDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.inkPrimary,
                      side: BorderSide(color: theme.borderTint),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _pickDate(isBirth: false),
                    icon: Icon(
                      Icons.favorite_rounded,
                      size: 16,
                      color: theme.terracotta,
                    ),
                    label: Text(
                      'Inicio: ${_formatDate(_anniversaryDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.brandAccent,
                  foregroundColor: const Color(0xFFFAF7F2),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  final name = _nameCtrl.text.trim();
                  widget.onSave(
                    widget.entity.copyWith(
                      name: name.isEmpty ? widget.entity.name : name,
                      subtitle: _subtitleCtrl.text.trim(),
                      shortBio: _bioCtrl.text.trim(),
                      coverImageUrl: _coverImageUrl,
                      canvasAtmosphere: _canvasAtmosphere,
                      showWelcomeBanner: _showWelcomeBanner,
                      birthDate: _birthDate,
                      anniversaryDate: _anniversaryDate,
                    ),
                  );
                },
                child: const Text('Guardar perfil'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String text, RochyThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: RochyTypography.metadata(
          theme.inkSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  InputDecoration _inputDeco(String hint, RochyThemeData theme) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: theme.ivorySurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: theme.borderTint),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: theme.borderTint),
      ),
    );
  }
}

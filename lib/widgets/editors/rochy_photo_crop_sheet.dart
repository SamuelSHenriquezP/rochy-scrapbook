import 'media_editor_surface.dart';
import 'package:flutter/foundation.dart';
import '../../services/rochy_protected_media.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/bento_canvas_provider.dart';
import '../../models/photo_tone.dart';
import '../../theme/rochy_theme.dart';

/// Edita una copia de la foto con una salida de hasta 1280 px por lado.
Future<String?> showRochyPhotoCropSheet(
  BuildContext context,
  WidgetRef ref, {
  required String sourcePath,
  required RochyThemeData theme,
  bool startSquare = false,
  ValueChanged<List<double>>? onSaveColor,
}) async {
  var editablePath = sourcePath;
  if (RochyProtectedMedia.isProtected(sourcePath)) {
    try {
      final media = ref.read(rochyProtectedMediaProvider);
      final config = ref.read(bentoCanvasProvider).cloudConfig;
      editablePath = kIsWeb
          ? Uri.dataFromBytes(await media.bytes(sourcePath, config),
                  mimeType: 'image/jpeg')
              .toString()
          : Uri.parse((await media.playback(sourcePath, config)).url)
              .toFilePath();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo abrir esta foto para editarla.')));
      }
      return null;
    }
  }
  if (!context.mounted) return null;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => MediaEditorSurface(
        accent: theme.terracotta,
        child: _RochyPhotoCropBody(
          sourcePath: editablePath,
          originalPath: sourcePath,
          theme: theme,
          startSquare: startSquare,
          onSaveColor: onSaveColor,
        )),
  );
}

enum _CropAspectPreset {
  free('Libre', null),
  square('1:1', 1.0),
  landscape('4:3', 4 / 3),
  portrait('3:4', 3 / 4),
  wide('16:9', 16 / 9),
  story('9:16', 9 / 16),
  polaroid('4:5', 4 / 5);

  const _CropAspectPreset(this.label, this.ratio);
  final String label;
  final double? ratio;
}

enum _DragHandle { none, move, topLeft, topRight, bottomLeft, bottomRight }

enum _PhotoTool { crop, filters, adjust }

enum _Adjustment {
  light('Brillo'),
  contrast('Contraste'),
  saturation('Saturación'),
  warmth('Temperatura');

  const _Adjustment(this.label);
  final String label;
}

class _RochyPhotoCropBody extends ConsumerStatefulWidget {
  const _RochyPhotoCropBody({
    required this.sourcePath,
    required this.originalPath,
    required this.theme,
    this.startSquare = false,
    this.onSaveColor,
  });

  final String sourcePath;
  final String originalPath;
  final RochyThemeData theme;
  final bool startSquare;
  final ValueChanged<List<double>>? onSaveColor;

  @override
  ConsumerState<_RochyPhotoCropBody> createState() =>
      _RochyPhotoCropBodyState();
}

class _RochyPhotoCropBodyState extends ConsumerState<_RochyPhotoCropBody> {
  double _rawAspectRatio = 1.0;
  ui.Image? _photo;
  _PhotoTool _tool = _PhotoTool.crop;
  PhotoFilter _filter = PhotoFilter.original;
  _Adjustment _adjustment = _Adjustment.light;
  final _adjustments = <_Adjustment, double>{};
  double _intensity = 1;
  double _straighten = 0;
  double get _straightenRadians => _straighten * math.pi / 180;
  bool _mirror = false;
  bool _compare = false;
  int _rotationQuarterTurns = 0;
  _CropAspectPreset _preset = _CropAspectPreset.free;
  Rect _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
  _DragHandle _activeHandle = _DragHandle.none;
  Rect? _dragStartCrop;
  Offset? _dragStartLocal;
  bool _saving = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _loadImageMeta();
  }

  Future<void> _loadImageMeta() async {
    try {
      final bytes = await ref
          .read(mediaAndAuthServiceProvider)
          .readPhotoBytes(widget.sourcePath);
      final photo = await decodeImageFromList(bytes);
      if (!mounted) {
        photo.dispose();
        return;
      }
      setState(() {
        _photo = photo;
        _rawAspectRatio = photo.width / photo.height;
      });
      if (widget.startSquare && mounted) {
        _applyPreset(_CropAspectPreset.square);
      }
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
  }

  List<double> get _colorMatrix => _filter.matrix(
        intensity: _intensity,
        brightness: _adjustments[_Adjustment.light] ?? 0,
        contrastAdjustment: _adjustments[_Adjustment.contrast] ?? 0,
        saturationAdjustment: _adjustments[_Adjustment.saturation] ?? 0,
        temperature: _adjustments[_Adjustment.warmth] ?? 0,
      );

  double get _effectiveAspectRatio =>
      _rotationQuarterTurns.isOdd ? (1.0 / _rawAspectRatio) : _rawAspectRatio;

  void _applyPreset(_CropAspectPreset preset) {
    HapticFeedback.selectionClick();
    setState(() {
      _preset = preset;
      if (preset.ratio == null) {
        return;
      }
      // Convertir razón deseada (w/h en píxeles) a coordenadas normalizadas (0..1)
      final targetNormRatio = preset.ratio! / _effectiveAspectRatio;
      final cx = _cropRect.center.dx;
      final cy = _cropRect.center.dy;
      var w = _cropRect.width.clamp(0.25, 1.0);
      var h = w / targetNormRatio;
      if (h > 1.0) {
        h = 1.0;
        w = h * targetNormRatio;
      }
      if (w > 1.0) {
        w = 1.0;
        h = w / targetNormRatio;
      }
      final left = (cx - w / 2).clamp(0.0, 1.0 - w);
      final top = (cy - h / 2).clamp(0.0, 1.0 - h);
      _cropRect = Rect.fromLTWH(left, top, w, h);
    });
  }

  void _rotate90(int direction) {
    HapticFeedback.selectionClick();
    setState(() {
      _rotationQuarterTurns = (_rotationQuarterTurns + direction) % 4;
      _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
    });
    if (_preset.ratio != null) _applyPreset(_preset);
  }

  _DragHandle _hitTestHandle(Offset local, Size box) {
    final pxRect = Rect.fromLTRB(
      _cropRect.left * box.width,
      _cropRect.top * box.height,
      _cropRect.right * box.width,
      _cropRect.bottom * box.height,
    );
    const cornerHit = 32.0;
    if ((local - pxRect.topLeft).distance <= cornerHit) {
      return _DragHandle.topLeft;
    }
    if ((local - pxRect.topRight).distance <= cornerHit) {
      return _DragHandle.topRight;
    }
    if ((local - pxRect.bottomLeft).distance <= cornerHit) {
      return _DragHandle.bottomLeft;
    }
    if ((local - pxRect.bottomRight).distance <= cornerHit) {
      return _DragHandle.bottomRight;
    }
    if (pxRect.inflate(10).contains(local)) {
      return _DragHandle.move;
    }
    return _DragHandle.none;
  }

  void _onPanUpdate(Offset local, Size box) {
    final startRect = _dragStartCrop;
    final startPt = _dragStartLocal;
    if (startRect == null ||
        startPt == null ||
        _activeHandle == _DragHandle.none) {
      return;
    }
    final dx = (local.dx - startPt.dx) / box.width;
    final dy = (local.dy - startPt.dy) / box.height;
    final minSpan = math.min(.12, math.min(startRect.width, startRect.height));

    setState(() {
      if (_activeHandle == _DragHandle.move) {
        final nl = (startRect.left + dx).clamp(0.0, 1.0 - startRect.width);
        final nt = (startRect.top + dy).clamp(0.0, 1.0 - startRect.height);
        _cropRect = Rect.fromLTWH(nl, nt, startRect.width, startRect.height);
        return;
      }

      var left = startRect.left;
      var top = startRect.top;
      var right = startRect.right;
      var bottom = startRect.bottom;

      switch (_activeHandle) {
        case _DragHandle.topLeft:
          left = (startRect.left + dx).clamp(0.0, right - minSpan);
          top = (startRect.top + dy).clamp(0.0, bottom - minSpan);
        case _DragHandle.topRight:
          right = (startRect.right + dx).clamp(left + minSpan, 1.0);
          top = (startRect.top + dy).clamp(0.0, bottom - minSpan);
        case _DragHandle.bottomLeft:
          left = (startRect.left + dx).clamp(0.0, right - minSpan);
          bottom = (startRect.bottom + dy).clamp(top + minSpan, 1.0);
        case _DragHandle.bottomRight:
          right = (startRect.right + dx).clamp(left + minSpan, 1.0);
          bottom = (startRect.bottom + dy).clamp(top + minSpan, 1.0);
        case _DragHandle.none:
        case _DragHandle.move:
          break;
      }

      if (_preset.ratio != null) {
        final ratio = _preset.ratio! / _effectiveAspectRatio;
        final fromLeft = _activeHandle == _DragHandle.topLeft ||
            _activeHandle == _DragHandle.bottomLeft;
        final fromTop = _activeHandle == _DragHandle.topLeft ||
            _activeHandle == _DragHandle.topRight;
        final anchorX = fromLeft ? startRect.right : startRect.left;
        final anchorY = fromTop ? startRect.bottom : startRect.top;
        final maxWidth = math.min(fromLeft ? anchorX : 1 - anchorX,
            (fromTop ? anchorY : 1 - anchorY) * ratio);
        final widthFromX = startRect.width + (fromLeft ? -dx : dx);
        final widthFromY = startRect.width + (fromTop ? -dy : dy) * ratio;
        final requested = dx.abs() * box.width >= dy.abs() * box.height
            ? widthFromX
            : widthFromY;
        final width =
            requested.clamp(math.min(.06, maxWidth), maxWidth).toDouble();
        final height = width / ratio;
        _cropRect = Rect.fromLTWH(fromLeft ? anchorX - width : anchorX,
            fromTop ? anchorY - height : anchorY, width, height);
        return;
      }

      _cropRect = Rect.fromLTRB(
        left.clamp(0.0, 0.95),
        top.clamp(0.0, 0.95),
        right.clamp(left + 0.05, 1.0),
        bottom.clamp(top + 0.05, 1.0),
      );
    });
  }

  Future<void> _save() async {
    final photo = _photo;
    if (_saving || photo == null) return;
    HapticFeedback.lightImpact();
    setState(() => _saving = true);
    try {
      final matrix = _colorMatrix;
      final res = await ref.read(mediaAndAuthServiceProvider).saveEditedPhoto(
            photo,
            crop: _cropRect,
            quarterTurns: _rotationQuarterTurns,
            mirror: _mirror,
            straightenRadians: _straightenRadians,
            colorMatrix: matrix,
          );
      if (!mounted) return;
      if (!listEquals(matrix, PhotoFilter.original.matrix())) {
        widget.onSaveColor?.call(matrix);
      }
      Navigator.of(context).pop(res.path);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudo guardar la foto. Puedes usar la original.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final h = MediaQuery.sizeOf(context).height;

    return Container(
      height: math.max(520, h * 0.88),
      decoration: const BoxDecoration(
        color: Color(0xFF1A1411),
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Editar foto',
                        style: RochyTypography.cardSerifTitle(
                          const Color(0xFFFAF7F2),
                          fontSize: 19,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Center(
                child: _photo == null
                    ? _loadFailed
                        ? const Text(
                            'No se pudo cargar esta foto para editarla.',
                            textAlign: TextAlign.center,
                          )
                        : const CircularProgressIndicator()
                    : AspectRatio(
                        aspectRatio: _effectiveAspectRatio,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final box = Size(
                                constraints.maxWidth, constraints.maxHeight);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: _tool != _PhotoTool.crop || _saving
                                  ? null
                                  : (details) {
                                      _activeHandle = _hitTestHandle(
                                          details.localPosition, box);
                                      _dragStartCrop = _cropRect;
                                      _dragStartLocal = details.localPosition;
                                    },
                              onPanUpdate: _tool != _PhotoTool.crop || _saving
                                  ? null
                                  : (details) =>
                                      _onPanUpdate(details.localPosition, box),
                              onPanEnd: (_) => _activeHandle = _DragHandle.none,
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Transform.flip(
                                      flipX: _mirror,
                                      child: Transform.rotate(
                                        angle: _straightenRadians,
                                        child: Transform.scale(
                                          scale: photoStraightenScale(
                                              _straightenRadians,
                                              _effectiveAspectRatio),
                                          child: RotatedBox(
                                            quarterTurns: _rotationQuarterTurns,
                                            child: ColorFiltered(
                                              colorFilter: ColorFilter.matrix(
                                                  _compare
                                                      ? PhotoFilter.original
                                                          .matrix()
                                                      : _colorMatrix),
                                              child: RawImage(
                                                  image: _photo,
                                                  fit: BoxFit.fill),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_tool == _PhotoTool.crop ||
                                      _cropRect !=
                                          const Rect.fromLTWH(0, 0, 1, 1))
                                    IgnorePointer(
                                        child: CustomPaint(
                                      painter: _CropOverlayPainter(
                                        normRect: _cropRect,
                                        accent: theme.terracotta,
                                        showHandles: _tool == _PhotoTool.crop,
                                      ),
                                    )),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ),
          ),
          if (_photo != null) _editingTools(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFAF7F2),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(context, widget.originalPath),
                      child: const Text('Usar original'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.terracotta,
                        foregroundColor: const Color(0xFFFAF7F2),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _saving || _photo == null ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        _saving ? 'Guardando…' : 'Guardar foto',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _editingTools() {
    final value = _adjustments[_adjustment] ?? 0;
    return IgnorePointer(
      ignoring: _saving,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Container(
            height: 58,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              children: [
                for (final (tool, label, icon) in const [
                  (_PhotoTool.crop, 'Recortar', Icons.crop_rounded),
                  (_PhotoTool.filters, 'Filtros', Icons.auto_awesome_rounded),
                  (_PhotoTool.adjust, 'Ajustar', Icons.tune_rounded),
                ])
                  Expanded(
                    child: _editorToolButton(
                      tool: tool,
                      label: label,
                      icon: icon,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_tool == _PhotoTool.crop) ...[
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              tooltip: 'Girar a la izquierda',
              onPressed: () => _rotate90(-1),
              icon: const Icon(Icons.rotate_left),
            ),
            IconButton(
              tooltip: 'Girar a la derecha',
              onPressed: () => _rotate90(1),
              icon: const Icon(Icons.rotate_right),
            ),
            IconButton(
              tooltip: 'Voltear horizontalmente',
              isSelected: _mirror,
              selectedIcon: const Icon(Icons.flip, color: Color(0xFFF2AC90)),
              onPressed: () => setState(() {
                _mirror = !_mirror;
                _cropRect = Rect.fromLTWH(1 - _cropRect.right, _cropRect.top,
                    _cropRect.width, _cropRect.height);
              }),
              icon: const Icon(Icons.flip),
            ),
            IconButton(
              tooltip: 'Restablecer encuadre',
              onPressed: () {
                _mirror = false;
                _rotationQuarterTurns = 0;
                _straighten = 0;
                _cropRect = const Rect.fromLTWH(0, 0, 1, 1);
                _applyPreset(widget.startSquare
                    ? _CropAspectPreset.square
                    : _CropAspectPreset.free);
              },
              icon: const Icon(Icons.restart_alt),
            ),
          ]),
          _toolStrip([
            for (final preset in _CropAspectPreset.values)
              ChoiceChip(
                label: Text(preset.label),
                selected: _preset == preset,
                onSelected: (_) => _applyPreset(preset),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Text('Enderezar ${_straighten.round()}°'),
              Expanded(
                child: Slider(
                  value: _straighten,
                  min: -15,
                  max: 15,
                  divisions: 30,
                  onChanged: (value) => setState(() => _straighten = value),
                ),
              ),
            ]),
          ),
        ] else ...[
          if (_tool == _PhotoTool.filters) ...[
            _toolStrip([
              for (final filter in PhotoFilter.values)
                ChoiceChip(
                  label: Text(filter.label),
                  selected: _filter == filter,
                  onSelected: (_) => setState(() {
                    _filter = filter;
                    _intensity = 1;
                    _compare = false;
                  }),
                ),
            ]),
            if (_filter != PhotoFilter.original)
              _tuningSlider(
                  'Intensidad',
                  _intensity,
                  0,
                  1,
                  (value) => setState(() {
                        _intensity = value;
                        _compare = false;
                      })),
          ] else ...[
            _toolStrip([
              for (final adjustment in _Adjustment.values)
                ChoiceChip(
                  label: Text(adjustment.label),
                  selected: _adjustment == adjustment,
                  onSelected: (_) => setState(() => _adjustment = adjustment),
                ),
            ]),
            _tuningSlider(
                _adjustment.label,
                value,
                -.6,
                .6,
                (value) => setState(() {
                      _adjustments[_adjustment] = value;
                      _compare = false;
                    })),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton.icon(
              onPressed: () => setState(() => _compare = !_compare),
              icon: const Icon(Icons.compare_outlined, size: 18),
              label: Text(_compare ? 'Ver edición' : 'Ver sin ajustes'),
            ),
            IconButton(
              tooltip: 'Restablecer color',
              onPressed: () => setState(() {
                _filter = PhotoFilter.original;
                _intensity = 1;
                _adjustments.clear();
                _compare = false;
              }),
              icon: const Icon(Icons.restart_alt),
            ),
          ]),
        ],
      ]),
    );
  }

  Widget _editorToolButton({
    required _PhotoTool tool,
    required String label,
    required IconData icon,
  }) {
    final selected = _tool == tool;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _tool = tool;
          _compare = false;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: selected ? widget.theme.terracotta : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: Colors.white.withValues(alpha: .94)),
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFFAF7F2),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolStrip(List<Widget> items) => SizedBox(
        height: 46,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          itemBuilder: (_, index) => items[index],
          separatorBuilder: (_, __) => const SizedBox(width: 8),
        ),
      );

  Widget _tuningSlider(String label, double value, double min, double max,
          ValueChanged<double> onChanged) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          Text('$label ${(value * 100).round()} %'),
          Expanded(
            child: Slider(
              value: value,
              min: min,
              max: max,
              divisions: (max * 100 - min * 100).round(),
              semanticFormatterCallback: (value) =>
                  '$label ${(value * 100).round()} por ciento',
              onChanged: onChanged,
            ),
          ),
        ]),
      );
}

class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter({
    required this.normRect,
    required this.accent,
    required this.showHandles,
  });

  final Rect normRect;
  final Color accent;
  final bool showHandles;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final crop = Rect.fromLTRB(
      normRect.left * size.width,
      normRect.top * size.height,
      normRect.right * size.width,
      normRect.bottom * size.height,
    );

    final dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.56);
    final maskPath = Path()
      ..addRect(full)
      ..addRect(crop)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(maskPath, dimPaint);
    if (!showHandles) return;

    // Borde exterior blanco
    canvas.drawRect(
      crop,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Rejilla de tercios
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.34)
      ..strokeWidth = 0.9;
    final dx = crop.width / 3;
    final dy = crop.height / 3;
    for (var i = 1; i <= 2; i++) {
      canvas.drawLine(
        Offset(crop.left + dx * i, crop.top),
        Offset(crop.left + dx * i, crop.bottom),
        gridPaint,
      );
      canvas.drawLine(
        Offset(crop.left, crop.top + dy * i),
        Offset(crop.right, crop.top + dy * i),
        gridPaint,
      );
    }

    // Esquinas gruesas de agarre
    final handlePaint = Paint()
      ..color = Color.lerp(accent, Colors.white, 0.25)!
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4.2;
    final arm = math.min(22.0, math.min(crop.width, crop.height) * 0.35);

    void drawCorner(Offset corner, double sx, double sy) {
      final path = Path()
        ..moveTo(corner.dx + sx * arm, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + sy * arm);
      canvas.drawPath(path, handlePaint);
    }

    drawCorner(crop.topLeft, 1, 1);
    drawCorner(crop.topRight, -1, 1);
    drawCorner(crop.bottomLeft, 1, -1);
    drawCorner(crop.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.normRect != normRect ||
        oldDelegate.accent != accent ||
        oldDelegate.showHandles != showHandles;
  }
}

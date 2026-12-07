import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/bento_node.dart';
import '../../theme/rochy_theme.dart';

/// Editor visual por fichas para los 6 módulos personales íntimos.
/// Sincroniza directamente con [controller] (una entrada por línea) para mantener
/// compatibilidad total con Deshacer/Rehacer y vista previa en vivo.
class PersonalKeepsakeLinesEditor extends StatefulWidget {
  const PersonalKeepsakeLinesEditor({
    super.key,
    required this.type,
    required this.controller,
    required this.theme,
  });

  final BentoNodeType type;
  final TextEditingController controller;
  final RochyThemeData theme;

  @override
  State<PersonalKeepsakeLinesEditor> createState() =>
      _PersonalKeepsakeLinesEditorState();
}

class _RowDraft {
  _RowDraft({
    required this.a,
    this.b = '',
    this.c = '',
  })  : ctrlA = TextEditingController(text: a),
        ctrlB = TextEditingController(text: b),
        ctrlC = TextEditingController(text: c);

  String a;
  String b;
  String c;
  final TextEditingController ctrlA;
  final TextEditingController ctrlB;
  final TextEditingController ctrlC;

  void dispose() {
    ctrlA.dispose();
    ctrlB.dispose();
    ctrlC.dispose();
  }
}

class _PersonalKeepsakeLinesEditorState
    extends State<PersonalKeepsakeLinesEditor> {
  final List<_RowDraft> _rows = <_RowDraft>[];
  bool _internalSync = false;

  @override
  void initState() {
    super.initState();
    _loadFromController();
    widget.controller.addListener(_onExternalChange);
  }

  @override
  void didUpdateWidget(covariant PersonalKeepsakeLinesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onExternalChange);
      widget.controller.addListener(_onExternalChange);
      _loadFromController();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onExternalChange);
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _onExternalChange() {
    if (_internalSync) return;
    _loadFromController();
    if (mounted) setState(() {});
  }

  void _loadFromController() {
    for (final row in _rows) {
      row.dispose();
    }
    _rows.clear();
    final rawLines = widget.controller.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    for (final line in rawLines) {
      _rows.add(_parseLine(line));
    }
    if (_rows.isEmpty) {
      _rows.add(
        _RowDraft(
          a: '',
          b: '',
          c: switch (widget.type) {
            BentoNodeType.bucketList => 'Pronto',
            BentoNodeType.togetherProjects => '4',
            BentoNodeType.watchReadList => 'movie|todo',
            BentoNodeType.careNotes => 'remember',
            _ => '',
          },
        ),
      );
    }
  }

  _RowDraft _parseLine(String line) {
    return switch (widget.type) {
      BentoNodeType.comfortKit ||
      BentoNodeType.herManual ||
      BentoNodeType.dreamHome ||
      BentoNodeType.herDreams =>
        () {
          final idx = line.indexOf(':');
          if (idx > 0) {
            return _RowDraft(
              a: line.substring(0, idx).trim(),
              b: line.substring(idx + 1).trim(),
            );
          }
          return _RowDraft(a: line, b: '');
        }(),
      BentoNodeType.ourDictionary ||
      BentoNodeType.proudMoments ||
      BentoNodeType.bookHighlights =>
        () {
          final pipe = line.indexOf('|');
          final main = pipe > 0 ? line.substring(0, pipe).trim() : line;
          final third = pipe > 0 ? line.substring(pipe + 1).trim() : '';
          final colon = main.indexOf(':');
          return _RowDraft(
            a: colon > 0 ? main.substring(0, colon).trim() : main,
            b: colon > 0 ? main.substring(colon + 1).trim() : '',
            c: third,
          );
        }(),
      BentoNodeType.bucketList => () {
          final pipe = line.indexOf('|');
          final text = pipe > 0 ? line.substring(0, pipe).trim() : line;
          final stage = pipe > 0 ? line.substring(pipe + 1).trim() : 'Pronto';
          return _RowDraft(a: text, c: stage);
        }(),
      BentoNodeType.togetherProjects => () {
          final pipe = line.indexOf('|');
          final title = pipe > 0 ? line.substring(0, pipe).trim() : line;
          final eager = pipe > 0 ? line.substring(pipe + 1).trim() : '4';
          return _RowDraft(a: title, c: eager);
        }(),
      BentoNodeType.watchReadList => () {
          final parts = line.split('|').map((s) => s.trim()).toList();
          final title = parts.isNotEmpty ? parts[0] : line;
          final kind = parts.length > 1 && parts[1].isNotEmpty
              ? parts[1]
              : 'movie';
          final status =
              parts.length > 2 && parts[2].isNotEmpty ? parts[2] : 'todo';
          return _RowDraft(a: title, b: kind, c: status);
        }(),
      BentoNodeType.careNotes => () {
          final idx = line.indexOf(':');
          if (idx > 0) {
            return _RowDraft(
              c: line.substring(0, idx).trim(),
              a: line.substring(idx + 1).trim(),
            );
          }
          return _RowDraft(c: 'remember', a: line);
        }(),
      _ => _RowDraft(a: line),
    };
  }

  void _syncToController() {
    final serialized = <String>[];
    for (final row in _rows) {
      final a = row.ctrlA.text.trim();
      final b = row.ctrlB.text.trim();
      final c = row.ctrlC.text.trim();
      switch (widget.type) {
        case BentoNodeType.comfortKit:
        case BentoNodeType.herManual:
        case BentoNodeType.dreamHome:
        case BentoNodeType.herDreams:
          if (a.isEmpty && b.isEmpty) continue;
          serialized.add(a.isNotEmpty ? '$a: $b' : b);
        case BentoNodeType.ourDictionary:
        case BentoNodeType.proudMoments:
        case BentoNodeType.bookHighlights:
          if (a.isEmpty && b.isEmpty) continue;
          final base = b.isNotEmpty ? '$a: $b' : a;
          serialized.add(c.isNotEmpty ? '$base | $c' : base);
        case BentoNodeType.bucketList:
        case BentoNodeType.togetherProjects:
          if (a.isEmpty) continue;
          serialized.add(c.isNotEmpty ? '$a | $c' : a);
        case BentoNodeType.watchReadList:
          if (a.isEmpty) continue;
          final kind = b.isNotEmpty ? b : 'movie';
          final status = c.isNotEmpty ? c : 'todo';
          serialized.add('$a | $kind | $status');
        case BentoNodeType.careNotes:
          if (a.isEmpty) continue;
          final cat = c.isNotEmpty ? c : 'remember';
          serialized.add('$cat: $a');
        default:
          if (a.isEmpty) continue;
          serialized.add(a);
      }
    }
    _internalSync = true;
    widget.controller.text = serialized.join('\n');
    _internalSync = false;
  }

  void _addRow({String a = '', String b = '', String c = ''}) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_rows.length == 1 &&
          _rows.first.ctrlA.text.trim().isEmpty &&
          _rows.first.ctrlB.text.trim().isEmpty &&
          a.isNotEmpty) {
        _rows.first.ctrlA.text = a;
        _rows.first.ctrlB.text = b;
        if (c.isNotEmpty) _rows.first.ctrlC.text = c;
      } else {
        _rows.add(
          _RowDraft(
            a: a,
            b: b,
            c: c.isNotEmpty
                ? c
                : (widget.type == BentoNodeType.bucketList ? 'Pronto' : ''),
          ),
        );
      }
    });
    _syncToController();
  }

  void _removeRow(int index) {
    HapticFeedback.lightImpact();
    setState(() {
      final removed = _rows.removeAt(index);
      removed.dispose();
      if (_rows.isEmpty) {
        _rows.add(
          _RowDraft(
            a: '',
            c: widget.type == BentoNodeType.bucketList ? 'Pronto' : '',
          ),
        );
      }
    });
    _syncToController();
  }

  List<String> get _quickChips => switch (widget.type) {
        BentoNodeType.comfortKit => const <String>[
            'Triste',
            'Estresada',
            'Cansada',
            'Feliz',
          ],
        BentoNodeType.herManual => const <String>[
            'Flor favorita',
            'Café exacto',
            'Perfume',
            'Película confort',
            'Helado',
            'Canción',
          ],
        BentoNodeType.dreamHome => const <String>[
            'Sala',
            'Cocina',
            'Rincón de café',
            'Plantas',
            'Cuarto',
          ],
        _ => const <String>[],
      };

  String get _addLabel => switch (widget.type) {
        BentoNodeType.comfortKit => 'Añadir estado',
        BentoNodeType.herManual => 'Añadir favorito',
        BentoNodeType.remindsMeOfYou => 'Añadir hallazgo',
        BentoNodeType.ourDictionary => 'Añadir palabra o apodo',
        BentoNodeType.bucketList => 'Añadir sueño o meta',
        BentoNodeType.reasonJar => 'Añadir papelito',
        BentoNodeType.togetherProjects => 'Añadir proyecto juntos',
        BentoNodeType.watchReadList => 'Añadir película, serie o libro',
        BentoNodeType.dreamHome => 'Añadir idea de hogar',
        BentoNodeType.careNotes => 'Añadir nota de cuidado',
        BentoNodeType.herFlowers => 'Añadir flor o planta',
        BentoNodeType.careCycle => 'Añadir antojo o mimo',
        BentoNodeType.herDreams => 'Añadir sueño suyo',
        BentoNodeType.proudMoments => 'Añadir logro',
        BentoNodeType.bookHighlights => 'Añadir subrayado',
        _ => 'Añadir',
      };

  InputDecoration _miniDeco(String hint, RochyThemeData theme) {
    return InputDecoration(
      hintText: hint,
      hintStyle: RochyTypography.metadata(
        theme.inkSecondary.withValues(alpha: 0.7),
        fontSize: 12,
      ),
      isDense: true,
      filled: true,
      fillColor: theme.canvasBackground.withValues(alpha: 0.72),
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.borderTint),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.borderTint),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.brandAccent, width: 1.2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final chips = _quickChips;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (chips.isNotEmpty) ...<Widget>[
          Text(
            'Atajos rápidos',
            style: RochyTypography.metadata(
              theme.inkSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: chips.map((chip) {
              return ActionChip(
                backgroundColor: theme.ivorySurface,
                side: BorderSide(color: theme.borderTint),
                visualDensity: VisualDensity.compact,
                label: Text(
                  '+ $chip',
                  style: RochyTypography.metadata(
                    theme.inkPrimary,
                    fontSize: 11.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () => _addRow(a: chip),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < _rows.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: theme.ivorySurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.borderTint),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: _buildRowFields(i, _rows[i], theme)),
                IconButton(
                  tooltip: 'Quitar',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _removeRow(i),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 17,
                    color: theme.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.brandAccent,
              side: BorderSide(
                color: theme.brandAccent.withValues(alpha: 0.42),
              ),
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: const StadiumBorder(),
            ),
            onPressed: () => _addRow(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: Text(_addLabel),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildRowFields(int index, _RowDraft row, RochyThemeData theme) {
    return switch (widget.type) {
      BentoNodeType.comfortKit => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Estado (ej. Triste, Estresada…)', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              maxLines: 2,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.8),
              decoration: _miniDeco('Qué la calma, alegra o ayuda…', theme),
            ),
          ],
        ),
      BentoNodeType.herManual => Row(
          children: <Widget>[
            Expanded(
              flex: 4,
              child: TextField(
                controller: row.ctrlA,
                onChanged: (_) => _syncToController(),
                style:
                    RochyTypography.sansTitle(theme.inkPrimary, fontSize: 12.5),
                decoration: _miniDeco('Dato', theme),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 6,
              child: TextField(
                controller: row.ctrlB,
                onChanged: (_) => _syncToController(),
                style:
                    RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.8),
                decoration: _miniDeco('Su favorito exacto…', theme),
              ),
            ),
          ],
        ),
      BentoNodeType.ourDictionary => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Apodo o palabra nuestra', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              maxLines: 2,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.8),
              decoration: _miniDeco('Qué significa para los dos…', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlC,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.metadata(theme.inkSecondary, fontSize: 12),
              decoration: _miniDeco('Dónde nació (opcional)', theme),
            ),
          ],
        ),
      BentoNodeType.bucketList => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Sueño o meta juntos…', theme),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              children: const <String>['Este año', 'Pronto', 'Algún día']
                  .map((stage) {
                final selected = row.ctrlC.text.trim() == stage;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => row.ctrlC.text = stage);
                    _syncToController();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? theme.brandAccent
                          : theme.canvasBackground,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected ? theme.brandAccent : theme.borderTint,
                      ),
                    ),
                    child: Text(
                      stage,
                      style: RochyTypography.metadata(
                        selected ? const Color(0xFFFAF7F2) : theme.inkSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      BentoNodeType.reasonJar => TextField(
          controller: row.ctrlA,
          maxLines: 2,
          onChanged: (_) => _syncToController(),
          style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
          decoration:
              _miniDeco('Papelito #${index + 1}: Una razón bonita…', theme),
        ),
      BentoNodeType.togetherProjects => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
              decoration:
                  _miniDeco('Ej. Cocinar ramen casero, clase de cerámica…', theme),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text(
                  'Ganas:',
                  style: RochyTypography.metadata(theme.inkSecondary, fontSize: 11),
                ),
                const SizedBox(width: 8),
                for (var lvl = 1; lvl <= 5; lvl++)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => row.ctrlC.text = '$lvl');
                      _syncToController();
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        Icons.circle,
                        size: 13,
                        color: (int.tryParse(row.ctrlC.text) ?? 4) >= lvl
                            ? theme.terracotta
                            : theme.borderTint,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      BentoNodeType.watchReadList => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Título de película, serie o libro…', theme),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final k in const <({String id, String label})>[
                  (id: 'movie', label: 'Película'),
                  (id: 'series', label: 'Serie'),
                  (id: 'book', label: 'Libro'),
                ])
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => row.ctrlB.text = k.id);
                      _syncToController();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (row.ctrlB.text.isEmpty ? 'movie' : row.ctrlB.text) ==
                                k.id
                            ? theme.espresso
                            : theme.canvasBackground,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        k.label,
                        style: RochyTypography.metadata(
                          (row.ctrlB.text.isEmpty ? 'movie' : row.ctrlB.text) ==
                                  k.id
                              ? const Color(0xFFFAF7F2)
                              : theme.inkSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                for (final st in const <({String id, String label})>[
                  (id: 'todo', label: 'Por ver'),
                  (id: 'watching', label: 'Viendo'),
                  (id: 'done', label: 'Visto'),
                ])
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => row.ctrlC.text = st.id);
                      _syncToController();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (row.ctrlC.text.isEmpty ? 'todo' : row.ctrlC.text) ==
                                st.id
                            ? theme.brandAccent
                            : theme.canvasBackground,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        st.label,
                        style: RochyTypography.metadata(
                          (row.ctrlC.text.isEmpty ? 'todo' : row.ctrlC.text) ==
                                  st.id
                              ? const Color(0xFFFAF7F2)
                              : theme.inkSecondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      BentoNodeType.dreamHome => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 12.8),
              decoration: _miniDeco('Ambiente (ej. Sala, Cocina, Café…)', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              maxLines: 2,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.8),
              decoration:
                  _miniDeco('Idea o detalle soñado para ese rincón…', theme),
            ),
          ],
        ),
      BentoNodeType.careNotes => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 6,
              children: const <({String id, String label})>[
                (id: 'dislike', label: 'No le gusta'),
                (id: 'allergy', label: 'Alergia'),
                (id: 'remember', label: 'Recordar'),
              ].map((cat) {
                final cur = row.ctrlC.text.isEmpty ? 'remember' : row.ctrlC.text;
                final selected = cur == cat.id;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => row.ctrlC.text = cat.id);
                    _syncToController();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? theme.terracotta : theme.canvasBackground,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      cat.label,
                      style: RochyTypography.metadata(
                        selected ? const Color(0xFFFAF7F2) : theme.inkSecondary,
                        fontSize: 10.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
              decoration:
                  _miniDeco('Ej. Sin cebolla cruda, le da frío en cine…', theme),
            ),
          ],
        ),
      BentoNodeType.herDreams => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Sueño o meta personal suya…', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.6),
              decoration: _miniDeco('Cómo apoyarla (opcional)…', theme),
            ),
          ],
        ),
      BentoNodeType.proudMoments => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 13),
              decoration: _miniDeco('Logro o momento de orgullo…', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.6),
              decoration: _miniDeco('Nota breve de por qué te llenó de orgullo…', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlC,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.metadata(theme.inkSecondary, fontSize: 12),
              decoration: _miniDeco('Fecha (opcional, ej. Dic 2026)', theme),
            ),
          ],
        ),
      BentoNodeType.bookHighlights => Column(
          children: <Widget>[
            TextField(
              controller: row.ctrlA,
              maxLines: 3,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 12.8),
              decoration: _miniDeco('Cita o pasaje subrayado…', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlB,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.sansTitle(theme.inkPrimary, fontSize: 12.6),
              decoration: _miniDeco('Libro y autor (ej. El Principito)', theme),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: row.ctrlC,
              onChanged: (_) => _syncToController(),
              style: RochyTypography.metadata(theme.inkSecondary, fontSize: 12),
              decoration: _miniDeco('Página (opcional, ej. 42)', theme),
            ),
          ],
        ),
      _ => TextField(
          controller: row.ctrlA,
          maxLines: 2,
          onChanged: (_) => _syncToController(),
          style: RochyTypography.sansBody(theme.inkPrimary, fontSize: 13),
          decoration: _miniDeco('Escribe un detalle…', theme),
        ),
    };
  }
}

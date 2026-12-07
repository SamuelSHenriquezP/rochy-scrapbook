import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../theme/rochy_theme.dart';
import '../widgets/editorial_image.dart';
import '../widgets/editors/node_editor_sheet.dart';

@immutable
class IncomingSharePayload {
  const IncomingSharePayload({
    required this.kind,
    this.text = '',
    this.subject = '',
    this.paths = const <String>[],
  });

  /// 'text', 'image', 'images', 'video'
  final String kind;
  final String text;
  final String subject;
  final List<String> paths;

  bool get isMusicLink {
    final lower = text.toLowerCase();
    return lower.contains('spotify.com') ||
        lower.contains('youtu.be') ||
        lower.contains('youtube.com') ||
        lower.contains('music.apple.com');
  }

  bool get isMapLink {
    final lower = text.toLowerCase();
    return lower.contains('maps.google.') ||
        lower.contains('maps.app.goo.gl') ||
        lower.contains('goo.gl/maps') ||
        lower.contains('openstreetmap.org');
  }

  String? get extractedUrl {
    final match = RegExp(r'https?://\S+').firstMatch(text);
    return match?.group(0);
  }

  factory IncomingSharePayload.fromMap(Map<Object?, Object?> raw) {
    final pathsRaw = raw['paths'];
    return IncomingSharePayload(
      kind: (raw['kind'] as String? ?? 'text').trim(),
      text: (raw['text'] as String? ?? '').trim(),
      subject: (raw['subject'] as String? ?? '').trim(),
      paths: pathsRaw is List
          ? pathsRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : const <String>[],
    );
  }
}

/// Puente nativo para recibir fotos, videos, enlaces y texto compartidos desde
/// cualquier otra app de Android hacia US.
class RochyShareReceiver {
  static const MethodChannel _channel =
      MethodChannel('com.rochy.rochy/share_intent');

  static void attachListener(ValueChanged<IncomingSharePayload> onShare) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShareReceived' && call.arguments is Map) {
        onShare(
          IncomingSharePayload.fromMap(
            call.arguments as Map<Object?, Object?>,
          ),
        );
      }
    });
  }

  static Future<IncomingSharePayload?> consumeInitialShare() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('getInitialShare');
      if (raw is Map) {
        return IncomingSharePayload.fromMap(raw);
      }
    } catch (_) {
      // Silencioso en entornos sin canal registrado.
    }
    return null;
  }
}

/// Hoja rápida "Guardar en US" cuando llega contenido compartido desde otra app.
Future<void> showIncomingShareSheet(
  BuildContext context,
  WidgetRef ref,
  IncomingSharePayload share,
) async {
  final canvas = ref.read(bentoCanvasProvider);
  final theme = ref.read(activeRochyThemeProvider);
  final writableBooks = canvas.visibleNotebooks
      .where((b) => !b.entity.isReadOnlyFor(canvas.viewerAuthor))
      .toList();
  if (writableBooks.isEmpty) return;

  String selectedNotebookId = writableBooks
          .any((b) => b.entity.id == canvas.activeNotebookId)
      ? canvas.activeNotebookId
      : writableBooks.first.entity.id;

  final options = _suggestedTypesFor(share);
  BentoNodeType selectedType = options.first;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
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
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: theme.brandAccent.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.move_to_inbox_rounded,
                        size: 19,
                        color: theme.brandAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Guardar en US',
                            style: RochyTypography.brandTitle(theme.brandAccent)
                                .copyWith(fontSize: 21),
                          ),
                          Text(
                            _shareSummary(share),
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
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: Icon(Icons.close_rounded, color: theme.inkSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Vista previa rápida del contenido compartido
                if (share.paths.isNotEmpty &&
                    (share.kind == 'image' || share.kind == 'images'))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                      height: 132,
                      width: double.infinity,
                      child: EditorialImage(
                        imageUrl: share.paths.first,
                        fit: BoxFit.cover,
                        fallbackScene: EditorialFallbackScene.cafeSunlit,
                      ),
                    ),
                  )
                else if (share.text.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.ivorySurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: theme.borderTint),
                    ),
                    child: Text(
                      share.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: RochyTypography.sansBody(
                        theme.inkPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ),

                const SizedBox(height: 14),
                Text(
                  'Cuaderno',
                  style: RochyTypography.metadata(
                    theme.inkSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: writableBooks.map((book) {
                    final selected = book.entity.id == selectedNotebookId;
                    return ChoiceChip(
                      label: Text(book.entity.name),
                      selected: selected,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setSheetState(() => selectedNotebookId = book.entity.id);
                      },
                    );
                  }).toList(),
                ),

                const SizedBox(height: 14),
                Text(
                  'Guardar como',
                  style: RochyTypography.metadata(
                    theme.inkSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: options.map((type) {
                    final selected = type == selectedType;
                    return ChoiceChip(
                      label: Text(type.displayName),
                      selected: selected,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setSheetState(() => selectedType = type);
                      },
                    );
                  }).toList(),
                ),

                const SizedBox(height: 18),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.brandAccent,
                          side: BorderSide(
                            color: theme.brandAccent.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          final notifier =
                              ref.read(bentoCanvasProvider.notifier);
                          notifier.switchNotebook(selectedNotebookId);
                          notifier.setTabIndex(0);
                          final draft = _buildNodeFromShare(
                            share: share,
                            type: selectedType,
                            authorId: canvas.viewerAuthor,
                          );
                          notifier.addNode(draft);
                          Navigator.of(sheetContext).pop();
                          if (context.mounted) {
                            showNodeEditorSheet(
                              context,
                              ref,
                              type: draft.type,
                              existingNode: draft,
                            );
                          }
                        },
                        child: const Text('Personalizar'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.brandAccent,
                          foregroundColor: const Color(0xFFFAF7F2),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final notifier =
                              ref.read(bentoCanvasProvider.notifier);
                          notifier.switchNotebook(selectedNotebookId);
                          notifier.setTabIndex(0);
                          final draft = _buildNodeFromShare(
                            share: share,
                            type: selectedType,
                            authorId: canvas.viewerAuthor,
                          );
                          notifier.addNode(draft);
                          Navigator.of(sheetContext).pop();
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Guardado en tu cuaderno como ${selectedType.displayName}.',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Guardar ahora'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

List<BentoNodeType> _suggestedTypesFor(IncomingSharePayload share) {
  if (share.kind == 'images') {
    return const <BentoNodeType>[
      BentoNodeType.photoStrip,
      BentoNodeType.photoHero,
    ];
  }
  if (share.kind == 'image') {
    return const <BentoNodeType>[
      BentoNodeType.photoHero,
      BentoNodeType.remindsMeOfYou,
      BentoNodeType.locationPin,
    ];
  }
  if (share.kind == 'video') {
    return const <BentoNodeType>[BentoNodeType.videoMemory];
  }
  if (share.isMusicLink) {
    return const <BentoNodeType>[
      BentoNodeType.musicPlaylist,
      BentoNodeType.quote,
    ];
  }
  if (share.isMapLink) {
    return const <BentoNodeType>[
      BentoNodeType.locationPin,
      BentoNodeType.planTicket,
    ];
  }
  return const <BentoNodeType>[
    BentoNodeType.quote,
    BentoNodeType.remindsMeOfYou,
    BentoNodeType.loveLetter,
  ];
}

String _shareSummary(IncomingSharePayload share) {
  return switch (share.kind) {
    'images' => '${share.paths.length} fotos compartidas',
    'image' => 'Foto compartida desde otra app',
    'video' => 'Video compartido desde otra app',
    _ when share.isMusicLink => 'Enlace de música compartido',
    _ when share.isMapLink => 'Ubicación compartida',
    _ => 'Texto o enlace compartido',
  };
}

BentoNode _buildNodeFromShare({
  required IncomingSharePayload share,
  required BentoNodeType type,
  required String authorId,
}) {
  final now = DateTime.now();
  final id = 'node_shared_${now.microsecondsSinceEpoch}';
  final firstPath = share.paths.isNotEmpty ? share.paths.first : '';
  final fallbackTitle = share.subject.isNotEmpty
      ? share.subject
      : (share.text.isNotEmpty && !share.text.startsWith('http')
          ? share.text.split('\n').first
          : 'Recuerdo compartido');

  final BentoPayload payload = switch (type) {
    BentoNodeType.photoStrip => PhotoStripPayload(
        title: fallbackTitle,
        imageUrls: List<String>.of(share.paths),
        caption: share.text,
      ),
    BentoNodeType.photoHero => PhotoHeroPayload(
        title: fallbackTitle,
        imageUrl: firstPath,
        storyBody: share.text,
        locationLabel: '',
        dateLabel: '${now.day}/${now.month}/${now.year}',
      ),
    BentoNodeType.videoMemory => VideoMemoryPayload(
        title: fallbackTitle,
        videoSource: firstPath,
        thumbnailUrl: '',
        caption: share.text,
        locationLabel: '',
        dateLabel: '${now.day}/${now.month}/${now.year}',
      ),
    BentoNodeType.musicPlaylist => MusicPlaylistPayload(
        title: share.subject.isNotEmpty ? share.subject : 'Canción compartida',
        tracks: <RochyAudioTrack>[
          RochyAudioTrack(
            id: 'trk_${now.microsecondsSinceEpoch}',
            title: share.subject.isNotEmpty
                ? share.subject
                : 'Canción recomendada',
            source: share.extractedUrl ?? share.text,
          ),
        ],
      ),
    BentoNodeType.locationPin => LocationPinPayload(
        placeName: share.subject.isNotEmpty ? share.subject : 'Lugar guardado',
        coordinatesLabel: '',
        style: LocationPinStyle.polaroid,
        caption: share.extractedUrl ?? share.text,
        memoryNote: share.text,
        imageUrl: firstPath,
      ),
    BentoNodeType.planTicket => PlanTicketPayload(
        title: share.subject.isNotEmpty ? share.subject : 'Plan por hacer',
        promiseNote: share.text,
        whenLabel: 'Pronto',
        placeLabel: share.extractedUrl ?? '',
      ),
    BentoNodeType.remindsMeOfYou => RemindsMeOfYouPayload(
        title: 'Me recordó a ti',
        items: <RemindsMeItem>[
          RemindsMeItem(
            note: share.text.isNotEmpty
                ? share.text
                : 'Vi esto y pensé en ti',
            imageUrl: firstPath,
            dateLabel: '${now.day}/${now.month}/${now.year}',
          ),
        ],
      ),
    BentoNodeType.loveLetter => LoveLetterPayload(
        title: share.subject.isNotEmpty ? share.subject : 'Para ti',
        previewLine: share.text,
        letterBody: share.text,
        signature: '',
      ),
    _ => QuotePayload(
        quoteText: share.text.isNotEmpty ? share.text : fallbackTitle,
        contextLabel: share.subject,
      ),
  };

  final isWide = type == BentoNodeType.photoHero ||
      type == BentoNodeType.videoMemory ||
      type == BentoNodeType.photoStrip;

  return BentoNode(
    id: id,
    type: type,
    colSpan: isWide ? 2 : 1,
    rowSpan: isWide ? 3 : 2,
    colorTheme: BentoColorTheme.ivory,
    linkedNodeIds: const <String>[],
    tags: const <String>[],
    payload: payload,
    createdAt: now,
    updatedAt: now,
    authorId: authorId,
  );
}

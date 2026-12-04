import 'package:flutter/material.dart';

import '../../models/bento_node.dart';
import '../../services/media_and_auth_service.dart';
import '../../theme/rochy_theme.dart';
import '../playlist_record.dart';

Future<RochyAudioTrack?> showMusicSongEditor(
  BuildContext context,
  MediaAndAuthService media, {
  required RochyThemeData theme,
  required Future<String?> Function() pickCover,
  RochyAudioTrack? song,
}) {
  final form = GlobalKey<FormState>();
  var title = song?.title ?? '';
  var artist = song?.artist ?? '';
  var link = song?.link ?? '';
  var note = song?.note ?? '';
  var source = song?.source ?? '';
  var cover = song?.coverImageUrl ?? '';
  var busy = false;
  var special = song?.isSpecial ?? false;
  return showDialog<RochyAudioTrack>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        InputDecoration field(String label, IconData icon, {String? hint}) =>
            InputDecoration(
              labelText: label,
              hintText: hint,
              prefixIcon: Icon(icon, size: 19),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            );
        Future<void> pick(Future<String?> Function() action,
            ValueChanged<String> apply) async {
          update(() => busy = true);
          try {
            final path = await action();
            if (context.mounted && path != null && path.isNotEmpty) {
              update(() => apply(path));
            }
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(
                    content: Text('No se pudo adjuntar el archivo.')),
              );
            }
          } finally {
            if (context.mounted) update(() => busy = false);
          }
        }

        return Dialog(
          backgroundColor: theme.ivorySurface,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          song == null ? 'Nueva canción' : 'Editar canción',
                          style: RochyTypography.cardSerifTitle(
                              theme.inkPrimary,
                              fontSize: 23),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        onPressed: busy ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.brandAccent.withValues(alpha: .09),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          PlaylistRecord(
                            size: 68,
                            accent: theme.brandAccent,
                            coverImageUrl: cover,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Portada de la canción',
                                    style: RochyTypography.sansTitle(
                                        theme.inkPrimary)),
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => pick(
                                          pickCover, (path) => cover = path),
                                  child: Text(cover.isEmpty
                                      ? 'Elegir portada'
                                      : 'Cambiar portada'),
                                ),
                              ],
                            ),
                          ),
                          if (cover.isNotEmpty)
                            IconButton(
                              tooltip: 'Quitar portada de la canción',
                              onPressed:
                                  busy ? null : () => update(() => cover = ''),
                              icon: const Icon(Icons.hide_image_outlined),
                            ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      initialValue: title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: field(
                          'Título de la canción', Icons.music_note_outlined),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? 'Escribe el nombre de la canción'
                          : null,
                      onChanged: (value) => title = value.trim(),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: artist,
                      textCapitalization: TextCapitalization.words,
                      decoration: field(
                          'Artista o grupo', Icons.person_outline_rounded),
                      onChanged: (value) => artist = value.trim(),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: busy
                              ? null
                              : () => pick(media.pickAndPersistAudio,
                                  (path) => source = path),
                          icon: Icon(source.isEmpty
                              ? Icons.audio_file_outlined
                              : Icons.check_circle_outline_rounded),
                          label: Text(source.isEmpty
                              ? 'Adjuntar audio'
                              : 'Cambiar audio'),
                        ),
                        if (source.isNotEmpty)
                          TextButton(
                            onPressed:
                                busy ? null : () => update(() => source = ''),
                            child: const Text('Quitar archivo'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: link,
                      keyboardType: TextInputType.url,
                      decoration: field('Enlace (opcional)', Icons.link_rounded,
                          hint: 'Spotify, YouTube o https://…'),
                      validator: (value) {
                        final url = (value ?? '').trim();
                        if (url.isEmpty) return null;
                        const invalid =
                            'Usa un enlace que empiece por https:// o http://';
                        return RochyAudioTrack(
                                        id: '',
                                        title: '',
                                        source: '',
                                        link: url)
                                    .externalLink ==
                                null
                            ? invalid
                            : null;
                      },
                      onChanged: (value) => link = value.trim(),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: note,
                      maxLines: 2,
                      decoration:
                          field('Nota (opcional)', Icons.edit_note_rounded),
                      onChanged: (value) => note = value.trim(),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilterChip(
                        avatar: Icon(
                            special ? Icons.favorite : Icons.favorite_border),
                        label: const Text('Canción especial'),
                        selected: special,
                        showCheckmark: false,
                        onSelected: (value) => update(() => special = value),
                      ),
                    ),
                    if (busy) const LinearProgressIndicator(),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () {
                              if (form.currentState?.validate() != true) return;
                              final sameSource = song?.source == source;
                              Navigator.pop(
                                context,
                                RochyAudioTrack(
                                  id: song?.id ??
                                      'song_${DateTime.now().microsecondsSinceEpoch}',
                                  title: title,
                                  artist: artist,
                                  link: link,
                                  note: note,
                                  source: source,
                                  coverImageUrl: cover,
                                  durationSeconds:
                                      sameSource ? song!.durationSeconds : 0,
                                  clipStartMs:
                                      sameSource ? song!.clipStartMs : 0,
                                  clipEndMs:
                                      sameSource ? song!.clipEndMs : null,
                                  isSpecial: special,
                                ),
                              );
                            },
                      child: const Text('Aplicar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

import 'package:flutter/material.dart';

import '../../models/bento_node.dart';
import '../../services/media_and_auth_service.dart';

Future<RochyAudioTrack?> showMusicSongEditor(
  BuildContext context,
  MediaAndAuthService media, {
  RochyAudioTrack? song,
}) {
  final form = GlobalKey<FormState>();
  var title = song?.title ?? '';
  var artist = song?.artist ?? '';
  var link = song?.link ?? '';
  var note = song?.note ?? '';
  var source = song?.source ?? '';
  var duration = song?.durationSeconds ?? 0;
  var attaching = false;
  var special = song?.isSpecial ?? false;
  return showDialog<RochyAudioTrack>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: Text(song == null ? 'Añadir canción' : 'Editar canción'),
        scrollable: true,
        content: SizedBox(
          width: 390,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  initialValue: title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration:
                      const InputDecoration(labelText: 'Título de la canción'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Escribe el nombre de la canción'
                      : null,
                  onChanged: (value) => title = value.trim(),
                ),
                TextFormField(
                  initialValue: artist,
                  textCapitalization: TextCapitalization.words,
                  decoration:
                      const InputDecoration(labelText: 'Artista o grupo'),
                  onChanged: (value) => artist = value.trim(),
                ),
                TextFormField(
                  initialValue: link,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Enlace (opcional)',
                    hintText: 'Spotify, YouTube o el enlace que prefieras',
                  ),
                  validator: (value) {
                    final url = (value ?? '').trim();
                    if (url.isEmpty) return null;
                    final track = RochyAudioTrack(
                        id: '', title: '', source: '', link: url);
                    return track.externalLink == null
                        ? 'Usa un enlace que empiece por https:// o http://'
                        : null;
                  },
                  onChanged: (value) => link = value.trim(),
                ),
                TextFormField(
                  initialValue: note,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Nota (opcional)'),
                  onChanged: (value) => note = value.trim(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Canción especial'),
                  value: special,
                  onChanged: (value) => update(() => special = value),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: attaching
                          ? null
                          : () async {
                              update(() => attaching = true);
                              try {
                                final path = await media.pickAndPersistAudio();
                                if (context.mounted &&
                                    path != null &&
                                    path.isNotEmpty) {
                                  update(() {
                                    source = path;
                                    duration = 0;
                                  });
                                }
                              } finally {
                                if (context.mounted) {
                                  update(() => attaching = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.audio_file_outlined),
                      label: Text(
                          source.isEmpty ? 'Adjuntar audio' : 'Cambiar audio'),
                    ),
                    if (source.isNotEmpty)
                      TextButton(
                          onPressed: attaching
                              ? null
                              : () => update(() {
                                    source = '';
                                    duration = 0;
                                  }),
                          child: const Text('Quitar archivo')),
                  ],
                ),
                if (attaching) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar')),
          FilledButton(
            onPressed: attaching
                ? null
                : () {
                    if (form.currentState?.validate() != true) return;
                    Navigator.of(context).pop(RochyAudioTrack(
                      id: song?.id ??
                          'song_${DateTime.now().microsecondsSinceEpoch}',
                      title: title,
                      artist: artist,
                      link: link,
                      note: note,
                      source: source,
                      durationSeconds: duration,
                      isSpecial: special,
                    ));
                  },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    ),
  );
}

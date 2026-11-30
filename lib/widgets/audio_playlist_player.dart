import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../services/rochy_protected_media.dart';
import '../theme/rochy_theme.dart';

final rochyPlaylistAudioPlayerProvider =
    Provider<AudioPlayer Function()>((ref) => AudioPlayer.new);
final rochyOpenSongLinkProvider = Provider<Future<bool> Function(Uri)>(
    (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

String formatAudioTime(Duration time) {
  final seconds = time.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

Future<void> showAudioPlaylistSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<RochyAudioTrack> tracks,
  required bool autoAdvance,
  required RochyThemeData theme,
  bool songList = false,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .72,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (subtitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                child: Text(subtitle),
              ),
            AudioPlaylistPlayer(
              tracks: tracks,
              theme: theme,
              autoAdvance: autoAdvance,
              songList: songList,
            ),
          ],
        ),
      ),
    );

class AudioPlaylistPlayer extends ConsumerStatefulWidget {
  const AudioPlaylistPlayer({
    super.key,
    required this.tracks,
    required this.theme,
    this.autoAdvance = false,
    this.enabled = true,
    this.onRename,
    this.onMove,
    this.onRemove,
    this.songList = false,
  });

  final List<RochyAudioTrack> tracks;
  final RochyThemeData theme;
  final bool autoAdvance;
  final bool enabled;
  final ValueChanged<RochyAudioTrack>? onRename;
  final ReorderCallback? onMove;
  final ValueChanged<int>? onRemove;
  final bool songList;

  @override
  ConsumerState<AudioPlaylistPlayer> createState() =>
      _AudioPlaylistPlayerState();
}

class _AudioPlaylistPlayerState extends ConsumerState<AudioPlaylistPlayer> {
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _subscription;
  ProtectedMediaPlayback? _playback;
  RochyAudioTrack? _selected;
  bool _loading = false;
  bool _finished = false;
  String? _error;

  int get _selectedIndex =>
      widget.tracks.indexWhere((track) => track.id == _selected?.id);

  int? _adjacentAudio(int index, int direction) {
    for (var i = index + direction;
        i >= 0 && i < widget.tracks.length;
        i += direction) {
      if (widget.tracks[i].source.isNotEmpty) return i;
    }
    return null;
  }

  Future<void> _openSongLink(Uri uri) async {
    try {
      if (await ref.read(rochyOpenSongLinkProvider)(uri)) return;
    } catch (_) {
      // The platform may not have an external browser available.
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el enlace.')));
    }
  }

  @override
  void didUpdateWidget(covariant AudioPlaylistPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = _selectedIndex;
    if (_selected != null &&
        (!widget.enabled ||
            index < 0 ||
            widget.tracks[index].source != _selected!.source)) {
      _selected = null;
      _loading = false;
      unawaited(_stop());
    }
  }

  Future<void> _stop() async {
    final playback = _playback;
    _playback = null;
    try {
      await _player?.stop();
    } catch (_) {
      // Playback may already have been stopped by the platform.
    } finally {
      playback?.release();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    final player = _player;
    final playback = _playback;
    if (player != null) {
      unawaited(player.dispose().whenComplete(() => playback?.release()));
    } else {
      playback?.release();
    }
    super.dispose();
  }

  void _showPlaybackError() {
    if (mounted) setState(() => _error = 'No se pudo reproducir este audio.');
  }

  void _play(AudioPlayer player) {
    unawaited(player.play().catchError((Object _) => _showPlaybackError()));
  }

  AudioPlayer _ensurePlayer() {
    if (_player != null) return _player!;
    final player = _player = ref.read(rochyPlaylistAudioPlayerProvider)();
    _subscription = player.playerStateStream.listen((state) {
      if (!mounted ||
          state.processingState != ProcessingState.completed ||
          _finished ||
          _selected == null) {
        return;
      }
      _finished = true;
      final next = _adjacentAudio(_selectedIndex, 1);
      if (widget.autoAdvance && next != null) {
        unawaited(_open(widget.tracks[next]));
      } else {
        unawaited(player.pause().catchError((Object _) {}));
        setState(() {});
      }
    });
    return player;
  }

  Future<void> _open(RochyAudioTrack track) async {
    if (!widget.enabled || _loading || track.source.isEmpty) return;
    setState(() {
      _selected = track;
      _error = null;
      _loading = true;
    });
    ref.read(bentoCanvasProvider.notifier).pauseAudio();
    try {
      final player = _ensurePlayer();
      await _stop();
      if (!mounted || _selected != track) return;
      var source = track.source;
      if (RochyProtectedMedia.isProtected(source)) {
        final playback = await ref
            .read(rochyProtectedMediaProvider)
            .playback(source, ref.read(bentoCanvasProvider).cloudConfig);
        if (!mounted || _selected != track) {
          playback.release();
          return;
        }
        _playback = playback;
        source = playback.url;
      }
      final uri = Uri.tryParse(source);
      if (uri != null &&
          ['https', 'http', 'data', 'blob'].contains(uri.scheme)) {
        await player.setUrl(source, headers: _playback?.headers);
      } else {
        await player
            .setFilePath(uri?.scheme == 'file' ? uri!.toFilePath() : source);
      }
      if (!mounted || _selected != track) return;
      _finished = false;
      _play(player);
    } catch (_) {
      await _stop();
      _showPlaybackError();
    } finally {
      if (mounted && _selected == track) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(RochyAudioTrack track) async {
    if (_loading) return;
    final player = _player;
    if (_selected?.id != track.id || player == null || _error != null) {
      await _open(track);
      return;
    }
    try {
      if (player.playing && !_finished) {
        await player.pause();
      } else {
        if (_finished) {
          await player.seek(Duration.zero);
          _finished = false;
        }
        if (mounted) _play(player);
      }
    } catch (_) {
      _showPlaybackError();
    }
  }

  void _seek(Duration position) {
    final player = _player;
    if (player == null) return;
    _finished = false;
    unawaited(
        player.seek(position).catchError((Object _) => _showPlaybackError()));
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: StreamBuilder<PlayerState>(
        stream: _player?.playerStateStream,
        initialData: _player?.playerState,
        builder: (context, snapshot) {
          final current = _selectedIndex;
          final playing = (snapshot.data?.playing ?? false) && !_finished;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_loading) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!,
                      style: TextStyle(color: widget.theme.terracotta)),
                ),
              if (current >= 0 && !_loading && _error == null)
                _transport(current),
              for (var i = 0; i < widget.tracks.length; i++)
                _trackRow(i, current == i, playing && current == i),
            ],
          );
        },
      ),
    );
  }

  Widget _transport(int index) {
    final player = _player!;
    final previous = _adjacentAudio(index, -1);
    final next = _adjacentAudio(index, 1);
    return StreamBuilder<Duration?>(
      stream: player.durationStream,
      builder: (context, duration) => StreamBuilder<Duration>(
        stream: player.positionStream,
        builder: (context, snapshot) {
          final total = duration.data ?? player.duration ?? Duration.zero;
          final current = snapshot.data ?? player.position;
          final max = total.inMilliseconds;
          final position = current.inMilliseconds.clamp(0, max);
          return Column(
            children: [
              Slider(
                value: position.toDouble(),
                max: max > 0 ? max.toDouble() : 1,
                onChanged: max > 0
                    ? (value) => _seek(Duration(milliseconds: value.round()))
                    : null,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Audio anterior',
                    onPressed: previous != null
                        ? () => _open(widget.tracks[previous])
                        : null,
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  Text(
                      '${formatAudioTime(current)} / ${formatAudioTime(total)}'),
                  IconButton(
                    tooltip: 'Audio siguiente',
                    onPressed:
                        next != null ? () => _open(widget.tracks[next]) : null,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _trackRow(int index, bool selected, bool playing) {
    final track = widget.tracks[index];
    final title = track.title.isEmpty ? 'Audio ${index + 1}' : track.title;
    final link = track.externalLink;
    final playable = track.source.isNotEmpty;
    final linkButton = link == null
        ? null
        : IconButton(
            tooltip: 'Abrir enlace de $title',
            onPressed: widget.enabled ? () => _openSongLink(link) : null,
            icon: const Icon(Icons.open_in_new_rounded),
          );
    final details = [
      if (track.artist.isNotEmpty) track.artist,
      if (track.note.isNotEmpty) track.note,
      if (!widget.songList && !playable) 'Archivo no disponible',
      if (playable && track.durationSeconds > 0)
        formatAudioTime(Duration(seconds: track.durationSeconds)),
    ].join(' · ');
    return ListTile(
      key: ValueKey(track.id),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      selected: selected,
      selectedTileColor: widget.theme.brandAccent.withValues(alpha: .10),
      leading: !playable && widget.songList
          ? linkButton ?? const Icon(Icons.music_note_outlined)
          : IconButton(
              tooltip: playing ? 'Pausar $title' : 'Escuchar $title',
              onPressed: !widget.enabled || _loading || track.source.isEmpty
                  ? null
                  : () => _toggle(track),
              icon: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
            ),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: details.isEmpty
          ? null
          : Text(details, maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: playable && linkButton != null || widget.onRename != null
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              if (playable && linkButton != null) linkButton,
              if (widget.onRename != null)
                PopupMenuButton<String>(
                  tooltip: 'Opciones de $title',
                  enabled: widget.enabled && !_loading,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                        value: 'rename',
                        child: Text(
                            widget.songList ? 'Editar canción' : 'Renombrar')),
                    if (index > 0)
                      const PopupMenuItem(value: 'up', child: Text('Subir')),
                    if (index < widget.tracks.length - 1)
                      const PopupMenuItem(value: 'down', child: Text('Bajar')),
                    const PopupMenuItem(
                        value: 'remove', child: Text('Quitar de la lista')),
                  ],
                  onSelected: (action) {
                    switch (action) {
                      case 'rename':
                        widget.onRename?.call(track);
                      case 'up':
                        widget.onMove?.call(index, index - 1);
                      case 'down':
                        widget.onMove?.call(index, index + 1);
                      case 'remove':
                        widget.onRemove?.call(index);
                    }
                  },
                ),
            ])
          : null,
    );
  }
}

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../services/rochy_protected_media.dart';
import '../theme/rochy_theme.dart';
import 'playlist_record.dart';
import 'waveform_painter.dart';

final rochyPlaylistAudioPlayerProvider =
    Provider<AudioPlayer Function()>((ref) => AudioPlayer.new);
final rochyOpenSongLinkProvider = Provider<Future<bool> Function(Uri)>(
    (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

enum _PlaylistRepeat { off, list, song }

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
  String coverImageUrl = '',
  int initialSongIndex = 0,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * (songList ? .84 : .72),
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
              recordCover: songList ? coverImageUrl : null,
              initialSongIndex: initialSongIndex,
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
    this.onTrim,
    this.songList = false,
    this.recordCover,
    this.initialSongIndex = 0,
    this.latestTakeId,
  });

  final List<RochyAudioTrack> tracks;
  final RochyThemeData theme;
  final bool autoAdvance;
  final bool enabled;
  final ValueChanged<RochyAudioTrack>? onRename;
  final ReorderCallback? onMove;
  final ValueChanged<int>? onRemove;
  final ValueChanged<RochyAudioTrack>? onTrim;
  final bool songList;
  final String? recordCover;
  final int initialSongIndex;
  final String? latestTakeId;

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
  double _speed = 1;
  bool _shuffle = false;
  final _playedSongs = <String>{};
  _PlaylistRepeat _repeat = _PlaylistRepeat.off;
  String? _resumeKey;
  bool _sourceReady = false;
  late int _previewIndex = widget.initialSongIndex;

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

  int? _nextAudio() {
    if (!_shuffle) {
      return _adjacentAudio(_selectedIndex, 1) ??
          (_repeat == _PlaylistRepeat.list ? _adjacentAudio(-1, 1) : null);
    }
    final playable = [
      for (var i = 0; i < widget.tracks.length; i++)
        if (widget.tracks[i].source.isNotEmpty && i != _selectedIndex) i,
    ];
    var remaining = playable
        .where((index) => !_playedSongs.contains(widget.tracks[index].id))
        .toList();
    if (remaining.isEmpty && _repeat == _PlaylistRepeat.list) {
      _playedSongs.clear();
      if (playable.isEmpty) return _adjacentAudio(-1, 1);
      remaining = playable;
    }
    return remaining.isEmpty
        ? null
        : remaining[Random().nextInt(remaining.length)];
  }

  void _rememberPosition() {
    final key = _resumeKey;
    final player = _player;
    if (!_sourceReady || key == null || player == null) return;
    final value = player.position.inMilliseconds;
    unawaited(SharedPreferences.getInstance().then((prefs) async {
      if (_finished || value < 1000) {
        await prefs.remove(key);
      } else {
        await prefs.setInt(key, value);
      }
    }).catchError((Object _) {}));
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
            widget.tracks[index].source != _selected!.source ||
            widget.tracks[index].clipStartMs != _selected!.clipStartMs ||
            widget.tracks[index].clipEndMs != _selected!.clipEndMs)) {
      _rememberPosition();
      _selected = null;
      _sourceReady = false;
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
    _rememberPosition();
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
      _rememberPosition();
      if (_repeat == _PlaylistRepeat.song) {
        unawaited(player.seek(Duration.zero).then((_) {
          if (!mounted) return;
          _finished = false;
          _play(player);
          setState(() {});
        }).catchError((Object _) => _showPlaybackError()));
        return;
      }
      final next = _nextAudio();
      if ((widget.autoAdvance || _repeat == _PlaylistRepeat.list || _shuffle) &&
          next != null) {
        unawaited(_open(widget.tracks[next]));
      } else {
        unawaited(player.pause().catchError((Object _) {}));
        setState(() {});
      }
    });
    return player;
  }

  Future<void> _open(RochyAudioTrack track, {bool forTrim = false}) async {
    if (!widget.enabled || _loading || track.source.isEmpty) return;
    _rememberPosition();
    _sourceReady = false;
    _resumeKey = widget.songList || forTrim
        ? null
        : 'us_audio_position:${ref.read(bentoCanvasProvider).viewerAuthor}:${track.id}:${track.clipStartMs}:${track.clipEndMs}';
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
      final Duration? duration;
      if (uri != null &&
          ['https', 'http', 'data', 'blob'].contains(uri.scheme)) {
        duration = await player.setUrl(source, headers: _playback?.headers);
      } else {
        duration = await player
            .setFilePath(uri?.scheme == 'file' ? uri!.toFilePath() : source);
      }
      if (!mounted || _selected != track) return;
      if (!forTrim &&
          duration != null &&
          (track.clipStartMs > 0 || track.clipEndMs != null)) {
        final end = (track.clipEndMs ?? duration.inMilliseconds)
            .clamp(0, duration.inMilliseconds);
        if (end > track.clipStartMs) {
          await player.setClip(
            start: Duration(milliseconds: track.clipStartMs),
            end: Duration(milliseconds: end),
          );
        }
      }
      final resumeKey = _resumeKey;
      if (resumeKey != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final position = prefs.getInt(resumeKey) ?? 0;
          if (mounted &&
              _selected == track &&
              position > 0 &&
              position < (player.duration?.inMilliseconds ?? 0)) {
            await player.seek(Duration(milliseconds: position));
          }
        } catch (_) {}
      }
      if (!mounted || _selected != track) return;
      _finished = false;
      _sourceReady = true;
      if (!forTrim) {
        _playedSongs.add(track.id);
        _play(player);
      }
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
        _rememberPosition();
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

  Future<void> _editClip(RochyAudioTrack track) async {
    await _open(track, forTrim: true);
    if (!mounted || _selected != track || !_sourceReady) return;
    final total = _player?.duration?.inMilliseconds ?? 0;
    if (total < 500) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('No se pudo leer la duración del audio.')));
      return;
    }
    var start = track.clipStartMs.clamp(0, total - 1);
    var end = (track.clipEndMs ?? total).clamp(start + 1, total);
    final updated = await showDialog<RochyAudioTrack>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Recortar audio'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${formatAudioTime(Duration(milliseconds: start))} – '
                '${formatAudioTime(Duration(milliseconds: end))}'),
            RangeSlider(
              max: total.toDouble(),
              values: RangeValues(start.toDouble(), end.toDouble()),
              onChanged: (range) => update(() {
                start = range.start.round().clamp(0, total - 1);
                end = range.end.round().clamp(start + 1, total);
              }),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () =>
                    Navigator.pop(context, track.copyWith(clearClip: true)),
                child: const Text('Restaurar')),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: () => Navigator.pop(
                  context,
                  track.copyWith(
                      clearClip: start == 0 && end == total,
                      clipStartMs: start,
                      clipEndMs: end)),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    await _stop();
    if (!mounted) return;
    setState(() {
      _selected = null;
      _sourceReady = false;
    });
    if (updated != null) widget.onTrim?.call(updated);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: StreamBuilder<PlayerState>(
        stream: _player?.playerStateStream,
        initialData: _player?.playerState,
        builder: (context, _) {
          final current = _selectedIndex;
          final playing = (_player?.playing ?? false) && !_finished;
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
              if (widget.recordCover != null && widget.tracks.isNotEmpty)
                _recordStage(current, playing),
              if (widget.songList &&
                  widget.tracks.any((track) => track.source.isNotEmpty))
                Wrap(spacing: 8, children: [
                  FilterChip(
                    avatar: const Icon(Icons.shuffle, size: 17),
                    label: const Text('Aleatorio'),
                    selected: _shuffle,
                    onSelected: (value) => setState(() {
                      _shuffle = value;
                      _playedSongs.clear();
                      if (_selected != null) _playedSongs.add(_selected!.id);
                    }),
                  ),
                  PopupMenuButton<_PlaylistRepeat>(
                    tooltip: 'Repetición',
                    initialValue: _repeat,
                    onSelected: (value) => setState(() => _repeat = value),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: _PlaylistRepeat.off,
                          child: Text('Sin repetir')),
                      PopupMenuItem(
                          value: _PlaylistRepeat.list,
                          child: Text('Repetir lista')),
                      PopupMenuItem(
                          value: _PlaylistRepeat.song,
                          child: Text('Repetir canción')),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                          _repeat == _PlaylistRepeat.song
                              ? Icons.repeat_one
                              : Icons.repeat,
                          color: _repeat == _PlaylistRepeat.off
                              ? widget.theme.inkSecondary
                              : widget.theme.brandAccent),
                    ),
                  ),
                ]),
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

  Widget _recordStage(int current, bool playing) {
    final active = current >= 0;
    final index =
        active ? current : _previewIndex.clamp(0, widget.tracks.length - 1);
    final track = widget.tracks[index];
    final cover =
        track.coverImageUrl.isEmpty ? widget.recordCover! : track.coverImageUrl;
    final title = track.title.isEmpty ? 'Canción ${index + 1}' : track.title;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420);
    return Container(
      margin: const EdgeInsets.only(bottom: 12, top: 8),
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 14),
      decoration: BoxDecoration(
        color: widget.theme.brandAccent.withValues(alpha: .09),
        border: Border.all(color: widget.theme.borderTint),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            if (!active)
              IconButton(
                tooltip: 'Ver canción anterior',
                onPressed: widget.tracks.length < 2
                    ? null
                    : () => setState(() =>
                        _previewIndex = (index - 1) % widget.tracks.length),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            AnimatedSwitcher(
              duration: duration,
              transitionBuilder: playlistTrackTransition,
              child: PlaylistRecord(
                key: ValueKey((track.id, cover)),
                size: 122,
                accent: widget.theme.brandAccent,
                coverImageUrl: cover,
                spinning: active && playing && !_loading,
              ),
            ),
            if (!active)
              IconButton(
                tooltip: 'Ver canción siguiente',
                onPressed: widget.tracks.length < 2
                    ? null
                    : () => setState(() =>
                        _previewIndex = (index + 1) % widget.tracks.length),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: duration,
          transitionBuilder: playlistTrackTransition,
          child: Column(key: ValueKey(track.id), children: [
            Text(title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RochyTypography.cardSerifTitle(widget.theme.inkPrimary,
                    fontSize: 21)),
            if (track.artist.isNotEmpty)
              Text(track.artist,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
          ]),
        ),
        if (track.source.isNotEmpty)
          IconButton.filled(
            tooltip:
                active && playing ? 'Pausar canción' : 'Reproducir canción',
            onPressed:
                widget.enabled && !_loading ? () => _toggle(track) : null,
            icon: Icon(active && playing
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded),
          ),
      ]),
    );
  }

  Widget _transport(int index) {
    final player = _player!;
    final track = widget.tracks[index];
    final previous = _adjacentAudio(index, -1);
    final canGoNext = _adjacentAudio(index, 1) != null ||
        _repeat == _PlaylistRepeat.list ||
        (_shuffle && _adjacentAudio(index, -1) != null);
    final controls = StreamBuilder<Duration?>(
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
              if (track.waveformSamples.isNotEmpty && max > 0)
                _WaveformSeekBar(
                  key: ValueKey((track.id, track.clipStartMs, track.clipEndMs)),
                  samples: _visibleWaveform(track),
                  position: position,
                  duration: max,
                  theme: widget.theme,
                  onSeek: _seek,
                )
              else
                Slider(
                  value: position.toDouble(),
                  max: max > 0 ? max.toDouble() : 1,
                  onChanged: max > 0
                      ? (value) => _seek(Duration(milliseconds: value.round()))
                      : null,
                ),
              Text('${formatAudioTime(current)} / ${formatAudioTime(total)}',
                  style: RochyTypography.metadata(widget.theme.inkSecondary)),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Audio anterior',
                    onPressed: previous != null
                        ? () => _open(widget.tracks[previous])
                        : null,
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  if (!widget.songList)
                    IconButton(
                      tooltip: 'Retroceder 10 segundos',
                      icon: const Icon(Icons.replay_10),
                      onPressed: max <= 0
                          ? null
                          : () => _seek(Duration(
                              milliseconds: (position - 10000).clamp(0, max))),
                    ),
                  if (!widget.songList)
                    IconButton.filledTonal(
                      tooltip: player.playing && !_finished
                          ? 'Pausar reproducción'
                          : 'Continuar reproducción',
                      onPressed: () => _toggle(track),
                      icon: Icon(player.playing && !_finished
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                    ),
                  if (!widget.songList)
                    IconButton(
                      tooltip: 'Adelantar 10 segundos',
                      icon: const Icon(Icons.forward_10),
                      onPressed: max <= 0
                          ? null
                          : () => _seek(Duration(
                              milliseconds: (position + 10000).clamp(0, max))),
                    ),
                  IconButton(
                    tooltip: 'Audio siguiente',
                    onPressed: canGoNext
                        ? () {
                            final next = _nextAudio();
                            if (next != null) _open(widget.tracks[next]);
                          }
                        : null,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              ),
              if (!widget.songList)
                PopupMenuButton<double>(
                  tooltip: 'Velocidad de reproducción',
                  initialValue: _speed,
                  onSelected: (speed) async {
                    try {
                      await player.setSpeed(speed);
                      if (mounted) setState(() => _speed = speed);
                    } catch (_) {
                      _showPlaybackError();
                    }
                  },
                  itemBuilder: (_) => [
                    for (final speed in [.75, 1.0, 1.25, 1.5, 2.0])
                      PopupMenuItem(value: speed, child: Text('$speed×')),
                  ],
                  child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text('$_speed×')),
                ),
            ],
          );
        },
      ),
    );
    if (widget.songList) return controls;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: widget.theme.brandAccent.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: controls,
    );
  }

  List<double> _visibleWaveform(RochyAudioTrack track) {
    final samples = track.waveformSamples;
    final originalMs = max(track.durationSeconds * 1000, track.clipEndMs ?? 0);
    if (originalMs <= 0 ||
        (track.clipStartMs == 0 && track.clipEndMs == null)) {
      return samples;
    }
    final start = (track.clipStartMs * samples.length / originalMs)
        .floor()
        .clamp(0, samples.length - 1);
    final end = ((track.clipEndMs ?? originalMs) * samples.length / originalMs)
        .ceil()
        .clamp(start + 1, samples.length);
    return samples.sublist(start, end);
  }

  Widget _trackRow(int index, bool selected, bool playing) {
    final track = widget.tracks[index];
    final title = track.title.isEmpty ? 'Audio ${index + 1}' : track.title;
    final link = track.externalLink;
    final playable = track.source.isNotEmpty;
    final latestTake = track.id == widget.latestTakeId;
    final linkButton = link == null
        ? null
        : IconButton(
            tooltip: 'Abrir enlace de $title',
            onPressed: widget.enabled ? () => _openSongLink(link) : null,
            icon: const Icon(Icons.open_in_new_rounded),
          );
    final details = [
      if (latestTake) 'Última toma',
      if (track.artist.isNotEmpty) track.artist,
      if (track.note.isNotEmpty) track.note,
      if (track.isSpecial && widget.songList) 'Canción especial',
      if (track.clipStartMs > 0 || track.clipEndMs != null) 'Recortado',
      if (!widget.songList && !playable) 'Archivo no disponible',
      if (playable && track.durationSeconds > 0)
        formatAudioTime(Duration(seconds: track.durationSeconds)),
    ].join(' · ');
    return ListTile(
      key: ValueKey(track.id),
      contentPadding: EdgeInsets.symmetric(horizontal: widget.songList ? 8 : 4),
      shape: widget.songList || latestTake
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))
          : null,
      tileColor: widget.songList || latestTake
          ? widget.theme.brandAccent.withValues(alpha: .045)
          : null,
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
                    if (playable && widget.onTrim != null)
                      const PopupMenuItem(
                          value: 'trim', child: Text('Recortar audio')),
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
                      case 'trim':
                        unawaited(_editClip(track));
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

class _WaveformSeekBar extends StatefulWidget {
  const _WaveformSeekBar({
    super.key,
    required this.samples,
    required this.position,
    required this.duration,
    required this.theme,
    required this.onSeek,
  });

  final List<double> samples;
  final int position;
  final int duration;
  final RochyThemeData theme;
  final ValueChanged<Duration> onSeek;

  @override
  State<_WaveformSeekBar> createState() => _WaveformSeekBarState();
}

class _WaveformSeekBarState extends State<_WaveformSeekBar> {
  double? _dragPosition;

  @override
  Widget build(BuildContext context) {
    final value = (_dragPosition ?? widget.position.toDouble())
        .clamp(0.0, widget.duration.toDouble());
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            left: 14,
            right: 14,
            top: 6,
            bottom: 6,
            child: IgnorePointer(
              child: CustomPaint(
                painter: WaveformPainter(
                  samples: widget.samples,
                  progress: value / widget.duration,
                  isPlaying: false,
                  phase: 0,
                  activeColor: widget.theme.brandAccent,
                  inactiveColor:
                      widget.theme.inkSecondary.withValues(alpha: .42),
                ),
              ),
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              secondaryActiveTrackColor: Colors.transparent,
              thumbColor: widget.theme.brandAccent,
            ),
            child: Slider(
              value: value,
              max: widget.duration.toDouble(),
              semanticFormatterCallback: (value) =>
                  'Posición ${formatAudioTime(Duration(milliseconds: value.round()))}',
              onChangeStart: (value) => setState(() => _dragPosition = value),
              onChanged: (value) {
                if (_dragPosition != null) {
                  setState(() => _dragPosition = value);
                } else {
                  widget.onSeek(Duration(milliseconds: value.round()));
                }
              },
              onChangeEnd: (value) {
                setState(() => _dragPosition = null);
                widget.onSeek(Duration(milliseconds: value.round()));
              },
            ),
          ),
        ],
      ),
    );
  }
}

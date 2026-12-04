import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rochy/models/bento_node.dart';
import 'package:rochy/providers/bento_canvas_provider.dart';
import 'package:rochy/services/media_and_auth_service.dart';
import 'package:rochy/services/rochy_cloud_sync_service.dart';
import 'package:rochy/theme/rochy_theme.dart';
import 'package:rochy/widgets/audio_playlist_player.dart';
import 'package:rochy/widgets/cards/bento_card_shell.dart';
import 'package:rochy/widgets/cards/music_playlist_card_widget.dart';
import 'package:rochy/widgets/editors/node_editor_sheet.dart';
import 'package:rochy/widgets/playlist_record.dart';
import 'package:rochy/widgets/waveform_painter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder extends MediaAndAuthService {
  var count = 0;

  @override
  Future<bool> startVoiceRecording() async => true;

  @override
  Future<double?> readVoiceRecordingLevel() async => .62;

  @override
  Future<String?> stopVoiceRecording() async => 'voice_${++count}.m4a';

  @override
  Future<String?> pickAndPersistAudio() async => 'imported.ogg';

  @override
  Future<bool> setVoiceRecordingPaused(bool paused) async => true;
}

class _Player implements AudioPlayer {
  final states = StreamController<PlayerState>.broadcast();
  var _playing = false;
  final opened = <String>[];
  Duration? lastSeek;

  @override
  PlayerState get playerState => PlayerState(_playing, ProcessingState.ready);

  @override
  Stream<PlayerState> get playerStateStream => states.stream;

  @override
  Duration? get duration => const Duration(seconds: 12);

  @override
  Duration get position => Duration.zero;

  @override
  Stream<Duration?> get durationStream => Stream.value(duration);

  @override
  Stream<Duration> get positionStream => Stream.value(position);

  @override
  bool get playing => _playing;

  @override
  Future<Duration?> setFilePath(String path,
      {Duration? initialPosition, bool preload = true, dynamic tag}) async {
    opened.add(path);
    return duration;
  }

  @override
  Future<void> play() async {
    _playing = true;
    states.add(playerState);
  }

  @override
  Future<void> pause() async {
    _playing = false;
    states.add(playerState);
  }

  @override
  Future<void> stop() => pause();

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    lastSeek = position;
  }

  @override
  Future<void> dispose() => states.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'several takes stay in the editor, play before saving and persist',
      (tester) async {
    tester.view.physicalSize = const Size(470, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final recorder = _Recorder();
    final player = _Player();
    final container = ProviderContainer(overrides: [
      mediaAndAuthServiceProvider.overrideWithValue(recorder),
      rochyPlaylistAudioPlayerProvider.overrideWithValue(() => player),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Audios', subtitle: '', startBlank: true);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
              builder: (context, ref, _) => TextButton(
                    onPressed: () => showNodeEditorSheet(context, ref,
                        type: BentoNodeType.audioNote),
                    child: const Text('Nuevo audio'),
                  )),
        ),
      ),
    ));
    await tester.tap(find.text('Nuevo audio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grabar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(
      find.byWidgetPredicate((widget) =>
          widget is CustomPaint &&
          widget.painter is WaveformPainter &&
          (widget.painter! as WaveformPainter).samples.contains(.62)),
      findsOneWidget,
    );
    await tester.tap(find.text('Detener'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Escuchar Grabación 1'));
    await tester.pumpAndSettle();
    expect(player.opened, ['voice_1.m4a']);
    expect(find.text('0:00 / 0:12'), findsOneWidget);
    final scrubber = tester.widget<Slider>(find.byType(Slider));
    scrubber.onChangeStart!(0);
    scrubber.onChanged!(5000);
    expect(player.lastSeek, isNull);
    scrubber.onChangeEnd!(5000);
    expect(player.lastSeek, const Duration(seconds: 5));

    await tester.tap(find.text('Grabar otro audio'));
    await tester.pump();
    expect(find.text('Grabación 1'), findsOneWidget);
    expect(player.playing, isFalse);
    await tester.tap(find.text('Pausar grabación'));
    await tester.pump();
    expect(find.text('Reanudar grabación'), findsOneWidget);
    await tester.tap(find.text('Reanudar grabación'));
    await tester.pump();
    await tester.tap(find.text('Detener'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar archivo'));
    await tester.pumpAndSettle();
    expect(find.text('Lista de audios · 3'), findsOneWidget);
    await tester.tap(find.byTooltip('Opciones de Grabación 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Opciones de Grabación 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recortar audio'));
    await tester.pumpAndSettle();
    tester
        .widget<RangeSlider>(find.byType(RangeSlider))
        .onChanged!(const RangeValues(1000, 8000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();

    final saved = container.read(bentoCanvasProvider).nodes.single.payload
        as AudioNotePayload;
    final recovered = AudioNotePayload.fromJson(saved.toJson());
    expect(recovered.tracks.map((track) => track.source),
        ['voice_2.m4a', 'voice_1.m4a', 'imported.ogg']);
    expect(recovered.localAudioPath, 'voice_2.m4a');
    expect(recovered.tracks.first.clipStartMs, 1000);
    expect(recovered.tracks.first.clipEndMs, 8000);
    expect(recovered.tracks[1].waveformSamples, contains(.62));
    expect(recovered.tracks.last.waveformSamples, isEmpty);
  });

  testWidgets('the playlist advances at the end of a track', (tester) async {
    tester.view.physicalSize = const Size(480, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final player = _Player();
    final container = ProviderContainer(overrides: [
      rochyPlaylistAudioPlayerProvider.overrideWithValue(() => player),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
          home: Scaffold(
              body: AudioPlaylistPlayer(
        tracks: [
          RochyAudioTrack(id: 'a', title: 'Primera', source: 'first.m4a'),
          RochyAudioTrack(
              id: 'link',
              title: 'Solo enlace',
              source: '',
              link: 'https://music.example/song'),
          RochyAudioTrack(id: 'b', title: 'Segunda', source: 'second.ogg'),
        ],
        theme: RochyThemes.arenaCalida,
        autoAdvance: true,
        songList: true,
        recordCover: '',
      ))),
    ));
    await tester.tap(find.byTooltip('Escuchar Primera'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(player.opened, ['first.m4a']);
    expect(tester.widget<PlaylistRecord>(find.byType(PlaylistRecord)).spinning,
        isTrue);
    player.states.add(PlayerState(true, ProcessingState.completed));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(player.opened, ['first.m4a', 'second.ogg']);
    expect(find.byTooltip('Pausar Segunda'), findsOneWidget);
    await tester.tap(find.byTooltip('Repetición'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.text('Repetir lista'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    player.states.add(PlayerState(true, ProcessingState.completed));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(player.opened, ['first.m4a', 'second.ogg', 'first.m4a']);
  });

  testWidgets('the card cycles through the artwork of link-only songs',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    const payload = MusicPlaylistPayload(
      title: 'En el carro',
      tracks: [
        RochyAudioTrack(id: 'a', title: 'Primera', source: ''),
        RochyAudioTrack(
          id: 'b',
          title: 'Segunda',
          source: '',
          link: 'https://music.example/song',
          coverImageUrl: 'assets/icon/us_wave.png',
        ),
      ],
    );
    final node = BentoNode(
      id: 'playlist',
      type: BentoNodeType.musicPlaylist,
      colSpan: 1,
      rowSpan: 1,
      colorTheme: BentoColorTheme.ivory,
      linkedNodeIds: const [],
      tags: const [],
      payload: payload,
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Center(
          child: SizedBox(
            width: 136,
            height: 88,
            child: MusicPlaylistCardWidget(
              node: node,
              payload: payload,
              theme: RochyThemes.arenaCalida,
              relationHighlight: BentoRelationHighlight.normal,
              showPaperGrain: false,
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Primera'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Segunda'), findsOneWidget);
    expect(find.text('Primera'), findsNothing);
    expect(
        tester
            .widget<PlaylistRecord>(find.byType(PlaylistRecord))
            .coverImageUrl,
        payload.tracks.last.coverImageUrl);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Primera'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a favorite song with only a link saves and opens from its card',
      (tester) async {
    tester.view.physicalSize = const Size(470, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const url = 'https://music.example/mi-cancion';
    final opened = <Uri>[];
    final container = ProviderContainer(overrides: [
      rochyOpenSongLinkProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Canciones', subtitle: '', startBlank: true);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(builder: (context, ref, _) {
            final node = ref.watch(bentoCanvasProvider).nodes.firstOrNull;
            return Column(children: [
              TextButton(
                onPressed: () => showNodeEditorSheet(context, ref,
                    type: BentoNodeType.musicPlaylist),
                child: const Text('Nueva playlist'),
              ),
              if (node != null)
                SizedBox(
                  width: 270,
                  height: 165,
                  child: MusicPlaylistCardWidget(
                    node: node,
                    payload: node.payload as MusicPlaylistPayload,
                    theme: RochyThemes.arenaCalida,
                    relationHighlight: BentoRelationHighlight.normal,
                    showPaperGrain: false,
                  ),
                ),
            ]);
          }),
        ),
      ),
    ));
    Finder field(String label) => find.byWidgetPredicate((widget) =>
        widget is TextField &&
        (widget.decoration?.labelText == label ||
            widget.decoration?.hintText == label));
    await tester.tap(find.text('Nueva playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(
        field('Ej. Música que le gusta'), 'Música que le gusta');
    await tester.tap(find.text('Añadir canción'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Título de la canción'), 'Nuestra canción');
    await tester.enterText(field('Artista o grupo'), 'El grupo');
    await tester.enterText(field('Enlace (opcional)'), 'javascript:alert(1)');
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(find.text('Usa un enlace que empiece por https:// o http://'),
        findsOneWidget);
    await tester.enterText(field('Enlace (opcional)'), url);
    await tester.enterText(
        field('Nota (opcional)'), 'La pone en todos los viajes');
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    final saved = container.read(bentoCanvasProvider).nodes.single.payload
        as MusicPlaylistPayload;
    final song = MusicPlaylistPayload.fromJson(saved.toJson()).tracks.single;
    expect(song.artist, 'El grupo');
    expect(song.note, 'La pone en todos los viajes');
    expect(song.source, isEmpty);
    expect(song.link, url);
    expect(
        QuotePayload.fromJson(saved.toJson()).quoteText, 'Música que le gusta');
    await tester.tap(find.byType(MusicPlaylistCardWidget));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Abrir enlace de Nuestra canción'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(url)]);
  });

  test('old notes still expose their recording and sync rewrites every track',
      () async {
    const legacy = AudioNotePayload(
      title: 'Una voz',
      subtitle: '',
      coverImageUrl: '',
      durationSeconds: 8,
      waveformSamples: [],
      localAudioPath: 'old.m4a',
    );
    expect(
        AudioNotePayload.fromJson(legacy.toJson())
            .effectiveTracks
            .single
            .source,
        'old.m4a');
    final playlist = legacy.copyWith(tracks: [
      const RochyAudioTrack(id: 'first', title: 'Primera', source: 'a.m4a'),
      const RochyAudioTrack(id: 'second', title: 'Segunda', source: 'b.ogg'),
    ]);
    final book = RochyNotebook(
      entity: LocalBentoRepository().loadEntity(),
      nodes: [
        BentoNode(
            id: 'audio',
            type: BentoNodeType.audioNote,
            colSpan: 1,
            rowSpan: 2,
            colorTheme: BentoColorTheme.ivory,
            linkedNodeIds: const [],
            tags: const [],
            payload: playlist,
            createdAt: DateTime(2026)),
      ],
    );
    final result = await RochyCloudSyncService().rewriteNotebookMedia(
        book, (source) async => source.isEmpty ? '' : 'synced/$source');
    final audio = result.nodes.single.payload as AudioNotePayload;
    expect(audio.tracks.map((track) => track.source),
        ['synced/a.m4a', 'synced/b.ogg']);
    expect(audio.localAudioPath, 'synced/a.m4a');

    const music = MusicPlaylistPayload(
      title: 'Favoritas',
      coverImageUrl: 'playlist.jpg',
      tracks: [
        RochyAudioTrack(
          id: 'link',
          title: 'Solo enlace',
          source: '',
          link: 'https://music.example/song',
          coverImageUrl: 'song.jpg',
        ),
      ],
    );
    final roundTrip = MusicPlaylistPayload.fromJson(music.toJson());
    final syncedMusic = await RochyCloudSyncService().rewriteNotebookMedia(
      book.copyWith(nodes: [
        book.nodes.single
            .copyWith(type: BentoNodeType.musicPlaylist, payload: roundTrip),
      ]),
      (source) async => source.isEmpty ? '' : 'synced/$source',
    );
    final savedMusic = syncedMusic.nodes.single.payload as MusicPlaylistPayload;
    expect(savedMusic.coverImageUrl, 'synced/playlist.jpg');
    expect(savedMusic.tracks.single.coverImageUrl, 'synced/song.jpg');
    expect(savedMusic.tracks.single.source, isEmpty);
    expect(savedMusic.tracks.single.link, music.tracks.single.link);
  });
}

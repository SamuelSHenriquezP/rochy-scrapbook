import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:rochy/models/bento_node.dart';
import 'package:rochy/providers/bento_canvas_provider.dart';
import 'package:rochy/services/media_and_auth_service.dart';
import 'package:rochy/theme/rochy_theme.dart';
import 'package:rochy/widgets/cards/bento_card_shell.dart';
import 'package:rochy/widgets/cards/keepsake_card_widget.dart';
import 'package:rochy/widgets/cards/photo_strip_card_widget.dart';
import 'package:rochy/widgets/editors/keepsake_entries_editor.dart';
import 'package:rochy/widgets/editors/node_editor_sheet.dart';
import 'package:rochy/widgets/rochy_color_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rochy/services/rochy_cloud_sync_service.dart';
import 'fixtures/bento_samples.dart';

class _GalleryMedia extends MediaAndAuthService {
  _GalleryMedia(this.photos);

  final List<String> photos;
  int? requestedLimit;

  @override
  Future<List<String>> pickAndPersistImages({required int limit}) async {
    requestedLimit = limit;
    return photos;
  }
}

List<BentoNode> sampleKeepsakes() {
  final date = DateTime(2026, 11, 19);
  final base = BentoNode(
      id: 'passport',
      type: BentoNodeType.travelPassport,
      colSpan: 2,
      rowSpan: 3,
      colorTheme: BentoColorTheme.ivory,
      linkedNodeIds: const [],
      tags: const ['juntos'],
      createdAt: date,
      payload: TravelPassportPayload(title: 'Nuestro pasaporte', stamps: [
        PassportStamp(place: 'Getsemaní', visitedAt: date, iconKey: 'city'),
        PassportStamp(
            place: 'Barú', visitedAt: DateTime(2026, 10, 12), iconKey: 'beach'),
        PassportStamp(
            place: 'Café de la esquina',
            visitedAt: DateTime(2026, 9, 24),
            iconKey: 'coffee'),
      ]));
  return [
    base,
    base.copyWith(
        id: 'chat',
        type: BentoNodeType.savedChat,
        payload: const SavedChatPayload(title: 'Ese día nos reímos', messages: [
          SavedChatMessage(
              sender: 'Rochy', text: '¿Ya comiste?', timeLabel: '19:02'),
          SavedChatMessage(
              sender: 'Samuel',
              text: 'Sí, pero contigo cabe otro café.',
              timeLabel: '19:03',
              isRight: true),
          SavedChatMessage(
              sender: 'Rochy',
              text: 'Jajaja, nos vemos en la esquina.',
              timeLabel: '19:04'),
          SavedChatMessage(
              sender: 'Samuel',
              text: 'Llevo las ganas de verte.',
              timeLabel: '19:04',
              isRight: true),
        ])),
    base.copyWith(
        id: 'ticket',
        type: BentoNodeType.vintageTicket,
        colorTheme: BentoColorTheme.sand,
        payload: VintageTicketPayload(
            title: 'La película era la excusa',
            date: date,
            code: 'NOSOTROS-001',
            rating: 5,
            kind: 'cinema',
            note: 'Lo mejor fue caminar de regreso sin mirar la hora.')),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('new payloads round-trip every field without changing existing modules',
      () {
    final nodes = [...sampleAllCardTypes(), ...sampleKeepsakes()];
    for (final node in nodes) {
      final serialized =
          jsonDecode(jsonEncode(node.toJson())) as Map<String, dynamic>;
      final restored = BentoNode.fromJson(serialized);
      expect(restored.toJson(), node.toJson(), reason: node.type.name);
      expect(restored.displayTitle, node.displayTitle);
    }
    expect(BentoNodeType.fromWire('planTicket'), BentoNodeType.planTicket);
    expect(
        BentoNodeType.fromWire('vintageTicket'), BentoNodeType.vintageTicket);
    expect(BentoNodeType.values, hasLength(26));
  });

  testWidgets('gallery layout, order and framing save together',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Prueba', subtitle: '', startBlank: true);
    const jpg =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/gc8AAAAASUVORK5CYII=';
    final sources = List.generate(8, (i) => '$jpg#${i + 1}');
    final sample = sampleKeepsakes().first.copyWith(
        type: BentoNodeType.photoStrip,
        payload: PhotoStripPayload(
            title: 'Galería', imageUrls: sources.take(7).toList()));
    notifier.addNode(sample);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            home: Scaffold(
                body: Consumer(
                    builder: (context, ref, _) => TextButton(
                        onPressed: () => showNodeEditorSheet(context, ref,
                            type: sample.type, existingNode: sample),
                        child: const Text('Editar galería')))))));
    await tester.tap(find.text('Editar galería'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('4 por fila'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver distribución'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(PhotoStripCardWidget),
            matching: find.byType(PhotoStripTile)),
        findsNWidgets(7));
    await tester.tap(find.text('Ocultar distribución'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foto 1'));
    await tester.pumpAndSettle();
    expect(find.text('Encuadre de foto 1'), findsOneWidget);
    await tester.ensureVisible(find.text('Foto completa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foto completa'));
    final zoom = find.byKey(const ValueKey('strip_preview_zoom'));
    final slider = tester.widget<Slider>(zoom);
    slider.onChanged!(.75);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Opciones de la foto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Opciones de la foto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar pie de foto'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextFormField)),
        'Al borde del mar');
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Bajar foto').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sumar'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byWidgetPredicate((widget) =>
            widget is TextField &&
            (widget.decoration?.hintText?.startsWith('O pega un link') ??
                false)),
        sources.last);
    await tester.tap(find.text('Sumar'));
    await tester.pumpAndSettle();
    expect(find.text('Fotos del carrete · 8/8'), findsOneWidget);
    expect(find.text('Sumar'), findsNothing);
    await tester.ensureVisible(find.text('Foto 8'));
    await tester.tap(find.text('Foto 8'));
    await tester.pumpAndSettle();
    expect(find.text('Encuadre de foto 8'), findsOneWidget);
    tester.widget<Slider>(zoom).onChanged!(1.4);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = container.read(bentoCanvasProvider).nodes.single.payload
        as PhotoStripPayload;
    final restored = PhotoStripPayload.fromJson(saved.toJson());
    expect(restored.layoutMode, 'collage');
    expect(restored.collageColumns, 4);
    expect(restored.imageUrls, [sources[1], sources[0], ...sources.skip(2)]);
    expect(restored.frameAt(1).zoom, .75);
    expect(restored.frameAt(1).contain, isTrue);
    expect(restored.captionAt(1), 'Al borde del mar');
    expect(restored.frameAt(7).zoom, 1.4);
  });

  testWidgets('gallery imports in bulk and edits the actual collage tiles',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const photo = 'assets/icon/us_wave.png';
    final media = _GalleryMedia(List.filled(5, photo));
    final container = ProviderContainer(
      overrides: [mediaAndAuthServiceProvider.overrideWithValue(media)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Collage', subtitle: '', startBlank: true);
    final module = sampleKeepsakes().first.copyWith(
          type: BentoNodeType.photoStrip,
          payload: const PhotoStripPayload(
            title: 'Viaje',
            imageUrls: [photo, photo, photo, photo],
            photoCaptions: ['Primera', 'Segunda', 'Tercera', 'Cuarta'],
          ),
        );
    notifier.addNode(module);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
              builder: (context, ref, _) => TextButton(
                    onPressed: () => showNodeEditorSheet(context, ref,
                        type: module.type, existingNode: module),
                    child: const Text('Abrir carrete'),
                  )),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir carrete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Personalizar filas'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('strip_row_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 foto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('strip_row_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 fotos').last);
    await tester.pumpAndSettle();

    final preview = find.byType(PhotoStripCardWidget);
    final from = tester.getCenter(find.byTooltip('Mover foto 1'));
    final fourth = find.byKey(const ValueKey('strip_preview_photo_3'));
    final to = tester.getCenter(fourth);
    expect(
        tester
            .getSize(find.byKey(const ValueKey('strip_preview_photo_0')))
            .width,
        closeTo(tester.getSize(fourth).width * 3, 12));
    await tester.dragFrom(from, to - from);
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.captionAt(3),
        'Primera');
    final width = find.byKey(const ValueKey('strip_photo_width'));
    tester.widget<Slider>(width).onChanged!(4);
    await tester.pumpAndSettle();
    expect(
        tester.getSize(fourth).width,
        greaterThan(tester
            .getSize(find.byKey(const ValueKey('strip_preview_photo_2')))
            .width));
    final slider = find.byKey(const ValueKey('strip_preview_zoom'));
    tester.widget<Slider>(slider).onChanged!(1.9);
    await tester.pumpAndSettle();
    expect(find.text('Encuadre de foto 4'), findsOneWidget);
    final gesture = await tester.startGesture(tester.getCenter(fourth));
    await gesture.moveBy(const Offset(45, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(22, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.frameAt(3).x,
        greaterThan(0));
    final vertical = await tester.startGesture(tester.getCenter(fourth));
    await vertical.moveBy(const Offset(0, 12));
    await tester.pump();
    await vertical.moveBy(const Offset(0, 13));
    await vertical.up();
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.frameAt(3).y,
        greaterThan(0));
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<PhotoStripCardWidget>(preview).payload.frameAt(3).y, 0);
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.frameAt(3).y,
        greaterThan(0));

    final gapSlider = find.byKey(const ValueKey('strip_photo_gap'));
    tester.widget<Slider>(gapSlider).onChangeStart!(4);
    tester.widget<Slider>(gapSlider).onChanged!(7);
    await tester.pump();
    tester.widget<Slider>(gapSlider).onChanged!(12);
    tester.widget<Slider>(gapSlider).onChangeEnd!(12);
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.photoGap, 12);
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.photoGap, 4);
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoStripCardWidget>(preview).payload.photoGap, 12);
    tester
        .widget<Slider>(find.byKey(const ValueKey('strip_photo_margin')))
        .onChanged!(10);
    await tester.pumpAndSettle();
    final backgroundButton =
        find.widgetWithText(OutlinedButton, 'Fondo del carrete');
    tester.widget<OutlinedButton>(backgroundButton).onPressed!();
    await tester.pumpAndSettle();
    const chosen = Color(0xFF241941);
    tester
        .widget<RochyColorPickerBox>(find.byType(RochyColorPickerBox))
        .onColorChanged(chosen);
    await tester.pump();
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    final tile =
        find.descendant(of: preview, matching: find.byType(PhotoStripTile));
    expect(tester.widget<PhotoStripTile>(tile.first).backgroundColor, chosen);
    await tester.tap(find.text('Ocultar distribución'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Elegir fotos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir fotos'));
    await tester.pumpAndSettle();
    expect(media.requestedLimit, 4);
    expect(find.text('Fotos del carrete · 8/8'), findsOneWidget);
    expect(find.text('Elegir fotos'), findsNothing);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = container.read(bentoCanvasProvider).nodes.single.payload
        as PhotoStripPayload;
    final restored = PhotoStripPayload.fromJson(saved.toJson());
    expect(restored.imageUrls, hasLength(8));
    expect(restored.collageRows, [1, 3]);
    expect(restored.widthAt(3), 4);
    expect(restored.captionAt(3), 'Primera');
    expect(restored.frameAt(3).zoom, 1.9);
    expect(restored.frameAt(3).x, greaterThan(0));
    expect(restored.photoGap, 12);
    expect(restored.photoMargin, 10);
    expect(restored.photoBackgroundHex, chosen.toARGB32());
  });

  testWidgets('eight photos fit the collage and open in the viewer',
      (tester) async {
    const img = 'assets/icon/us_wave.png';
    final sample =
        sampleKeepsakes().first.copyWith(type: BentoNodeType.photoStrip);
    for (final layout in [
      'collage',
      'rows',
      'columns',
      'feature',
      'carousel'
    ]) {
      final payload = PhotoStripPayload(
        title: 'Ocho fotos',
        imageUrls: List.filled(8, img),
        layoutMode: layout,
        collageColumns: 4,
        photoGap: 20,
        photoMargin: 20,
        photoBackgroundHex: 0xFF241941,
        photoCaptions: List.generate(8, (i) => 'Pie de foto ${i + 1}'),
      );
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                height: 168,
                child: PhotoStripCardWidget(
                  node: sample.copyWith(payload: payload),
                  payload: payload,
                  theme: RochyThemes.arenaCalida,
                  relationHighlight: BentoRelationHighlight.normal,
                  showPaperGrain: false,
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      if (layout != 'carousel') {
        expect(find.byType(PhotoStripTile), findsNWidgets(8));
      }
      if (layout == 'collage') {
        await tester.tap(find.byType(PhotoStripTile).at(5));
        await tester.pumpAndSettle();
        expect(find.text('6 / 8'), findsOneWidget);
        expect(find.text('Pie de foto 6'), findsOneWidget);
        await tester.tap(find.byTooltip('Cerrar visor'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byType(PhotoStripCardWidget));
    await tester.pumpAndSettle();
    for (var index = 1; index < 8; index++) {
      await tester.tap(find.byTooltip('Foto siguiente'));
      await tester.pumpAndSettle();
    }
    expect(find.text('8 / 8'), findsOneWidget);
    expect(find.text('Pie de foto 8'), findsOneWidget);
    expect(find.byTooltip('Foto siguiente'), findsNothing);
  });

  testWidgets(
      'editing a checklist preserves the identity and highlight of an item',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Listas', subtitle: '', startBlank: true);
    final sample = sampleKeepsakes().first.copyWith(
          type: BentoNodeType.checkList,
          payload:
              const CheckListPayload(title: 'Detalles', footerHint: '', items: [
            CheckListItem(
                id: 'detail-1', text: 'Un detalle', isHighlighted: true),
            CheckListItem(id: 'detail-2', text: 'Otro detalle'),
          ]),
        );
    notifier.addNode(sample);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
              builder: (context, ref, _) => TextButton(
                    onPressed: () => showNodeEditorSheet(context, ref,
                        type: sample.type, existingNode: sample),
                    child: const Text('Editar lista'),
                  )),
        ),
      ),
    ));
    await tester.tap(find.text('Editar lista'));
    await tester.pumpAndSettle();
    final first = find.byKey(const ValueKey('list_item_detail-1'));
    await tester.enterText(
      find.descendant(of: first, matching: find.byType(TextFormField)),
      'El mismo detalle, editado',
    );
    await tester.tap(
        find.descendant(of: first, matching: find.byTooltip('Bajar elemento')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: first, matching: find.text('Detalle 1')),
        findsOneWidget);
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    expect(find.text('Un detalle'), findsOneWidget);
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = container.read(bentoCanvasProvider).nodes.single.payload
        as CheckListPayload;
    expect(saved.items.map((item) => item.id), ['detail-2', 'detail-1']);
    expect(saved.items.last.isHighlighted, isTrue);
    expect(saved.items.last.text, 'El mismo detalle, editado');
  });

  test(
      'single-media frame, label preference and gallery photo captions survive a snapshot',
      () {
    final node = sampleKeepsakes().first.copyWith(
          mediaFrame: const PhotoStripFrame(zoom: .8, x: .35, contain: true),
          showMediaLabels: false,
          type: BentoNodeType.photoStrip,
          payload: const PhotoStripPayload(
            title: 'Recuerdo',
            imageUrls: ['', 'assets/foto.png'],
            photoCaptions: ['falta', 'su pie'],
            frames: [PhotoStripFrame(), PhotoStripFrame(zoom: 1.4)],
          ),
        );
    final restored = BentoNode.fromJson(node.toJson());
    expect(restored.mediaFrame.zoom, .8);
    expect(restored.mediaFrame.x, .35);
    expect(restored.mediaFrame.contain, isTrue);
    expect(restored.showMediaLabels, isFalse);
    final gallery = (restored.payload as PhotoStripPayload).withAvailablePhotos;
    expect(gallery.captionAt(0), 'su pie');
    expect(gallery.frameAt(0).zoom, 1.4);
  });

  testWidgets(
      'module design preview and saved card use the selected appearance',
      (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(bentoCanvasProvider.notifier);
    await notifier.whenHydrated;
    notifier
        .updateCloudConfig(const FirebaseCoupleConfig(autoSyncEnabled: false));
    notifier.createNotebook(name: 'Prueba', subtitle: '', startBlank: true);
    final sample = sampleKeepsakes().first;
    notifier.addNode(sample);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            home: Scaffold(
                body: Consumer(
                    builder: (context, ref, _) => Column(children: [
                          TextButton(
                              onPressed: () => showNodeEditorSheet(context, ref,
                                  type: sample.type, existingNode: sample),
                              child: const Text('Personalizar módulo')),
                          SizedBox(
                              width: 340,
                              height: 240,
                              child: KeepsakeCardWidget(
                                  node: ref
                                      .watch(bentoCanvasProvider)
                                      .nodes
                                      .single,
                                  theme: ref.watch(activeRochyThemeProvider),
                                  relationHighlight:
                                      BentoRelationHighlight.normal)),
                        ]))))));
    await tester.tap(find.text('Personalizar módulo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diseño y tamaño'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Terracota'));
    await tester.tap(find.text('Terracota'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    final terracotta = find.ancestor(
      of: find.text('Terracota'),
      matching: find.byWidgetPredicate((widget) =>
          widget is Semantics && widget.properties.selected != null),
    );
    expect(tester.widget<Semantics>(terracotta).properties.selected, isFalse);
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(terracotta).properties.selected, isTrue);
    Future<void> selectDesignOption(String label) async {
      final option = find.text(label);
      await Scrollable.ensureVisible(tester.element(option), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await selectDesignOption('Elegir color personalizado');
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    await selectDesignOption('Horizontal');
    await tester.tap(find.text('Tipografía'));
    await tester.pumpAndSettle();
    for (final label in [
      'Fraunces',
      'Derecha',
      'Título en negrita',
      'Grande'
    ]) {
      await selectDesignOption(label);
    }
    Text styledTitle() =>
        tester.widget<Text>(find.text(sample.displayTitle).last);
    expect(styledTitle().style!.fontFamily, 'RochyFraunces');
    expect(styledTitle().style!.fontWeight, FontWeight.w500);
    expect(styledTitle().textAlign, TextAlign.right);
    await tester.tap(find.text('Acabado'));
    await tester.pumpAndSettle();
    await selectDesignOption('Marco doble');
    await selectDesignOption('Marcado');
    await selectDesignOption('Profunda');
    await selectDesignOption('Liso');
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    final smooth = find.widgetWithText(ChoiceChip, 'Liso');
    expect(tester.widget<ChoiceChip>(smooth).selected, isFalse);
    await tester.tap(find.byTooltip('Rehacer cambio'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(smooth).selected, isTrue);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = container.read(bentoCanvasProvider).nodes.single;
    expect(saved.colorTheme, BentoColorTheme.terracotta);
    expect(saved.customBgColorHex, isNull);
    expect(saved.customTextColorHex, isNotNull);
    final restored = BentoNode.fromJson(saved.toJson());
    expect(restored.cardDesign, BentoCardDesign.doubleFrame);
    expect(restored.cardDetails.border, BentoCardBorder.strong);
    expect(restored.cardDetails.shadow, BentoCardShadow.deep);
    expect(restored.cardDetails.paperGrain, BentoPaperGrain.smooth);
    final previousData =
        BentoNode.fromJson(saved.toJson()..remove('cardDetails'));
    expect(previousData.cardDetails.toJson(), isEmpty);
    expect(restored.gradientDirection, BentoGradientDirection.horizontal);
    expect(restored.useGradient, isTrue);
    expect(restored.titleScale, 1.25);
    expect(styledTitle().style!.fontFamily, 'RochyFraunces');
    expect(styledTitle().style!.color, Color(saved.customTextColorHex!));
    expect(styledTitle().textAlign, TextAlign.right);
    final backgrounds =
        tester.widgetList<DecoratedBox>(find.byType(DecoratedBox));
    expect(
      backgrounds.any((widget) {
        final decoration = widget.decoration;
        if (decoration is! BoxDecoration) return false;
        final gradient = decoration.gradient;
        return gradient is LinearGradient &&
            gradient.begin == Alignment.centerLeft &&
            gradient.end == Alignment.centerRight &&
            (decoration.border as Border?)?.top.width == 2.5 &&
            decoration.boxShadow?.single.blurRadius == 18;
      }),
      isTrue,
    );
  });

  test('disk persistence retains old cards alongside all three new modules',
      () async {
    final repo = LocalBentoRepository();
    final original = sampleAllCardTypes();
    final oldJson = original.map((n) => n.toJson()).toList();
    final entity = repo.loadEntity();
    await repo.persistToDisk(
        notebooks: [
          RochyNotebook(
              entity: entity, nodes: [...original, ...sampleKeepsakes()])
        ],
        activeNotebookId: entity.id,
        biometricEnabled: false,
        showPaperGrain: true,
        textScaleFactor: 1);
    final restored = await LocalBentoRepository().hydrateFromDisk();
    expect(restored, isNotNull);
    final cards = restored!.notebooks.single.nodes;
    expect(
        cards.take(original.length).map((n) => n.toJson()).toList(), oldJson);
    expect(cards.skip(original.length).map((n) => n.toJson()).toList(),
        sampleKeepsakes().map((n) => n.toJson()).toList());
  });

  testWidgets(
      'passport adds, edits and deletes stamps while retaining date and icon',
      (tester) async {
    final initial =
        (sampleKeepsakes().first.payload as TravelPassportPayload).stamps;
    var result = initial;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: PassportEntriesEditor(
          initial: initial, onChanged: (stamps) => result = stamps),
    ))));
    await tester.enterText(
        find.widgetWithText(TextField, 'Ciudad o barrio').first, 'Bogotá');
    expect(result.first.place, 'Bogotá');
    expect(result.first.visitedAt, initial.first.visitedAt);
    expect(result.first.iconKey, initial.first.iconKey);
    final add = find.byKey(const ValueKey('add_passport_stamp'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    expect(result, hasLength(4));
    await tester.ensureVisible(find.byTooltip('Eliminar sello 2'));
    await tester.tap(find.byTooltip('Eliminar sello 2'));
    await tester.pump();
    expect(result, hasLength(3));
    expect(result.first.place, 'Bogotá');
    expect(result[1].place, initial[2].place);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'chat editor allows two to four messages with editable names and text',
      (tester) async {
    var result = const [
      SavedChatMessage(sender: 'Ella', text: 'Hola', timeLabel: '10:00'),
      SavedChatMessage(
          sender: 'Yo', text: 'Voy por ti', timeLabel: '10:01', isRight: true),
    ];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: ChatMessagesEditor(
          initial: result, onChanged: (messages) => result = messages),
    ))));
    await tester.enterText(
        find.widgetWithText(TextField, 'Nombre del mensaje 1'), 'Rochy');
    await tester.enterText(
        find.widgetWithText(TextField, 'Texto del mensaje 1'), '¿Un café?');
    expect(result.first.sender, 'Rochy');
    expect(result.first.text, '¿Un café?');
    expect(result.first.timeLabel, '10:00');
    for (var i = 0; i < 2; i++) {
      final add = find.byKey(const ValueKey('add_saved_message'));
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
    }
    expect(result, hasLength(4));
    expect(
        tester
            .widget<OutlinedButton>(
                find.byKey(const ValueKey('add_saved_message')))
            .onPressed,
        isNull);
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(find.byTooltip('Eliminar mensaje 1'));
      await tester.tap(find.byTooltip('Eliminar mensaje 1'));
      await tester.pump();
    }
    expect(result, hasLength(2));
    expect(tester.widget<IconButton>(find.byType(IconButton).first).onPressed,
        isNull);
    expect(tester.takeException(), isNull);
  });

  for (final sample in sampleKeepsakes()) {
    testWidgets(
        '${sample.type.name} editor saves changes and retains every other field',
        (tester) async {
      tester.view.physicalSize = const Size(430, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(bentoCanvasProvider.notifier);
      notifier.updateCloudConfig(
          const FirebaseCoupleConfig(autoSyncEnabled: false));
      notifier.updateCloudConfig(
          const FirebaseCoupleConfig(autoSyncEnabled: false));
      notifier.createNotebook(name: 'Prueba', subtitle: '', startBlank: true);
      notifier.addNode(sample);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
              home: Scaffold(
                  body: Consumer(
                      builder: (context, ref, _) => Center(
                          child: TextButton(
                              child: const Text('Abrir editor'),
                              onPressed: () => showNodeEditorSheet(context, ref,
                                  type: sample.type,
                                  existingNode: sample))))))));
      await tester.pump();
      await tester.tap(find.text('Abrir editor'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField).first, 'Un título nuevo');
      await tester.tap(find.text('Guardar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final updated = container.read(bentoCanvasProvider).nodes.single;
      final expected = sample.toJson();
      (expected['payload'] as Map<String, dynamic>)['title'] =
          'Un título nuevo';
      expected['updatedAt'] = updated.toJson()['updatedAt'];
      expected['authorId'] = 'samuel';
      expect(updated.updatedAt, isNotNull);
      expect(updated.toJson(), expected);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'new cards fit all ten sizes and keep their complete details accessible',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final sample in sampleKeepsakes()) {
      for (var cols = 1; cols <= 2; cols++) {
        for (var rows = 1; rows <= 5; rows++) {
          await tester.pumpWidget(ProviderScope(
              child: MaterialApp(
                  home: Scaffold(
                      body: Center(
            child: SizedBox(
                width: cols == 1 ? 137 : 288,
                height: rows == 1 ? 82 : 160 + (rows - 2) * 72,
                child: KeepsakeCardWidget(
                    node: sample.copyWith(colSpan: cols, rowSpan: rows),
                    theme: RochyThemes.arenaCalida,
                    relationHighlight: BentoRelationHighlight.normal)),
          )))));
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull,
              reason: '${sample.type.name}: $cols x $rows');
        }
      }
      await tester.tap(find.byType(KeepsakeCardWidget));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byTooltip('Editar recuerdo'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar recuerdo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    }
  });
}

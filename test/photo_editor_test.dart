import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:rochy/models/photo_tone.dart';
import 'package:rochy/services/media_and_auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('zero filter strength has the same tones as the original', () {
    for (final filter in PhotoFilter.values) {
      expect(filter.matrix(intensity: 0), PhotoFilter.original.matrix());
    }
  });

  test('export mirrors and rotates before cropping, with the selected tone',
      () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 2, 2),
        ui.Paint()..color = const ui.Color(0xffff0000));
    canvas.drawRect(const ui.Rect.fromLTWH(2, 0, 2, 2),
        ui.Paint()..color = const ui.Color(0xff00ff00));
    canvas.drawRect(const ui.Rect.fromLTWH(0, 1, 2, 1),
        ui.Paint()..color = const ui.Color(0xff0000ff));
    final picture = recorder.endRecording();
    final source = await picture.toImage(4, 2);
    picture.dispose();
    addTearDown(source.dispose);

    final export = await MediaAndAuthService.renderPhotoEdit(
      source,
      crop: const ui.Rect.fromLTWH(0, 0, .5, 1),
      mirror: true,
      quarterTurns: 1,
      colorMatrix: PhotoFilter.mono.matrix(),
      maxDimension: 1280,
    );
    addTearDown(export.dispose);
    expect((export.width, export.height), (1, 4));
    final rgba = (await export.toByteData())!;
    final redTone = rgba.getUint8(0);
    final greenTone = rgba.getUint8(12);
    expect(redTone, inInclusiveRange(40, 53));
    expect(greenTone, inInclusiveRange(180, 195));
    expect(rgba.getUint8(1), redTone);
    expect(rgba.getUint8(2), redTone);
    expect(rgba.getUint8(13), greenTone);
    expect(rgba.getUint8(14), greenTone);
  });
}

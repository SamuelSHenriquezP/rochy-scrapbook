import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as pixels;
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';
import '../models/photo_tone.dart';
import 'media_object_url.dart';

Uint8List? _encodeOpaquePhoto(({Uint8List rgba, int width, int height}) photo) {
  for (var offset = 3; offset < photo.rgba.length; offset += 4) {
    if (photo.rgba[offset] != 255) return null;
  }
  final image = pixels.Image.fromBytes(
      width: photo.width,
      height: photo.height,
      bytes: photo.rgba.buffer,
      bytesOffset: photo.rgba.offsetInBytes,
      numChannels: 4,
      order: pixels.ChannelOrder.rgba);
  return pixels.encodeJpg(image, quality: 83);
}

/// Servicio desacoplado para selección de fotos/videos de galería, grabación
/// de notas de voz y autenticación biométrica offline-first.
/// de notas de voz, recorte/compresión multimedia y autenticación biométrica.
class MediaAndAuthService {
  MediaAndAuthService();

  static const MethodChannel _mediaProcessorChannel =
      MethodChannel('com.rochy.rochy/media_processor');

  final ImagePicker _picker = ImagePicker();
  final LocalAuthentication _localAuth = LocalAuthentication();
  AudioRecorder? _recorder;

  String _mimeForName(String name) =>
      switch (name.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'mp4' => 'video/mp4',
        'mov' => 'video/quicktime',
        'webm' => 'video/webm',
        'mp3' => 'audio/mpeg',
        'm4a' || 'aac' => 'audio/mp4',
        'ogg' || 'opus' => 'audio/ogg',
        'wav' => 'audio/wav',
        'flac' => 'audio/flac',
        'aif' || 'aiff' => 'audio/aiff',
        _ => 'image/jpeg',
      };

  Future<Directory> ensureMediaDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final mediaDir =
        Directory('${docs.path}${Platform.pathSeparator}rochy_media');
    if (!await mediaDir.exists()) {
      await mediaDir.create(recursive: true);
    }
    return mediaDir;
  }

  /// Selecciona una fotografía de la galería y la copia al almacenamiento local.
  Future<String?> pickAndPersistImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 88,
      );
      return picked == null ? null : await _persistPickedImage(picked);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> pickAndPersistImages({required int limit}) async {
    if (limit < 1) return [];
    final List<XFile> picked;
    try {
      picked = await _picker.pickMultiImage(
        limit: limit,
        maxWidth: 1600,
        imageQuality: 88,
      );
    } catch (_) {
      return [];
    }
    final saved = <String>[];
    for (final image in picked.take(limit)) {
      try {
        saved.add(await _persistPickedImage(image));
      } catch (_) {
        // Keep the available photos if the picker loses access to one file.
        continue;
      }
    }
    return saved;
  }

  Future<String> _persistPickedImage(XFile image) async {
    if (kIsWeb) {
      return Uri.dataFromBytes(
        await image.readAsBytes(),
        mimeType: image.mimeType ?? _mimeForName(image.name),
      ).toString();
    }
    final dir = await ensureMediaDir();
    final extension = RegExp(r'\.[a-zA-Z0-9]{1,8}$').firstMatch(image.name);
    final target =
        '${dir.path}${Platform.pathSeparator}img_${DateTime.now().microsecondsSinceEpoch}${extension?.group(0) ?? '.jpg'}';
    await image.saveTo(target);
    return target;
  }

  /// Selecciona un video de la galería y lo copia al almacenamiento local.
  Future<String?> pickAndPersistVideo({
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picked = await _picker.pickVideo(
        source: source,
        maxDuration: const Duration(minutes: 3),
      );
      if (picked == null) return null;
      if (kIsWeb) {
        return Uri.dataFromBytes(
          await picked.readAsBytes(),
          mimeType: picked.mimeType ?? _mimeForName(picked.name),
        ).toString();
      }

      final dir = await ensureMediaDir();
      final ext =
          picked.path.contains('.') ? picked.path.split('.').last : 'mp4';
      final targetPath =
          '${dir.path}${Platform.pathSeparator}vid_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final saved = await File(picked.path).copy(targetPath);
      return saved.path;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Inicia la grabación de una nota de voz real en formato AAC/M4A.
  Future<bool> startVoiceRecording() async {
    try {
      _recorder ??= AudioRecorder();
      final hasPerm = await _recorder!.hasPermission();
      if (!hasPerm) return false;

      var path = '';
      if (!kIsWeb) {
        final dir = await ensureMediaDir();
        path =
            '${dir.path}${Platform.pathSeparator}voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      }
      await _recorder!.start(
        const RecordConfig(
          encoder: kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 22050,
        ),
        path: path,
      );
      return true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Reads the microphone level on a 0–1 display scale.
  Future<double?> readVoiceRecordingLevel() async {
    try {
      final amplitude = await _recorder?.getAmplitude();
      final db = amplitude?.current;
      if (db == null || !db.isFinite) return null;
      return ((db + 60) / 60).clamp(0.0, 1.0);
    } catch (_) {
      // Some recording backends do not expose a microphone level.
      return null;
    }
  }

  /// Detiene la grabación activa y devuelve la ruta local del archivo de audio.
  Future<String?> stopVoiceRecording() async {
    try {
      final path = await _recorder?.stop();
      if (kIsWeb && path != null && path.startsWith('blob:')) {
        try {
          final response = await http.get(Uri.parse(path));
          if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
            return null;
          }
          return Uri.dataFromBytes(response.bodyBytes, mimeType: 'audio/wav')
              .toString();
        } finally {
          revokeMediaObjectUrl(path);
        }
      }
      return path;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> cancelVoiceRecording() async {
    try {
      await _recorder?.cancel();
    } on PlatformException {
      // A recorder that never started has no recording to cancel.
    } on MissingPluginException {
      // No microphone access on this platform.
    }
  }

  Future<bool> setVoiceRecordingPaused(bool paused) async {
    final recorder = _recorder;
    if (recorder == null) return false;
    try {
      if (paused) {
        await recorder.pause();
      } else {
        await recorder.resume();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Importa un archivo de audio (MP3, M4A, AAC, WAV, OGG, FLAC, OPUS, 3GP, etc.)
  /// y lo copia al almacenamiento local de la app.
  Future<String?> pickAndPersistAudio() async {
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Elige un audio o nota de voz',
        type: FileType.audio,
      );
      if (picked == null) return null;
      if (kIsWeb) {
        return Uri.dataFromBytes(
          await picked.readAsBytes(),
          mimeType: _mimeForName(picked.name),
        ).toString();
      }

      final dir = await ensureMediaDir();
      final rawExt = (picked.extension ?? '').toLowerCase();
      final safeExt =
          RegExp(r'^[a-z0-9]{2,6}$').hasMatch(rawExt) ? rawExt : 'm4a';
      final targetPath =
          '${dir.path}${Platform.pathSeparator}aud_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      final srcPath = picked.path;
      if (srcPath != null && await File(srcPath).exists()) {
        final saved = await File(srcPath).copy(targetPath);
        return saved.path;
      }

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return null;
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> canUseBiometrics() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Desbloquea tu cuaderno íntimo en US',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Detecta la relación de aspecto (ancho/alto) de una imagen local o URL.
  Future<double?> detectImageAspectRatio(String source) async {
    try {
      final isRemote = source.startsWith('http://') ||
          source.startsWith('https://') ||
          source.startsWith('data:') ||
          source.startsWith('blob:');
      if (isRemote && !source.startsWith('data:')) {
        final completer = Completer<double?>();
        final provider = NetworkImage(source);
        final stream = provider.resolve(ImageConfiguration.empty);
        late final ImageStreamListener listener;
        listener = ImageStreamListener(
          (info, _) {
            stream.removeListener(listener);
            final img = info.image;
            final ratio = img.height == 0 ? null : img.width / img.height;
            if (!completer.isCompleted) completer.complete(ratio);
          },
          onError: (_, __) {
            stream.removeListener(listener);
            if (!completer.isCompleted) completer.complete(null);
          },
        );
        stream.addListener(listener);
        return await completer.future.timeout(
          const Duration(seconds: 6),
          onTimeout: () => null,
        );
      }

      final bytes = source.startsWith('data:')
          ? Uint8List.fromList(Uri.parse(source).data!.contentAsBytes())
          : await File(source).readAsBytes();
      final ui.Image img = await decodeImageFromList(bytes);
      if (img.height == 0) return null;
      final ratio = img.width / img.height;
      img.dispose();
      return ratio;
    } catch (_) {
      return null;
    }
  }

  /// Detecta la relación de aspecto (ancho/alto) de un video local o remoto.
  Future<double?> detectVideoAspectRatio(String source) async {
    VideoPlayerController? ctrl;
    try {
      final isRemote = source.startsWith('http://') ||
          source.startsWith('https://') ||
          source.startsWith('data:') ||
          source.startsWith('blob:');
      ctrl = isRemote
          ? VideoPlayerController.networkUrl(Uri.parse(source))
          : VideoPlayerController.file(File(source));
      await ctrl.initialize();
      final ratio = ctrl.value.aspectRatio;
      return ratio > 0 ? ratio : null;
    } catch (_) {
      return null;
    } finally {
      await ctrl?.dispose();
    }
  }

  /// Recorta (con coordenadas normalizadas 0..1), rota y comprime una imagen
  /// para guardarla liviana en el cuaderno y subirla sin gastar cuota en Firebase.
  Future<({String path, int sizeBytes, double aspectRatio})?>
      processCroppedAndCompressedImage({
    required String sourcePath,
    double cropLeft = 0.0,
    double cropTop = 0.0,
    double cropWidth = 1.0,
    double cropHeight = 1.0,
    int rotationDegrees = 0,
    int maxDimension = 1280,
    int quality = 78,
  }) async {
    if (kIsWeb) {
      return fallbackDartCropImage(
          sourcePath: sourcePath,
          cropLeft: cropLeft,
          cropTop: cropTop,
          cropWidth: cropWidth,
          cropHeight: cropHeight,
          rotationDegrees: rotationDegrees,
          maxDimension: maxDimension);
    }
    try {
      final dir = await ensureMediaDir();
      final outputPath =
          '${dir.path}${Platform.pathSeparator}img_opt_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final raw = await _mediaProcessorChannel.invokeMapMethod<String, dynamic>(
        'cropAndCompressImage',
        <String, dynamic>{
          'sourcePath': sourcePath,
          'outputPath': outputPath,
          'cropLeft': cropLeft,
          'cropTop': cropTop,
          'cropWidth': cropWidth,
          'cropHeight': cropHeight,
          'rotationDegrees': rotationDegrees,
          'maxDimension': maxDimension,
          'quality': quality,
        },
      );
      if (raw != null && raw['path'] is String) {
        final w = (raw['width'] as num?)?.toDouble() ?? 1.0;
        final h = (raw['height'] as num?)?.toDouble() ?? 1.0;
        final sizeBytes = (raw['sizeBytes'] as num?)?.toInt() ??
            await File(raw['path'] as String).length();
        return (
          path: raw['path'] as String,
          sizeBytes: sizeBytes,
          aspectRatio: h > 0 ? w / h : 1.0,
        );
      }
    } on MissingPluginException {
      return fallbackDartCropImage(
        sourcePath: sourcePath,
        cropLeft: cropLeft,
        cropTop: cropTop,
        cropWidth: cropWidth,
        cropHeight: cropHeight,
        rotationDegrees: rotationDegrees,
        maxDimension: maxDimension,
      );
    } catch (_) {
      return fallbackDartCropImage(
        sourcePath: sourcePath,
        cropLeft: cropLeft,
        cropTop: cropTop,
        cropWidth: cropWidth,
        cropHeight: cropHeight,
        rotationDegrees: rotationDegrees,
        maxDimension: maxDimension,
      );
    }
    return null;
  }

  Future<({String path, int sizeBytes, double aspectRatio})?>
      fallbackDartCropImage({
    required String sourcePath,
    required double cropLeft,
    required double cropTop,
    required double cropWidth,
    required double cropHeight,
    required int maxDimension,
    int rotationDegrees = 0,
  }) async {
    ui.Image? image;
    try {
      image = await decodeImageFromList(await readPhotoBytes(sourcePath));
      return await saveEditedPhoto(
        image,
        crop: ui.Rect.fromLTWH(cropLeft, cropTop, cropWidth, cropHeight),
        quarterTurns: rotationDegrees ~/ 90,
        maxDimension: maxDimension,
      );
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
    }
  }

  Future<Uint8List> readPhotoBytes(String source) async {
    if (source.startsWith('assets/')) {
      final data = await rootBundle.load(source);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    final uri = Uri.tryParse(source);
    if (uri?.scheme == 'data') return uri!.data!.contentAsBytes();
    if (uri != null && const {'http', 'https', 'blob'}.contains(uri.scheme)) {
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw const FormatException('No se pudo descargar la foto.');
      }
      return response.bodyBytes;
    }
    return (uri?.scheme == 'file' ? File.fromUri(uri!) : File(source))
        .readAsBytes();
  }

  Future<({String path, int sizeBytes, double aspectRatio})> saveEditedPhoto(
    ui.Image image, {
    required ui.Rect crop,
    int quarterTurns = 0,
    bool mirror = false,
    double straightenRadians = 0,
    List<double>? colorMatrix,
    int maxDimension = 1280,
  }) async {
    final result = await renderPhotoEdit(image,
        crop: crop,
        quarterTurns: quarterTurns,
        mirror: mirror,
        straightenRadians: straightenRadians,
        colorMatrix: colorMatrix,
        maxDimension: maxDimension);
    try {
      final data = await result.toByteData();
      if (data == null) throw StateError('No se pudo codificar la foto.');
      final rgba =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final jpeg = await compute(_encodeOpaquePhoto,
          (rgba: rgba, width: result.width, height: result.height));
      final String ext;
      final Uint8List bytes;
      if (jpeg != null) {
        ext = 'jpg';
        bytes = jpeg;
      } else {
        final png = await result.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('No se pudo codificar la foto.');
        ext = 'png';
        bytes = png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      }
      final String path;
      if (kIsWeb) {
        path = Uri.dataFromBytes(bytes,
                mimeType: ext == 'jpg' ? 'image/jpeg' : 'image/png')
            .toString();
      } else {
        final dir = await ensureMediaDir();
        path =
            '${dir.path}${Platform.pathSeparator}img_opt_${DateTime.now().microsecondsSinceEpoch}.$ext';
        await File(path).writeAsBytes(bytes, flush: true);
      }
      return (
        path: path,
        sizeBytes: bytes.length,
        aspectRatio: result.width / result.height
      );
    } finally {
      result.dispose();
    }
  }

  @visibleForTesting
  static Future<ui.Image> renderPhotoEdit(
    ui.Image image, {
    required ui.Rect crop,
    required int quarterTurns,
    required bool mirror,
    double straightenRadians = 0,
    List<double>? colorMatrix,
    required int maxDimension,
  }) async {
    final rotation = quarterTurns % 4;
    final sourceWidth = image.width.toDouble();
    final sourceHeight = image.height.toDouble();
    final width = rotation.isOdd ? sourceHeight : sourceWidth;
    final height = rotation.isOdd ? sourceWidth : sourceHeight;
    final region = ui.Rect.fromLTRB(crop.left * width, crop.top * height,
            crop.right * width, crop.bottom * height)
        .intersect(ui.Rect.fromLTWH(0, 0, width, height));
    if (region.isEmpty) throw ArgumentError.value(crop, 'crop');
    final scale =
        math.min(1.0, maxDimension / math.max(region.width, region.height));
    final outWidth = math.max(1, (region.width * scale).round());
    final outHeight = math.max(1, (region.height * scale).round());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..scale(outWidth / region.width, outHeight / region.height)
      ..translate(-region.left, -region.top);
    if (mirror) {
      canvas.translate(width, 0);
      canvas.scale(-1, 1);
    }
    if (straightenRadians != 0) {
      final scale = photoStraightenScale(straightenRadians, width / height);
      canvas
        ..translate(width / 2, height / 2)
        ..rotate(straightenRadians)
        ..scale(scale)
        ..translate(-width / 2, -height / 2);
    }
    final offset = switch (rotation) {
      1 => ui.Offset(sourceHeight, 0),
      2 => ui.Offset(sourceWidth, sourceHeight),
      3 => ui.Offset(0, sourceWidth),
      _ => ui.Offset.zero,
    };
    canvas
      ..translate(offset.dx, offset.dy)
      ..rotate(rotation * math.pi / 2)
      ..drawImage(
          image,
          ui.Offset.zero,
          ui.Paint()
            ..filterQuality = ui.FilterQuality.high
            ..colorFilter = colorMatrix == null
                ? null
                : ui.ColorFilter.matrix(colorMatrix));
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(outWidth, outHeight);
    } finally {
      picture.dispose();
    }
  }

  /// Extrae duración, proporción y miniaturas de un video para el recortador visual.
  Future<({int durationMs, List<String> thumbnails, double aspectRatio})>
      inspectVideoForTrimmer(String sourcePath, {int frameCount = 8}) async {
    try {
      final dir = await ensureMediaDir();
      final thumbDir = '${dir.path}${Platform.pathSeparator}thumbs';
      final raw = await _mediaProcessorChannel.invokeMapMethod<String, dynamic>(
        'extractVideoInfoAndThumbnails',
        <String, dynamic>{
          'sourcePath': sourcePath,
          'outputDir': thumbDir,
          'frameCount': frameCount,
        },
      );
      if (raw != null) {
        final durationMs = (raw['durationMs'] as num?)?.toInt() ?? 0;
        final w = (raw['width'] as num?)?.toDouble() ?? 16.0;
        final h = (raw['height'] as num?)?.toDouble() ?? 9.0;
        final thumbs = (raw['thumbnails'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(growable: false);
        return (
          durationMs: durationMs,
          thumbnails: thumbs,
          aspectRatio: h > 0 ? w / h : 16 / 9,
        );
      }
    } catch (_) {}

    // Respaldo leyendo duración directamente desde VideoPlayerController
    VideoPlayerController? ctrl;
    try {
      ctrl = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(sourcePath))
          : VideoPlayerController.file(File(sourcePath));
      await ctrl.initialize();
      final ms = ctrl.value.duration.inMilliseconds;
      final ratio =
          ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9;
      return (durationMs: ms, thumbnails: const <String>[], aspectRatio: ratio);
    } catch (_) {
      return (
        durationMs: 0,
        thumbnails: const <String>[],
        aspectRatio: 16 / 9,
      );
    } finally {
      await ctrl?.dispose();
    }
  }

  /// Recorta el video al rango [startMs, endMs] (máx. 30 s) y genera su miniatura.
  Future<
      ({
        String videoPath,
        String thumbnailPath,
        int durationSeconds,
        int sizeBytes,
      })?> trimAndOptimizeVideoFile({
    required String sourcePath,
    required int startMs,
    required int endMs,
  }) async {
    try {
      final dir = await ensureMediaDir();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final outVideo =
          '${dir.path}${Platform.pathSeparator}vid_trim_$stamp.mp4';
      final outThumb =
          '${dir.path}${Platform.pathSeparator}vid_thumb_$stamp.jpg';

      final raw = await _mediaProcessorChannel.invokeMapMethod<String, dynamic>(
        'trimAndOptimizeVideo',
        <String, dynamic>{
          'sourcePath': sourcePath,
          'outputPath': outVideo,
          'thumbnailOutputPath': outThumb,
          'startMs': startMs,
          'endMs': endMs,
        },
      );
      if (raw != null && raw['videoPath'] is String) {
        final vPath = raw['videoPath'] as String;
        final tPath = (raw['thumbnailPath'] as String?) ?? '';
        final durSec = (raw['durationSeconds'] as num?)?.toInt() ?? 1;
        final sizeBytes =
            (raw['sizeBytes'] as num?)?.toInt() ?? await File(vPath).length();
        return (
          videoPath: vPath,
          thumbnailPath: tPath,
          durationSeconds: durSec,
          sizeBytes: sizeBytes,
        );
      }
    } catch (_) {}
    return null;
  }

  void dispose() {
    _recorder?.dispose();
  }
}

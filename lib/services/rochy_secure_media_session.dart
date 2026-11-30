import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'media_and_auth_service.dart';
import 'rochy_cloud_sync_service.dart';
import 'rochy_protected_media.dart';
import 'rochy_secure_api.dart';

class RochySecureMediaSession {
  RochySecureMediaSession(this.api, this.media);
  final RochySecureApi api;
  final MediaAndAuthService media;
  final pending = <String>{};
  int uploaded = 0;
  final _cache = <String, String>{};
  SharedPreferences? _prefs;
  String get _indexKey =>
      'rochy_protected_media_${api.config.projectId}_${api.account.authorId}';

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_indexKey);
    if (raw != null) {
      _cache.addAll(Map<String, String>.from(jsonDecode(raw) as Map));
    }
  }

  String _basename(String source) {
    if (source.startsWith(RochyCloudSyncService.pendingMediaPrefix)) {
      return Uri.decodeComponent(
          source.substring(RochyCloudSyncService.pendingMediaPrefix.length));
    }
    return source.split(RegExp(r'[/\\]')).last;
  }

  String _mime(String path) => switch (path.split('.').last.toLowerCase()) {
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        'heic' => 'image/heic',
        'avif' => 'image/avif',
        'mp4' => 'video/mp4',
        'mov' => 'video/quicktime',
        'webm' => 'video/webm',
        'mp3' => 'audio/mpeg',
        'm4a' || 'aac' => 'audio/mp4',
        'ogg' || 'opus' => 'audio/ogg',
        'wav' => 'audio/wav',
        'flac' => 'audio/flac',
        'aif' || 'aiff' => 'audio/aiff',
        '3gp' => 'audio/3gpp',
        _ => 'application/octet-stream',
      };

  String _resolvedMime(List<int> bytes, String declared, String source) {
    if (RegExp(r'^(image|audio|video)/').hasMatch(declared)) {
      return declared.split(';').first;
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        String.fromCharCodes(bytes.sublist(1, 4)) == 'PNG') {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp') {
      final brand = String.fromCharCodes(bytes.sublist(8, 12));
      if (brand == 'avif' || brand == 'avis') return 'image/avif';
      if ({'heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'}.contains(brand)) {
        return 'image/heic';
      }
      if (brand == 'M4A ' || brand == 'M4B ') return 'audio/mp4';
      return brand == 'qt  ' ? 'video/quicktime' : 'video/mp4';
    }
    return _mime(source);
  }

  Future<String> upload(String source, String prefix) async {
    if (source.trim().isEmpty || source.startsWith('assets/')) return source;
    final cacheKey = sha256.convert(utf8.encode('$prefix:$source')).toString();
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey]!;
    final protected = RochyProtectedMedia(api.account, client: api.client);
    late List<int> bytes;
    var mime = _mime(source);
    if (RochyProtectedMedia.isProtected(source)) {
      final uri = Uri.parse(source);
      if (uri.host == api.config.storageBucket &&
          uri.pathSegments.single.startsWith('$prefix/')) {
        return source;
      }
      final response = await protected.response(source, api.config);
      bytes = response.bodyBytes;
      mime = response.headers['content-type'] ?? mime;
    } else if (source.startsWith('https://firebasestorage.googleapis.com/')) {
      final uri = Uri.parse(source);
      final bucket = uri.pathSegments.length > 2 ? uri.pathSegments[2] : '';
      if (bucket != api.config.storageBucket) return source;
      final response = await api.client
          .get(uri, headers: await protected.storageHeaders(api.config))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        throw const FirebaseSyncException(
            'No se pudo trasladar un archivo antiguo a su ubicación privada.');
      }
      bytes = response.bodyBytes;
      mime = response.headers['content-type'] ?? mime;
    } else if (source.startsWith('https://') || source.startsWith('http://')) {
      // Explicit external links remain external; device credentials never go
      // to arbitrary image/video hosts.
      return source;
    } else if (source.startsWith('data:')) {
      final data = Uri.parse(source).data!;
      bytes = data.contentAsBytes();
      mime = data.mimeType;
    } else {
      File? file;
      if (!kIsWeb) {
        final name = _basename(source);
        if (name.isNotEmpty &&
            name != '.' &&
            name != '..' &&
            !name.contains('/') &&
            !name.contains('\\') &&
            !name.contains(':')) {
          final dir = await media.ensureMediaDir();
          final recovered = File('${dir.path}${Platform.pathSeparator}$name');
          if (await FileSystemEntity.type(recovered.path, followLinks: false) ==
              FileSystemEntityType.file) {
            file = recovered;
          }
        }
      }
      if (file == null) {
        final marker = source
                .startsWith(RochyCloudSyncService.pendingMediaPrefix)
            ? source
            : '${RochyCloudSyncService.pendingMediaPrefix}${Uri.encodeComponent(_basename(source))}';
        pending.add(marker);
        return marker;
      }
      if (await file.length() > 100 * 1024 * 1024) {
        throw const FirebaseSyncException('El archivo supera los 100 MB.');
      }
      bytes = await file.readAsBytes();
      mime = _mime(file.path);
    }
    mime = _resolvedMime(bytes, mime, source);
    if (bytes.isEmpty ||
        bytes.length > 100 * 1024 * 1024 ||
        !RegExp(r'^(image|audio|video)/').hasMatch(mime)) {
      throw const FirebaseSyncException(
          'El archivo debe ser una foto, video o audio de hasta 100 MB.');
    }
    final object = '$prefix/${sha256.convert(bytes)}';
    final uri = Uri.https('firebasestorage.googleapis.com',
        '/v0/b/${api.config.storageBucket}/o', {'name': object});
    // Firebase's multipart protocol stores contentType as object metadata.
    // A raw body with only an HTTP Content-Type may leave a generic file type.
    final boundary = 'rochy_${sha256.convert(bytes)}';
    final body = BytesBuilder(copy: false)
      ..add(utf8.encode(
          '--$boundary\r\nContent-Type: application/json; charset=utf-8\r\n\r\n'
          '${jsonEncode({
            'name': object,
            'contentType': mime
          })}\r\n--$boundary\r\n'
          'Content-Type: $mime\r\n\r\n'))
      ..add(bytes)
      ..add(utf8.encode('\r\n--$boundary--'));
    final response = await api.client
        .post(
          uri,
          headers: {
            ...await protected.storageHeaders(api.config),
            'X-Goog-Upload-Protocol': 'multipart',
            'Content-Type': 'multipart/related; boundary=$boundary'
          },
          body: body.takeBytes(),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw FirebaseSyncException(
          'La subida sigue pendiente (${response.statusCode}). Se reintentará automáticamente.');
    }
    final reference =
        RochyProtectedMedia.reference(api.config.storageBucket, object);
    _cache[cacheKey] = reference;
    await _prefs!.setString(_indexKey, jsonEncode(_cache));
    uploaded++;
    return reference;
  }
}

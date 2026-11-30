import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'media_object_url.dart';
import 'rochy_account_service.dart';
import 'rochy_cloud_sync_service.dart';

final rochyProtectedMediaProvider = Provider((ref) {
  final account = ref.read(rochyAccountProvider);
  return RochyProtectedMedia(account, client: account.httpClient);
});

class ProtectedMediaPlayback {
  const ProtectedMediaPlayback(this.url, this.headers, this.release);
  final String url;
  final Map<String, String> headers;
  final void Function() release;
}

/// Opaque references identify objects, not publicly usable download links.
class RochyProtectedMedia {
  RochyProtectedMedia(this.account,
      {http.Client? client, Future<Directory> Function()? supportDirectory})
      : _client = client ?? account.httpClient,
        _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;
  final RochyAccountService account;
  final http.Client _client;
  final Future<Directory> Function() _supportDirectory;
  final _downloads = <String, Future<File>>{};
  final _prefetch = <String, FirebaseCoupleConfig>{};
  bool _prefetching = false;
  static bool isProtected(String source) =>
      source.startsWith('rochy-storage://');
  static String reference(String bucket, String object) =>
      'rochy-storage://$bucket/${Uri.encodeComponent(object)}';

  static Uri downloadUri(String source, FirebaseCoupleConfig config) {
    final uri = Uri.parse(source);
    if (uri.scheme != 'rochy-storage' ||
        uri.host != config.storageBucket ||
        uri.pathSegments.length != 1) {
      throw const RochyAccountException(
          'La referencia del archivo no pertenece a este proyecto.');
    }
    final object = uri.pathSegments.single;
    if (!(object.startsWith('profiles/') ||
            object.startsWith('secureCouples/')) ||
        object.split('/').any((p) => p == '.' || p == '..')) {
      throw const RochyAccountException(
          'La referencia del archivo no es válida.');
    }
    return Uri.parse(
        'https://firebasestorage.googleapis.com/v0/b/${uri.host}/o/${Uri.encodeComponent(object)}?alt=media');
  }

  Future<Map<String, String>> storageHeaders(
          FirebaseCoupleConfig config) async =>
      {
        'Authorization':
            'Firebase ${await account.idTokenFor(config.projectId)}',
      };

  Future<http.Response> response(
      String source, FirebaseCoupleConfig config) async {
    final uri = downloadUri(source, config);
    final response = await _client
        .get(uri, headers: await storageHeaders(config))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200 && response.statusCode != 206) {
      throw const RochyAccountException(
          'No se pudo acceder al archivo con este perfil.');
    }
    return response;
  }

  Future<Uint8List> bytes(String source, FirebaseCoupleConfig config) async {
    if (kIsWeb) return (await response(source, config)).bodyBytes;
    return (await _localFile(source, config)).readAsBytes();
  }

  /// Keep the canonical cloud reference in the notebook. The private app
  /// directory holds a second copy keyed by device, profile and object.
  Future<File> _localFile(String source, FirebaseCoupleConfig config) async {
    final uri = downloadUri(source, config);
    final uid = account.uid;
    final profile = account.authorId;
    if (uid == null || profile == null) {
      throw const RochyAccountException(
          'Vincula el dispositivo para abrir este archivo.');
    }
    final key = sha256
        .convert(utf8.encode('${config.projectId}:$uid:$profile:$source'))
        .toString();
    final job = _downloads.putIfAbsent(key, () async {
      final root = await _supportDirectory();
      final folder = Directory('${root.path}/rochy_offline');
      await folder.create(recursive: true);
      final file = File('${folder.path}/$key.media');
      if (await file.exists() && await file.length() > 0) return file;
      final request = http.Request('GET', uri)
        ..headers.addAll(await storageHeaders(config));
      final download =
          await _client.send(request).timeout(const Duration(seconds: 30));
      if (download.statusCode != 200) {
        await download.stream.listen(null).cancel();
        throw const RochyAccountException('No se pudo descargar este archivo.');
      }
      final temporary = File('${file.path}.partial');
      var received = 0;
      final output = temporary.openWrite();
      try {
        try {
          await for (final chunk
              in download.stream.timeout(const Duration(seconds: 30))) {
            received += chunk.length;
            if (received > 100 * 1024 * 1024) {
              throw const RochyAccountException(
                  'El archivo supera los 100 MB.');
            }
            output.add(chunk);
          }
          await output.flush();
        } finally {
          await output.close();
        }
        if (received == 0 ||
            (download.contentLength != null &&
                received != download.contentLength)) {
          throw const RochyAccountException('La descarga quedó incompleta.');
        }
        return await temporary.rename(file.path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
    });
    try {
      final file = await job;
      if (uid != account.uid || profile != account.authorId) {
        throw const RochyAccountException(
            'El perfil cambió durante la descarga.');
      }
      return file;
    } finally {
      if (identical(_downloads[key], job)) _downloads.remove(key);
    }
  }

  void saveForOffline(Iterable<String> sources, FirebaseCoupleConfig config) {
    if (kIsWeb) return;
    for (final source in sources.where(isProtected)) {
      _prefetch[source] = config;
    }
    if (!_prefetching && _prefetch.isNotEmpty) unawaited(_downloadQueue());
  }

  Future<void> prepareOffline(
    Iterable<String> sources,
    FirebaseCoupleConfig config,
    void Function(int completed, int total, int bytes, int failed) progress,
  ) async {
    final references = sources.where(isProtected).toSet();
    var completed = 0;
    var bytes = 0;
    var failed = 0;
    progress(completed, references.length, bytes, failed);
    for (final source in references) {
      try {
        bytes += await (await _localFile(source, config)).length();
      } catch (_) {
        failed++;
      }
      progress(++completed, references.length, bytes, failed);
    }
  }

  Future<void> _downloadQueue() async {
    _prefetching = true;
    final uid = account.uid;
    try {
      while (_prefetch.isNotEmpty && uid == account.uid) {
        final entry = _prefetch.entries.first;
        try {
          await _localFile(entry.key, entry.value);
        } catch (_) {
          // Opening the file or the next sync retries the download.
        } finally {
          _prefetch.remove(entry.key);
        }
      }
    } finally {
      _prefetching = false;
      if (uid != account.uid) _prefetch.clear();
    }
  }

  Future<ProtectedMediaPlayback> playback(
      String source, FirebaseCoupleConfig config) async {
    if (!kIsWeb) {
      final file = await _localFile(source, config);
      return ProtectedMediaPlayback(file.uri.toString(), const {}, () {});
    }
    // Browser video/audio elements cannot send an Authorization header. Fetch
    // with the device identity, then expose only an ephemeral same-device blob.
    final data = await response(source, config);
    final url = createMediaObjectUrl(data.bodyBytes,
        data.headers['content-type'] ?? 'application/octet-stream');
    return ProtectedMediaPlayback(
        url, const {}, () => revokeMediaObjectUrl(url));
  }
}

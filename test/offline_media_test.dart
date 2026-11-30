import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rochy/services/rochy_cloud_sync_service.dart';
import 'package:rochy/services/rochy_protected_media.dart';

import 'fixtures/device_identity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('concurrent photo and video readers download once and reopen offline',
      () async {
    const config = FirebaseCoupleConfig();
    final account = fixtureDevice();
    addTearDown(account.dispose);
    await account.initialize(
        projectId: config.projectId, apiKey: config.apiKey);
    await account.bindVerifiedProfile('samuel');
    final directory = await Directory.systemTemp.createTemp('rochy-offline');
    addTearDown(() => directory.delete(recursive: true));
    final source = RochyProtectedMedia.reference(config.storageBucket,
        'secureCouples/sala-5314/notebooks/sample/media/file');
    var requests = 0;
    final requestStarted = Completer<void>();
    final allowDownload = Completer<void>();
    final online = RochyProtectedMedia(account,
        supportDirectory: () async => directory,
        client: MockClient((request) async {
          requests++;
          expect(request.headers['authorization'], 'Firebase fixture-token');
          requestStarted.complete();
          await allowDownload.future;
          return http.Response.bytes([1, 2, 3, 4], 200);
        }));
    final photo = online.bytes(source, config);
    await requestStarted.future;
    final video = online.playback(source, config);
    allowDownload.complete();
    expect(await photo, [1, 2, 3, 4]);
    final local = await video;
    expect(
        await File.fromUri(Uri.parse(local.url)).readAsBytes(), [1, 2, 3, 4]);
    expect(requests, 1);

    final reopened = RochyProtectedMedia(account,
        supportDirectory: () async => directory,
        client: MockClient((_) async => throw http.ClientException('Offline')));
    expect(await reopened.bytes(source, config), [1, 2, 3, 4]);
    expect((await reopened.playback(source, config)).url, local.url);
    await account.bindVerifiedProfile('rochy');
    await expectLater(
        reopened.bytes(source, config), throwsA(isA<http.ClientException>()));
  });
}

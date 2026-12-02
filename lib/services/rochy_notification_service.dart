import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;
import '../models/bento_node.dart';

final rochyNotificationServiceProvider =
    Provider<RochyNotificationService>((ref) {
  return RochyNotificationService();
});

/// Notificaciones locales en Android/iOS para avisar al instante
/// cuando tu pareja agrega o actualiza recuerdos en la sala compartida.
class RochyNotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void> _reminderUpdates = Future.value();

  static bool get supportsDateReminders =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static const _datePrefix = 'us-date:';

  Future<void> reconcileDateReminders(
      Iterable<(String, CountdownPayload)> dates) {
    if (!supportsDateReminders) return Future.value();
    final snapshot = dates.toList(growable: false);
    _reminderUpdates = _reminderUpdates.then((_) async {
      try {
        await ensureInitialized();
        if (!_initialized) return;
        final now = DateTime.now();
        final upcoming = [
          for (final (key, date) in snapshot)
            for (final time in date.futureReminders(now)) (key, time),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        final wanted = <int, (String, DateTime)>{};
        for (final (key, time) in upcoming.take(50)) {
          final payload = '$_datePrefix$key:${time.millisecondsSinceEpoch}';
          var id = 0;
          for (final unit in payload.codeUnits) {
            id = ((id * 31) + unit) & 0x3fffffff;
          }
          id += 100000;
          while (wanted.containsKey(id)) {
            id++;
          }
          wanted[id] = (payload, time);
        }
        final pending = await _plugin.pendingNotificationRequests();
        for (final request in pending) {
          if (request.payload?.startsWith(_datePrefix) != true) continue;
          if (wanted[request.id]?.$1 == request.payload) {
            wanted.remove(request.id);
          } else {
            await _plugin.cancel(request.id);
          }
        }
        for (final entry in wanted.entries) {
          await _plugin.zonedSchedule(
            entry.key,
            'Fecha especial en US',
            'Abre tu cuaderno para verla.',
            tz.TZDateTime.from(entry.value.$2, tz.UTC),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                  'us_special_dates', 'Fechas especiales',
                  importance: Importance.high),
              iOS: DarwinNotificationDetails(),
            ),
            payload: entry.value.$1,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      } catch (_) {
        debugPrint('US: no se pudieron actualizar los recordatorios.');
      }
    });
    return _reminderUpdates;
  }

  static const String _channelId = 'rochy_couple_updates';
  static const String _channelName = 'Cambios de tu pareja';
  static const String _channelDesc =
      'Avisos cuando tu pareja agrega o edita tarjetas en US.';

  Future<void> ensureInitialized({bool requestPermission = false}) async {
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        const androidInit =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        const iosInit = DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );
        await _plugin.initialize(
          const InitializationSettings(
            android: androidInit,
            iOS: iosInit,
          ),
        );
        _initialized = true;
      }

      if (requestPermission) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();

        final iosImpl = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
    } on MissingPluginException {
      // Entorno sin canal nativo.
    } catch (_) {}
  }

  Future<void> showPartnerChangeNotification({
    required String partnerName,
    required int addedNodes,
    required int updatedNodes,
    String? roomLabel,
  }) async {
    if (kIsWeb) return;
    try {
      await ensureInitialized();
      final who = partnerName.trim().isEmpty ? 'Tu pareja' : partnerName.trim();

      final String body;
      if (addedNodes > 0 && updatedNodes > 0) {
        body =
            'Agregó $addedNodes recuerdo(s) nuevo(s) y actualizó $updatedNodes en su cuaderno compartido.';
      } else if (addedNodes > 0) {
        body = addedNodes == 1
            ? 'Agregó un recuerdo nuevo en su cuaderno compartido.'
            : 'Agregó $addedNodes recuerdos nuevos en su cuaderno compartido.';
      } else if (updatedNodes > 0) {
        body = updatedNodes == 1
            ? 'Editó o respondió una tarjeta en su cuaderno compartido.'
            : 'Actualizó $updatedNodes tarjetas en su cuaderno compartido.';
      } else {
        body = 'Hizo un cambio en su espacio compartido de US.';
      }

      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        ticker: 'US',
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final notificationId =
          DateTime.now().millisecondsSinceEpoch.remainder(100000);
      await _plugin.show(
        notificationId,
        '$who actualizó US ♥',
        body,
        const NotificationDetails(android: androidDetails, iOS: iosDetails),
      );
    } on MissingPluginException {
      // Ignorado sin canal nativo.
    } catch (_) {}
  }
}

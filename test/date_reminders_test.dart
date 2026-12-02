import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rochy/models/bento_node.dart';
import 'package:rochy/services/rochy_notification_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('reconciling a date schedules once and clears only its own alert',
      () async {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger = binding.defaultBinaryMessenger;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final requests = <int, Map<String, dynamic>>{
      21: {'id': 21, 'title': 'Pareja', 'body': null, 'payload': null},
    };
    var schedules = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'initialize':
          return true;
        case 'pendingNotificationRequests':
          return requests.values.toList();
        case 'zonedSchedule':
          final values = Map<String, dynamic>.from(args as Map);
          requests[values['id'] as int] = values;
          schedules++;
        case 'cancel':
          requests.remove((args as Map)['id']);
      }
      return null;
    });
    final service = RochyNotificationService();
    final date = CountdownPayload(
        title: 'Privado',
        subtitle: '',
        targetDate: DateTime.now().add(const Duration(days: 10)),
        reminderDaysBefore: 1);
    await service.reconcileDateReminders([('book/date', date)]);
    await service.reconcileDateReminders([('book/date', date)]);
    expect(schedules, 1);
    expect(requests.values.last['title'], 'Fecha especial en US');
    await service.reconcileDateReminders([]);
    expect(requests.keys, [21]);
  });

  test('yearly reminders use the configured local time and survive reload', () {
    final original = CountdownPayload(
      title: 'Aniversario',
      subtitle: '',
      targetDate: DateTime(2024, 2, 29),
      repeatYearly: true,
      reminderDaysBefore: 7,
      reminderMinuteOfDay: 8 * 60 + 30,
    );
    final saved = CountdownPayload.fromJson(original.toJson());
    final now = DateTime(2027, 2, 21, 9);
    expect(saved.nextOccurrence(now), DateTime(2027, 2, 28));
    expect(saved.futureReminders(now).first, DateTime(2028, 2, 22, 8, 30));
  });

  test('old date cards and expired one-off dates have no pending reminder', () {
    final date = CountdownPayload(
      title: 'Viaje',
      subtitle: '',
      targetDate: DateTime(2026, 12, 10),
      reminderDaysBefore: 1,
    );
    expect(date.futureReminders(DateTime(2026, 12, 8)).single,
        DateTime(2026, 12, 9, 9));
    expect(date.futureReminders(DateTime(2026, 12, 10)), isEmpty);
    final old =
        CountdownPayload.fromJson(date.toJson()..remove('reminderDaysBefore'));
    expect(old.futureReminders(DateTime(2026, 12, 8)), isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:rochy/models/bento_node.dart';
import 'package:rochy/providers/bento_canvas_provider.dart';
import 'package:rochy/views/notebook_calendar_view.dart';

import 'fixtures/bento_samples.dart';

void main() {
  test('calendar includes dated plans and cross-year reminders, with privacy',
      () {
    final now = DateTime(2026, 12, 2);
    final date = sampleAllCardTypes()
        .firstWhere((node) => node.type == BentoNodeType.countdown)
        .copyWith(
          payload: CountdownPayload(
            title: 'Aniversario',
            subtitle: '',
            targetDate: DateTime(2024, 1, 2),
            repeatYearly: true,
            reminderDaysBefore: 7,
          ),
        );
    final planPayload = PlanTicketPayload.fromJson(
      PlanTicketPayload(
        title: 'Viaje',
        calendarDate: DateTime(2026, 12, 25),
      ).toJson(),
    );
    final plan = date.copyWith(
        id: 'plan', type: BentoNodeType.planTicket, payload: planPayload);
    final base = LocalBentoRepository().loadEntity();
    final canvas = BentoCanvasState(notebooks: [
      RochyNotebook(
        entity: base.copyWith(
            id: 'shared', sharingMode: NotebookSharingMode.sharedViewOnly),
        nodes: [
          date,
          plan,
          plan.copyWith(id: 'secret', isSurprise: true, authorId: 'rochy'),
        ],
      ),
      RochyNotebook(
        entity: base.copyWith(
            id: 'private',
            sharingMode: NotebookSharingMode.privateOnly,
            ownerAuthorId: 'rochy'),
        nodes: [plan.copyWith(id: 'private-plan')],
      ),
    ], activeNotebookId: 'shared');

    final december = notebookCalendarEntries(canvas, now, now);
    expect(december.map((entry) => (entry.node.id, entry.kind, entry.date)), [
      ('plan', CalendarEntryKind.plan, DateTime(2026, 12, 25)),
      (date.id, CalendarEntryKind.reminder, DateTime(2026, 12, 26, 9)),
    ]);
    final january = notebookCalendarEntries(canvas, DateTime(2027, 1), now);
    expect(january.single.date, DateTime(2027, 1, 2));
    expect(january.single.kind, CalendarEntryKind.date);
  });
}

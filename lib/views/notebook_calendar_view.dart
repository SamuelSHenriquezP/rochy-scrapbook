import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/bento_node.dart';
import '../providers/bento_canvas_provider.dart';
import '../theme/rochy_theme.dart';
import '../widgets/staggered_bento_grid.dart';

enum CalendarEntryKind {
  date('Fecha especial', Icons.favorite_border_rounded),
  plan('Plan', Icons.confirmation_number_outlined),
  reminder('Recordatorio', Icons.notifications_none_rounded);

  const CalendarEntryKind(this.label, this.icon);
  final String label;
  final IconData icon;

  Color color(RochyThemeData theme) => switch (this) {
        date => theme.terracotta,
        plan => theme.sage,
        reminder => theme.espresso,
      };
}

typedef CalendarEntry = ({
  DateTime date,
  CalendarEntryKind kind,
  BentoEntity notebook,
  BentoNode node,
});

List<CalendarEntry> notebookCalendarEntries(
    BentoCanvasState canvas, DateTime month, DateTime now) {
  final first = DateTime(month.year, month.month);
  final next = DateTime(month.year, month.month + 1);
  final entries = <CalendarEntry>[];
  for (final book in canvas.visibleNotebooks) {
    for (final node in book.nodes) {
      if (canvas.isHiddenSurpriseForViewer(node)) continue;
      void add(DateTime date, CalendarEntryKind kind) {
        if (!date.isBefore(first) && date.isBefore(next)) {
          entries
              .add((date: date, kind: kind, notebook: book.entity, node: node));
        }
      }

      switch (node.payload) {
        case final CountdownPayload payload:
          final original = DateUtils.dateOnly(payload.targetDate);
          final occurrences = payload.repeatYearly
              ? [
                  for (final year in [first.year, first.year + 1])
                    if (year >= original.year) payload.occurrenceIn(year),
                ]
              : [original];
          for (final occurrence in occurrences) {
            add(occurrence, CalendarEntryKind.date);
            final reminder = payload.reminderFor(occurrence);
            if (reminder != null && reminder.isAfter(now)) {
              add(reminder, CalendarEntryKind.reminder);
            }
          }
        case PlanTicketPayload(:final calendarDate?):
          add(DateUtils.dateOnly(calendarDate), CalendarEntryKind.plan);
        default:
          break;
      }
    }
  }
  return entries..sort((a, b) => a.date.compareTo(b.date));
}

class NotebookCalendarView extends ConsumerStatefulWidget {
  const NotebookCalendarView({super.key});

  @override
  ConsumerState<NotebookCalendarView> createState() =>
      _NotebookCalendarViewState();
}

class _NotebookCalendarViewState extends ConsumerState<NotebookCalendarView> {
  static const _months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  DateTime _selected = DateUtils.dateOnly(DateTime.now());
  bool _monthAgenda = false;

  void _changeMonth(int delta) {
    final month = DateTime(_selected.year, _selected.month + delta);
    final today = DateTime.now();
    setState(() => _selected = DateUtils.isSameMonth(month, today)
        ? DateUtils.dateOnly(today)
        : month);
  }

  void _openCard(CalendarEntry entry) {
    final canvas = ref.read(bentoCanvasProvider);
    final book = canvas.visibleNotebooks
        .where((book) => book.entity.id == entry.notebook.id)
        .firstOrNull;
    final node =
        book?.nodes.where((node) => node.id == entry.node.id).firstOrNull;
    if (book == null ||
        node == null ||
        canvas.isHiddenSurpriseForViewer(node)) {
      return;
    }
    ref.read(bentoCanvasProvider.notifier).switchNotebook(book.entity.id);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context) => Consumer(builder: (context, ref, _) {
        final current = ref.watch(bentoCanvasProvider);
        final updated = current.visibleNotebooks
            .where((book) => book.entity.id == entry.notebook.id)
            .firstOrNull
            ?.nodes
            .where((node) => node.id == entry.node.id)
            .firstOrNull;
        if (updated == null || current.isHiddenSurpriseForViewer(updated)) {
          return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Tarjeta no disponible.'));
        }
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: buildPolymorphicBentoCard(
                node: updated,
                theme: ref.watch(activeRochyThemeProvider),
                showPaperGrain: current.showPaperGrain,
              ),
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canvas = ref.watch(bentoCanvasProvider);
    final theme = ref.watch(activeRochyThemeProvider);
    final today = DateUtils.dateOnly(DateTime.now());
    final entries = notebookCalendarEntries(canvas, _selected, DateTime.now());
    final month = DateTime(_selected.year, _selected.month);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final offset = month.weekday - 1;
    final marked = <int, Set<CalendarEntryKind>>{};
    for (final entry in entries) {
      (marked[entry.date.day] ??= {}).add(entry.kind);
    }
    final visible = _monthAgenda
        ? entries
        : entries.where((entry) => DateUtils.isSameDay(entry.date, _selected));

    return CustomScrollView(
      key: const PageStorageKey('notebook-calendar'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 104),
          sliver: SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text('Calendario',
                              style: RochyTypography.brandTitle(
                                  theme.inkPrimary))),
                      TextButton(
                        onPressed: () => setState(() {
                          _selected = today;
                          _monthAgenda = false;
                        }),
                        child: const Text('Hoy'),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Card(
                      margin: EdgeInsets.zero,
                      color: theme.ivorySurface,
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 8),
                        child: Column(children: [
                          Row(children: [
                            IconButton(
                              tooltip: 'Mes anterior',
                              icon: const Icon(Icons.chevron_left_rounded),
                              onPressed: () => _changeMonth(-1),
                            ),
                            Expanded(
                                child: Text(
                                    '${_months[month.month - 1]} ${month.year}',
                                    textAlign: TextAlign.center,
                                    style: RochyTypography.cardSerifTitle(
                                        theme.inkPrimary))),
                            IconButton(
                              tooltip: 'Mes siguiente',
                              icon: const Icon(Icons.chevron_right_rounded),
                              onPressed: () => _changeMonth(1),
                            ),
                          ]),
                          Row(children: [
                            for (final label in const [
                              'L',
                              'M',
                              'X',
                              'J',
                              'V',
                              'S',
                              'D'
                            ])
                              Expanded(
                                  child: Center(
                                      child: Text(label,
                                          style: TextStyle(
                                              color: theme.inkSecondary,
                                              fontSize: 12)))),
                          ]),
                          const SizedBox(height: 6),
                          for (var i = 0; i < offset + days; i += 7)
                            Row(children: [
                              for (var j = 0; j < 7; j++)
                                Expanded(
                                    child:
                                        i + j >= offset && i + j < offset + days
                                            ? _dayButton(
                                                i + j - offset + 1,
                                                today,
                                                marked[i + j - offset + 1],
                                                theme)
                                            : const SizedBox.shrink()),
                            ]),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 12, runSpacing: 5, children: [
                      for (final kind in CalendarEntryKind.values)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(kind.icon, size: 15, color: kind.color(theme)),
                          const SizedBox(width: 4),
                          Text(kind.label,
                              style: TextStyle(
                                  color: theme.inkSecondary, fontSize: 12)),
                        ]),
                    ]),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                          label: const Text('Día'),
                          selected: !_monthAgenda,
                          onSelected: (_) =>
                              setState(() => _monthAgenda = false)),
                      ChoiceChip(
                          label: const Text('Agenda del mes'),
                          selected: _monthAgenda,
                          onSelected: (_) =>
                              setState(() => _monthAgenda = true)),
                    ]),
                    const SizedBox(height: 12),
                    Text(
                        _monthAgenda
                            ? _months[month.month - 1]
                            : '${_selected.day} de ${_months[month.month - 1].toLowerCase()}',
                        style:
                            RochyTypography.cardSerifTitle(theme.inkPrimary)),
                    if (visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                            _monthAgenda
                                ? 'Sin eventos este mes.'
                                : 'Sin eventos para este día.',
                            style: TextStyle(color: theme.inkSecondary)),
                      ),
                    for (final entry in visible)
                      ListTile(
                        leading: Icon(entry.kind.icon,
                            color: entry.kind.color(theme)),
                        title: Text(entry.node.displayTitle),
                        subtitle: Text([
                          if (_monthAgenda)
                            '${entry.date.day}/${entry.date.month}',
                          if (entry.kind == CalendarEntryKind.reminder)
                            TimeOfDay.fromDateTime(entry.date).format(context),
                          entry.kind.label,
                          entry.notebook.name,
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openCard(entry),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayButton(int day, DateTime today, Set<CalendarEntryKind>? marked,
      RochyThemeData theme) {
    final date = DateTime(_selected.year, _selected.month, day);
    final selected = DateUtils.isSameDay(_selected, date);
    final isToday = DateUtils.isSameDay(today, date);
    void selectDate() => setState(() {
          _selected = date;
          _monthAgenda = false;
        });
    return Semantics(
      label: [
        '$day de ${_months[date.month - 1].toLowerCase()}',
        if (isToday) 'Hoy',
        if (marked != null) ...marked.map((kind) => kind.label),
      ].join(', '),
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: selectDate,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: selectDate,
        child: Container(
          margin: const EdgeInsets.all(2),
          constraints: const BoxConstraints(minHeight: 42),
          decoration: BoxDecoration(
            color: selected ? theme.sandSurface : null,
            border: isToday || selected
                ? Border.all(color: theme.brandAccent)
                : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('$day',
                style: TextStyle(
                    color: theme.inkPrimary,
                    fontWeight: selected || isToday
                        ? FontWeight.bold
                        : FontWeight.normal)),
            SizedBox(
                height: 8,
                child:
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (marked != null)
                    for (final kind in marked)
                      Container(
                          width: 4,
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                              color: kind.color(theme),
                              shape: BoxShape.circle)),
                ])),
          ]),
        ),
      ),
    );
  }
}

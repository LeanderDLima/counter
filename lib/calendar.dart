import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_view.dart';
import 'store.dart';
import 'theme.dart';
import 'platform.dart';

class CalEvent {
  const CalEvent(this.card, this.when, this.label, this.color);
  final CardItem card;
  final DateTime when;
  final String label;
  final Color color;
}

/// Everything with a date: tickets, expiring points and gift cards,
/// renewals, due dates and ID expiry.
List<CalEvent> calendarEvents(Store s) {
  final out = <CalEvent>[];
  for (final c in s.cards) {
    void add(String key, String label, [Color? col]) {
      final d = c.date(key);
      if (d != null) out.add(CalEvent(c, d, label, col ?? c.main));
    }

    switch (c.type) {
      case 'ticket':
        add('when', c.name);
        break;
      case 'points':
        add('expiry', '${c.name} points expire', Pal.warn);
        break;
      case 'gift':
        add('expiry', '${c.name} expires', Pal.warn);
        break;
      case 'member':
        add('renews', '${c.name} renews');
        break;
      case 'id':
        add('due', '${c.name}${c.s('dueLabel').isEmpty ? '' : ': ${c.s('dueLabel')}'} due', Pal.warn);
        add('idExpiry', '${c.name} card expires', Pal.warn);
        break;
    }
  }
  out.sort((a, b) => a.when.compareTo(b.when));
  return out;
}

class CalendarStrip extends StatefulWidget {
  const CalendarStrip({super.key, required this.store});
  final Store store;

  @override
  State<CalendarStrip> createState() => _CalendarStripState();
}

class _CalendarStripState extends State<CalendarStrip> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _day;
  bool _open = true;

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final events = calendarEvents(store);
    final today = DateTime.now();
    final first = _month;
    final lead = first.weekday - 1; // Monday first
    final days = DateTime(first.year, first.month + 1, 0).day;
    final cells = lead + days;
    final rows = (cells / 7).ceil();
    const months = [
      'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
      'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER',
    ];
    final selected = _day;
    final dayEvents = selected == null ? <CalEvent>[] : events.where((e) => _same(e.when, selected)).toList();
    final upcoming = events.where((e) => !e.when.isBefore(DateTime(today.year, today.month, today.day))).take(3).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(Round.panel),
        border: Border.all(color: Pal.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          GestureDetector(
            onTap: () => setState(() => _open = !_open),
            child: Row(children: [
              Text('${months[first.month - 1]} ${first.year}', style: pixel(10, color: Colors.white)),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: const Icon(Icons.expand_more_rounded, size: 18, color: Pal.muted),
              ),
            ]),
          ),
          const Spacer(),
          if (_open) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              icon: const Icon(Icons.chevron_left_rounded, color: Pal.muted),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              icon: const Icon(Icons.chevron_right_rounded, color: Pal.muted),
            ),
          ],
        ]),
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_open
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      upcoming.isEmpty
                          ? 'NOTHING COMING UP'
                          : upcoming.map((e) => '${dateLabel(e.when).toUpperCase()} ${e.label.toUpperCase()}').join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixel(8, color: Pal.muted)),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SizedBox(height: 6),
                  Row(children: [
                    for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                      Expanded(child: Center(child: Text(d, style: pixel(8, color: Pal.faint)))),
                  ]),
                  const SizedBox(height: 6),
                  for (var r = 0; r < rows; r++)
                    Row(children: [
                      for (var c = 0; c < 7; c++)
                        Expanded(child: Builder(builder: (context) {
                          final n = r * 7 + c - lead + 1;
                          if (n < 1 || n > days) return const SizedBox(height: 42);
                          final date = DateTime(first.year, first.month, n);
                          final evs = events.where((e) => _same(e.when, date)).toList();
                          final isToday = _same(date, today);
                          final isSel = selected != null && _same(date, selected);
                          return GestureDetector(
                            onTap: () {
                              buzz('tick');
                              setState(() => _day = isSel ? null : date);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              height: 42,
                              margin: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: isSel ? store.tint : (evs.isNotEmpty ? Pal.surface2 : Colors.transparent),
                                borderRadius: BorderRadius.circular(Round.tile),
                                border: isToday ? Border.all(color: Colors.white, width: 1.5) : null,
                              ),
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Text('$n',
                                    style: mono(20,
                                        color: isSel
                                            ? onColor(store.tint)
                                            : (date.isBefore(DateTime(today.year, today.month, today.day))
                                                ? Pal.faint
                                                : Colors.white))),
                                const SizedBox(height: 2),
                                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  for (final e in evs.take(3))
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      color: isSel ? onColor(store.tint) : e.color,
                                    ),
                                ]),
                              ]),
                            ),
                          );
                        })),
                    ]),
                  if (selected != null) ...[
                    const SizedBox(height: 8),
                    if (dayEvents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('NOTHING ON ${dateLabel(selected).toUpperCase()}', style: pixel(8, color: Pal.muted)),
                      ),
                    for (final e in dayEvents)
                      InkWell(
                        onTap: () => openCard(context, store, e.card),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
                          child: Row(children: [
                            Container(width: 10, height: 10, color: e.color),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(e.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ui(15, weight: FontWeight.w700, color: Colors.white)),
                            ),
                            if (e.card.type == 'ticket')
                              Text(clockLabel(e.when), style: mono(20, color: Pal.muted)),
                            const Icon(Icons.chevron_right_rounded, color: Pal.faint, size: 18),
                          ]),
                        ),
                      ),
                  ],
                ]),
        ),
      ]),
    );
  }
}

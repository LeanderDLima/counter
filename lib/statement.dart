import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editions.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart';
import 'platform.dart';

// ---------------------------------------------------------------------------
// The monthly statement: a long receipt for last month, worked out on the
// phone from what you already did in COUNTER.
// ---------------------------------------------------------------------------

const _ink = Color(0xFF16141A);
const _faded = Color(0xFF7A746B);

const _monthsLong = [
  'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
  'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER',
];

/// The month before this one.
DateTime lastMonth() {
  final n = DateTime.now();
  return DateTime(n.year, n.month - 1);
}

bool _inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;

/// Shows at the counter in month [m].
int showsIn(Store s, DateTime m) =>
    s.usage.where((e) => _inMonth(DateTime.fromMillisecondsSinceEpoch(e.value), m)).length;

/// Early in a month with something to report: Today offers last month's statement.
bool statementReady(Store s) => DateTime.now().day <= 7 && showsIn(s, lastMonth()) > 0;

void openStatement(BuildContext context, Store store, [DateTime? month]) {
  buzz('click');
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _StatementPage(store: store, month: month ?? lastMonth()),
  ));
}

class _StatementPage extends StatefulWidget {
  const _StatementPage({required this.store, required this.month});
  final Store store;
  final DateTime month;

  @override
  State<_StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<_StatementPage> {
  late DateTime _m = widget.month;

  Store get store => widget.store;

  Widget _row(String l, String r, {bool strong = false, String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Flexible(
              child: Text(l.toUpperCase(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(strong ? 24 : 20, color: _ink)),
            ),
            const Expanded(child: _Leader()),
            Text(r.toUpperCase(), style: mono(strong ? 24 : 20, color: _ink)),
          ]),
          if (sub != null) Text(sub.toUpperCase(), style: mono(15, color: _faded)),
        ]),
      );

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text('-- $t --', textAlign: TextAlign.center, style: mono(18, color: _faded)),
      );

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final prev = DateTime(m.year, m.month - 1);
    final uses = store.usage.where((e) => _inMonth(DateTime.fromMillisecondsSinceEpoch(e.value), m)).toList();
    final total = uses.length;
    final before = showsIn(store, prev);
    final byCard = <CardItem, int>{};
    for (final e in uses) {
      byCard[e.key] = (byCard[e.key] ?? 0) + 1;
    }
    final top = byCard.entries.toList()..sort((a, b) => b.value - a.value);
    final weekday = List<int>.filled(7, 0);
    for (final e in uses) {
      weekday[DateTime.fromMillisecondsSinceEpoch(e.value).weekday - 1]++;
    }
    final busiest = total == 0 ? -1 : weekday.indexOf(weekday.reduce(math.max));
    var spent = 0.0;
    for (final c in store.all.where((c) => c.type == 'gift')) {
      final l = c.data['spends'];
      if (l is! List) continue;
      for (final s in l.whereType<Map>()) {
        final t = (s['t'] as num?)?.toInt();
        if (t != null && _inMonth(DateTime.fromMillisecondsSinceEpoch(t), m)) {
          spent += (s['a'] as num?)?.toDouble() ?? 0;
        }
      }
    }
    final tickets = store.all.where((c) {
      final w = c.date('when');
      return c.type == 'ticket' && w != null && _inMonth(w, m);
    }).toList()
      ..sort((a, b) => a.date('when')!.compareTo(b.date('when')!));
    final added = store.all.where((c) => _inMonth(DateTime.fromMillisecondsSinceEpoch(c.created), m)).length;
    final shownEver = totalShows(store);
    final next = editionUnlock.entries.where((e) => e.value > shownEver).toList();
    final now = DateTime.now();
    final canNext = DateTime(m.year, m.month + 1).isBefore(DateTime(now.year, now.month + 1));

    return Scaffold(
      backgroundColor: Pal.bg,
      appBar: AppBar(
        backgroundColor: Pal.bg,
        title: Text('STATEMENT', style: pixel(13)),
        actions: [
          IconButton(
            tooltip: 'Month before',
            onPressed: () => setState(() => _m = prev),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Month after',
            onPressed: canNext ? () => setState(() => _m = DateTime(m.year, m.month + 1)) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          ClipPath(
            clipper: const _Torn(),
            child: Container(
              color: paperOf(store),
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 30),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('COUNTER', textAlign: TextAlign.center, style: pixel(16, color: _ink)),
                Text('MONTHLY STATEMENT', textAlign: TextAlign.center, style: mono(20, color: _ink)),
                Text('${_monthsLong[m.month - 1]} ${m.year}',
                    textAlign: TextAlign.center, style: mono(26, color: _ink)),
                Text('NO. ${m.year}${two(m.month)}-${two(total % 100)}',
                    textAlign: TextAlign.center, style: mono(15, color: _faded)),
                const SizedBox(height: 10),
                const _Rule(),
                _head('AT THE COUNTER'),
                _row('Times shown', '$total', strong: true,
                    sub: before == 0
                        ? null
                        : total >= before
                            ? '${total - before} more than ${_monthsLong[prev.month - 1].toLowerCase()}'
                            : '${before - total} fewer than ${_monthsLong[prev.month - 1].toLowerCase()}'),
                if (busiest >= 0) _row('Busiest day', daysShort[busiest]),
                if (added > 0) _row('Cards added', '$added'),
                if (top.isNotEmpty) ...[
                  _head('MOST USED'),
                  for (final e in top.take(3)) _row(e.key.name, '${e.value}×'),
                ],
                if (spent > 0) ...[
                  _head('GIFT CARDS'),
                  _row('Spent', '$currencyLabel ${fmtNum(spent)}'),
                ],
                if (tickets.isNotEmpty) ...[
                  _head('NIGHTS OUT'),
                  for (final c in tickets) _row(c.name, '${c.date('when')!.day} ${monthsShort[c.date('when')!.month - 1]}'),
                ],
                if (store.flag('unlockEditions')) ...[
                  _head('EDITIONS'),
                  _row('Shown ever', '$shownEver'),
                  if (next.isNotEmpty)
                    _row('Next: ${next.first.key}', '${next.first.value - shownEver} to go')
                  else
                    _row('All editions', 'open'),
                ],
                const SizedBox(height: 10),
                const _Rule(),
                const SizedBox(height: 10),
                if (total == 0)
                  Text('A QUIET MONTH. NOTHING SHOWN.', textAlign: TextAlign.center, style: mono(18, color: _ink)),
                Text('WORKED OUT ON THIS PHONE', textAlign: TextAlign.center, style: mono(16, color: _faded)),
                Text('NOTHING LEFT IT', textAlign: TextAlign.center, style: mono(16, color: _faded)),
                const SizedBox(height: 8),
                Text('* THANK YOU *', textAlign: TextAlign.center, style: mono(20, color: _ink)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _Leader extends StatelessWidget {
  const _Leader();

  @override
  Widget build(BuildContext context) => SizedBox(height: 14, child: CustomPaint(painter: _LeaderPainter()));
}

class _LeaderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = _faded;
    for (var x = 4.0; x < size.width - 4; x += 7) {
      canvas.drawRect(Rect.fromLTWH(x, size.height - 4, 2.5, 2.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _LeaderPainter old) => false;
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Text('=' * 40,
      maxLines: 1, overflow: TextOverflow.clip, style: mono(16, color: _faded));
}

class _Torn extends CustomClipper<Path> {
  const _Torn();

  @override
  Path getClip(Size size) {
    const tooth = 10.0, depth = 7.0;
    final p = Path()..moveTo(0, depth);
    for (var x = 0.0; x < size.width; x += tooth) {
      p.lineTo(x + tooth / 2, 0);
      p.lineTo(math.min(x + tooth, size.width), depth);
    }
    p.lineTo(size.width, size.height - depth);
    for (var x = size.width; x > 0; x -= tooth) {
      p.lineTo(x - tooth / 2, size.height);
      p.lineTo(math.max(x - tooth, 0), size.height - depth);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant _Torn old) => false;
}

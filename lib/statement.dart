import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editions.dart';
import 'sharepic.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart';
import 'platform.dart';
import 'widgets.dart' show BigButton;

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

/// Around new year (20 December to 7 January) Today offers the whole year:
/// the year to show, or null.
int? yearReady(Store s) {
  final n = DateTime.now();
  final y = n.month == 12 && n.day >= 20 ? n.year : (n.month == 1 && n.day <= 7 ? n.year - 1 : null);
  if (y == null) return null;
  return s.usage.any((e) => DateTime.fromMillisecondsSinceEpoch(e.value).year == y) ? y : null;
}

/// Shows at the counter in month [m].
int showsIn(Store s, DateTime m) =>
    s.usage.where((e) => _inMonth(DateTime.fromMillisecondsSinceEpoch(e.value), m)).length;

/// Early in a month with something to report: Today offers last month's statement.
bool statementReady(Store s) => DateTime.now().day <= 7 && showsIn(s, lastMonth()) > 0;

/// The whole of [year] as one receipt (this year, if not given).
void openYear(BuildContext context, Store store, [int? year]) {
  buzz('click');
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _StatementPage(store: store, month: DateTime(year ?? DateTime.now().year, 12), year: true),
  ));
}

void openStatement(BuildContext context, Store store, [DateTime? month]) {
  buzz('click');
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => _StatementPage(store: store, month: month ?? lastMonth()),
  ));
}

class _StatementPage extends StatefulWidget {
  const _StatementPage({required this.store, required this.month, this.year = false});
  final Store store;

  /// The whole year instead of one month.
  final bool year;
  final DateTime month;

  @override
  State<_StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<_StatementPage> {
  late DateTime _m = widget.month;
  late bool _year = widget.year;

  bool _within(DateTime d, DateTime m) => _year ? d.year == m.year : _inMonth(d, m);

  Store get store => widget.store;

  Widget _row(String l, String r, {bool strong = false, String? sub}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // the value always ends at the right edge; dots fill what's left
          LayoutBuilder(builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.66),
              child: Text(l.toUpperCase(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(strong ? 24 : 20, color: _ink)),
            ),
            const Expanded(child: _Leader()),
            Text(r.toUpperCase(), style: mono(strong ? 24 : 20, color: _ink)),
          ])),
          if (sub != null) Text(sub.toUpperCase(), style: mono(15, color: _faded)),
        ]),
      );

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text('-- $t --', textAlign: TextAlign.center, style: mono(18, color: _faded)),
      );

  /// The receipt itself. For a picture, [nums] off prints # for every figure
  /// and [names] off leaves out where and what.
  Widget _paper({bool nums = true, bool names = true}) {
    final m = _m;
    final prev = _year ? DateTime(m.year - 1, m.month) : DateTime(m.year, m.month - 1);
    final uses = store.usage.where((e) => _within(DateTime.fromMillisecondsSinceEpoch(e.value), m)).toList();
    final total = uses.length;
    final before = store.usage.where((e) => _within(DateTime.fromMillisecondsSinceEpoch(e.value), prev)).length;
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
        if (t != null && _within(DateTime.fromMillisecondsSinceEpoch(t), m)) {
          spent += (s['a'] as num?)?.toDouble() ?? 0;
        }
      }
    }
    final tickets = store.all.where((c) {
      final w = c.date('when');
      return c.type == 'ticket' && w != null && _within(w, m);
    }).toList()
      ..sort((a, b) => a.date('when')!.compareTo(b.date('when')!));
    final added = store.all.where((c) => _within(DateTime.fromMillisecondsSinceEpoch(c.created), m)).length;
    final shownEver = totalShows(store);
    final next = editionUnlock.entries.where((e) => e.value > shownEver).toList();
    final months = List<int>.filled(12, 0);
    if (_year) {
      for (final e in uses) {
        months[DateTime.fromMillisecondsSinceEpoch(e.value).month - 1]++;
      }
    }
    final days = uses.map((e) {
      final d = DateTime.fromMillisecondsSinceEpoch(e.value);
      return DateTime(d.year, d.month, d.day);
    }).toSet().length;
    final stamps = store.all.fold<int>(0, (a, c) => a + c.n('redeemed').toInt());

    // a card in the vault stays hidden here too
    String nameOf(CardItem c) => c.data['vault'] == true ? 'Hidden card' : c.name;
    String mask(String x) => nums ? x : x.replaceAll(RegExp(r'\d+'), '##');
    Widget row(String l, String r, {bool strong = false, String? sub}) =>
        _row(l, mask(r), strong: strong, sub: sub == null ? null : mask(sub));
    return ClipPath(
  clipper: const TornPaper(),
  child: Container(
    color: paperOf(store),
    padding: const EdgeInsets.fromLTRB(22, 26, 22, 30),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('COUNTER', textAlign: TextAlign.center, style: pixel(16, color: _ink)),
      Text(_year ? 'YOUR YEAR' : 'MONTHLY STATEMENT', textAlign: TextAlign.center, style: mono(20, color: _ink)),
      Text(_year ? '${m.year}' : '${_monthsLong[m.month - 1]} ${m.year}',
          textAlign: TextAlign.center, style: mono(_year ? 56 : 26, color: _ink, height: _year ? 1 : null)),
      Text(_year ? 'NO. ${m.year}-${mask('$total')}' : 'NO. ${m.year}${two(m.month)}-${mask(two(total % 100))}',
          textAlign: TextAlign.center, style: mono(15, color: _faded)),
      const SizedBox(height: 10),
      const _Rule(),
      _head('AT THE COUNTER'),
      row('Times shown', '$total', strong: true,
          sub: before == 0
              ? null
              : total >= before
                  ? '${total - before} more than ${_year ? prev.year : _monthsLong[prev.month - 1].toLowerCase()}'
                  : '${before - total} fewer than ${_year ? prev.year : _monthsLong[prev.month - 1].toLowerCase()}'),
      if (_year && total > 0) ...[
        const SizedBox(height: 4),
        _MonthBars(months),
        const SizedBox(height: 8),
        row('Days out with a card', '$days'),
        row('Busiest month', _monthsLong[months.indexOf(months.reduce(math.max))]),
      ],
      if (busiest >= 0) row('Busiest day', daysShort[busiest]),
      if (added > 0) row('Cards added', '$added'),
      if (top.isNotEmpty) ...[
        _head('MOST USED'),
        for (final (i, e) in top.take(_year ? 5 : 3).indexed) row(names ? nameOf(e.key) : 'Card ${i + 1}', '${e.value}×'),
      ],
      if (spent > 0) ...[
        _head('GIFT CARDS'),
        row('Spent', '$currencyLabel ${fmtNum(spent)}'),
      ],
      if (_year && stamps > 0) ...[
        _head('ON THE HOUSE'),
        // stamp cards keep a count, not dates, so this one is all time
        row('Free ones claimed', '$stamps', sub: 'since you started'),
      ],
      if (tickets.isNotEmpty) ...[
        _head('NIGHTS OUT'),
        for (final (i, c) in tickets.indexed) row(names ? nameOf(c) : 'Ticket ${i + 1}', '${c.date('when')!.day} ${monthsShort[c.date('when')!.month - 1]}'),
      ],
      if (store.flag('unlockEditions')) ...[
        _head('EDITIONS'),
        row('Shown ever', '$shownEver'),
        if (next.isNotEmpty)
          row('Next: ${next.first.key}', '${next.first.value - shownEver} to go')
        else
          row('All editions', 'open'),
      ],
      const SizedBox(height: 10),
      const _Rule(),
      const SizedBox(height: 10),
      if (total == 0)
        Text(_year ? 'A QUIET YEAR. NOTHING SHOWN.' : 'A QUIET MONTH. NOTHING SHOWN.', textAlign: TextAlign.center, style: mono(18, color: _ink)),
      Text('WORKED OUT ON THIS PHONE', textAlign: TextAlign.center, style: mono(16, color: _faded)),
      Text('NOTHING LEFT IT', textAlign: TextAlign.center, style: mono(16, color: _faded)),
      const SizedBox(height: 8),
      Text(_year ? '* SEE YOU IN ${m.year + 1} *' : '* THANK YOU *', textAlign: TextAlign.center, style: mono(20, color: _ink)),
    ]),
  ),
);
  }

  void _share() {
    buzz('click');
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PicturePage(
        store: store,
        fileName: _year ? 'my ${_m.year}' : '${_monthsLong[_m.month - 1].toLowerCase()} ${_m.year}',
        toggles: const [('nums', 'NUMBERS', true), ('names', 'NAMES', true)],
        styles: [
          PicStyle('RECEIPT', (o) => Container(
                color: Pal.bg,
                padding: const EdgeInsets.all(22),
                child: _paper(nums: o.has('nums'), names: o.has('names')),
              )),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    final prev = _year ? DateTime(m.year - 1, m.month) : DateTime(m.year, m.month - 1);
    final now = DateTime.now();
    final canNext = _year ? m.year < now.year : DateTime(m.year, m.month + 1).isBefore(DateTime(now.year, now.month + 1));

    return Scaffold(
      backgroundColor: Pal.bg,
      appBar: AppBar(
        backgroundColor: Pal.bg,
        title: Text('STATEMENT', style: pixel(13)),
        actions: [
          TextButton(
            onPressed: () {
              buzz('tick');
              setState(() {
                _year = !_year;
                if (!_year && _m.year == now.year && _m.month > now.month) _m = DateTime(now.year, now.month);
              });
            },
            child: Text(_year ? 'MONTH' : 'YEAR', style: pixel(10, color: store.tint)),
          ),
          IconButton(
            tooltip: _year ? 'Year before' : 'Month before',
            onPressed: () => setState(() => _m = prev),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: _year ? 'Year after' : 'Month after',
            onPressed: canNext ? () => setState(() => _m = _year ? DateTime(m.year + 1, m.month) : DateTime(m.year, m.month + 1)) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          _paper(),
          const SizedBox(height: 16),
          BigButton(label: 'Share as a picture', height: 56, color: store.tint, onPressed: _share),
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
  Widget build(BuildContext context) => Text('=' * 80,
      maxLines: 1, overflow: TextOverflow.clip, style: mono(16, color: _faded));
}

/// Twelve printed columns, January to December.
class _MonthBars extends StatelessWidget {
  const _MonthBars(this.months);
  final List<int> months;

  @override
  Widget build(BuildContext context) {
    final top = math.max(1, months.reduce(math.max));
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < 12; i++)
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // stacked blocks, like the dots of a till printer
            for (var b = (months[i] * 8 / top).ceil(); b > 0; b--)
              Container(height: 5, margin: const EdgeInsets.fromLTRB(2, 0, 2, 2), color: _ink),
            if (months[i] == 0) Container(height: 2, margin: const EdgeInsets.fromLTRB(2, 0, 2, 2), color: _faded),
            const SizedBox(height: 2),
            Text(monthsShort[i][0], style: mono(15, color: _faded)),
          ]),
        ),
    ]);
  }
}

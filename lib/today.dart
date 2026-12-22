import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_view.dart';
import 'extras.dart';
import 'fullscreen.dart';
import 'perf.dart';
import 'seats.dart';
import 'statement.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';
import 'platform.dart';

/// TODAY: every morning COUNTER prints you a little receipt for the day.
const iconToday = [
  '.....##.....',
  '.#...##...#.',
  '..#......#..',
  '....####....',
  '...######...',
  '##.######.##',
  '##.######.##',
  '...######...',
  '....####....',
  '..#......#..',
  '.#...##...#.',
  '.....##.....',
];

const _paper = Color(0xFFFBF3E4);

/// Receipt paper, as picked in Settings.
Color paperOf(Store s) => const {
      'white': Color(0xFFFFFFFF),
      'pink': Color(0xFFFBE4EA),
      'mint': Color(0xFFE3F5EA),
    }[s.opt('paper')] ??
    _paper;
const _ink = Color(0xFF16141A);
const _faded = Color(0xFF7A746B);

class _Line {
  const _Line(this.left, this.right, {this.card, this.sub, this.strong = false});
  final String left;
  final String right;
  final String? sub;
  final CardItem? card;
  final bool strong;
}

class TodayPage extends StatefulWidget {
  const TodayPage({super.key, required this.store, required this.onSearch, required this.onAdd});
  final Store store;
  final VoidCallback onSearch;
  final VoidCallback onAdd;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> with SingleTickerProviderStateMixin {
  static String? _printedOn; // the day the print animation last ran
  late final AnimationController _print =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? _t;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    final key = _dayKey(DateTime.now());
    if (_printedOn != key && store.flag('motion')) {
      _printedOn = key;
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) _print.forward(from: 0);
      });
    } else {
      _print.value = 1;
    }
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !Perf.visible(context)) return;
      if (Perf.shouldTick(t.tick, store.upcomingTickets.map((c) => c.date('when')))) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _print.dispose();
    super.dispose();
  }

  String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Map<String, List<_Line>> _sections() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <String, List<_Line>>{};

    // tickets today (and still on)
    final tickets = store.upcomingTickets.where((c) {
      final w = c.date('when');
      return w != null && (_sameDay(w, now) || (w.isBefore(now) && !c.isPast));
    }).toList();
    if (tickets.isNotEmpty) {
      out['TICKETS TODAY'] = [
        for (final c in tickets)
          _Line(c.name, hm(c.date('when')),
              card: c,
              strong: true,
              sub: [
                if (seatListOf(c).isNotEmpty) seatListOf(c).join(' '),
                () {
                  final d = c.date('when')!.difference(now);
                  return d.isNegative ? 'ON NOW' : 'IN ${countdown(d)}';
                }(),
              ].join(' · ')),
      ];
    }

    // anything due or expiring within a week
    final due = <_Line>[];
    for (final c in store.cards) {
      for (final k in ['expiry', 'renews', 'due', 'idExpiry']) {
        final d = c.date(k);
        if (d == null) continue;
        final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
        if (days < 0 || days > 7) continue;
        final what = {
          'expiry': c.type == 'points' ? 'points expire' : 'expires',
          'renews': 'renews',
          'due': c.s('dueLabel').isEmpty ? 'due back' : '${c.s('dueLabel')} due',
          'idExpiry': 'card expires',
        }[k]!;
        due.add(_Line('${c.name} $what', days == 0 ? 'TODAY' : days == 1 ? 'TOMORROW' : 'IN ${days}D', card: c));
      }
    }
    if (due.isNotEmpty && store.flag('todayDue')) out['DUE SOON'] = due;

    // this week: gym goals and stamp cards
    final week = <_Line>[];
    // the week starts on Monday or Sunday, as set in Settings
    final back = store.opt('weekStart') == 'sun' ? now.weekday % 7 : now.weekday - 1;
    final monday = today.subtract(Duration(days: back));
    for (final c in store.activeCards) {
      if (c.type == 'member' && c.n('weekGoal') > 0) {
        final days = c.log
            .map(DateTime.fromMillisecondsSinceEpoch)
            .where((d) => !d.isBefore(monday))
            .map(_dayKey)
            .toSet()
            .length;
        week.add(_Line(c.name, '$days/${c.n('weekGoal').toInt()} VISITS', card: c));
      } else if (c.type == 'stamps') {
        week.add(_Line(c.name, summaryOf(c), card: c));
      } else if (c.type == 'points' && c.n('goal') > 0) {
        final left = c.n('goal') - c.n('points');
        if (left > 0) week.add(_Line(c.name, '${fmtNum(left)} PTS TO GO', card: c));
      }
    }
    if (week.isNotEmpty && store.flag('todayWeek')) out['THIS WEEK'] = week;

    // wallet totals
    final pts = store.activeCards.where((c) => c.type == 'points').fold<double>(0, (a, c) {
      final r = c.n('rate', 0);
      return a + (r > 0 ? c.n('points') / r : 0);
    });
    final gift = store.activeCards.where((c) => c.type == 'gift').fold<double>(0, (a, c) => a + c.n('balance'));
    final wallet = <_Line>[
      if (pts > 0) _Line('Points worth', aed(pts)),
      if (gift > 0) _Line('Gift balances', aed(gift)),
      _Line('Cards', '${store.cards.length}'),
    ];
    if (store.flag('todayWallet')) out['WALLET'] = wallet;
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ShownBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final sections = _sections();
        final sug = suggestNow(store);
        final greeting = now.hour < 5
            ? 'Late one'
            : now.hour < 12
                ? 'Morning'
                : now.hour < 17
                    ? 'Afternoon'
                    : 'Evening';
        final name = store.memberName.trim().split(' ').first;
        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
            children: [
              Row(children: [
                Expanded(
                  child: Text('Today',
                      style: ui(40, weight: FontWeight.w800, color: Colors.white, spacing: -1.6)),
                ),
                IconButton(
                  tooltip: 'Search',
                  onPressed: widget.onSearch,
                  icon: const Icon(Icons.search, color: Pal.ink),
                ),
                IconButton(
                  tooltip: 'Add',
                  onPressed: widget.onAdd,
                  icon: const Icon(Icons.add, color: Pal.ink),
                ),
              ]),
              Text('$greeting${name.isEmpty ? '' : ', $name'}. Here\'s your day.',
                  style: ui(15, color: Pal.muted)),
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: _print,
                builder: (context, child) {
                  final t = Curves.easeOutCubic.transform(_print.value);
                  return ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: math.max(0.04, t),
                      child: Transform.translate(offset: Offset(0, -24 * (1 - t)), child: child),
                    ),
                  );
                },
                child: _receipt(now, sections, sug),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The few days a year the receipt has something to say.
  String? _occasion(DateTime now) {
    final b = store.dob == 0 ? null : DateTime.fromMillisecondsSinceEpoch(store.dob);
    if (b != null && b.month == now.month && b.day == now.day) {
      final n = store.memberName.trim().split(' ').first.toUpperCase();
      return n.isEmpty ? 'HAPPY BIRTHDAY' : 'HAPPY BIRTHDAY, $n';
    }
    if (now.month == 1 && now.day == 1) return 'HAPPY NEW YEAR';
    return null;
  }

  Widget _receipt(DateTime now, Map<String, List<_Line>> sections, Suggestion? sug) {
    TextStyle m(double s, {Color color = _ink}) => mono(s, color: color, height: 1.15);
    Widget rule() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('- ' * 40, maxLines: 1, overflow: TextOverflow.clip, style: m(18, color: _faded)),
        );
    Widget line(_Line l) => InkWell(
          onTap: l.card == null
              ? null
              : () {
                  buzz('tick');
                  openCard(context, store, l.card!);
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // name on the left (cut only if it's really long), dots fill the gap,
              // value pinned to the right edge
              LayoutBuilder(builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.62),
                  child: Text(l.left.toUpperCase(),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: m(l.strong ? 22 : 19)),
                ),
                const Expanded(child: _Dots()),
                Text(l.right.toUpperCase(), style: m(l.strong ? 22 : 19)),
              ])),
              if (l.sub != null) Text('  ${l.sub!.toUpperCase()}', style: m(17, color: _faded)),
            ]),
          ),
        );

    final body = <Widget>[
      Center(child: Text('COUNTER DAILY', style: pixel(14, color: _ink))),
      const SizedBox(height: 6),
      Row(children: [
        Text('${daysShort[now.weekday - 1]} ${now.day} ${monthsShort[now.month - 1]} ${now.year}', style: m(22)),
        const Spacer(),
        Text(clockLabel(now), style: m(22)),
      ]),
      Text('NO. ${now.year}${two(now.month)}${two(now.day)} · OFFLINE${now.hour < 5 ? ' · OPEN LATE' : now.hour < 7 ? ' · EARLY BIRD' : ''}',
          style: m(18, color: _faded)),
      if (_occasion(now) case final String o) ...[
        const SizedBox(height: 8),
        Center(child: Text('* $o *', textAlign: TextAlign.center, style: m(24))),
      ],
      rule(),
    ];
    if (sections.length <= (store.flag('todayWallet') ? 1 : 0)) {
      body.addAll([
        Center(child: Text('NOTHING ON TODAY.', style: m(24))),
        Center(child: Text('ENJOY IT.', style: m(20, color: _faded))),
        rule(),
      ]);
    }
    sections.forEach((title, lines) {
      body.add(Text(title, style: pixel(9, color: _ink)));
      body.add(const SizedBox(height: 4));
      body.addAll(lines.map(line));
      body.add(rule());
    });
    if (sug != null && sug.card.code.isNotEmpty && store.flag('todayNeed')) {
      body.addAll([
        Text('YOU\'LL PROBABLY NEED', style: pixel(9, color: _ink)),
        const SizedBox(height: 4),
        line(_Line(sug.card.name, sug.why.contains('USUALLY') ? 'AROUND NOW' : sug.why, card: sug.card)),
        const SizedBox(height: 8),
        GestureDetector(
          // straight to the code, full screen and bright, and count the visit
          onTap: () {
            store.markUsed(sug.card);
            openFullCode(context, store, sug.card);
          },
          child: BarcodeView(
            code: sug.card.code,
            format: sug.card.format,
            height: isSquare(sug.card.format) ? 150 : 60,
            quiet: 4,
            hideNumber: store.flag('hideNumbers'),
            ink: _ink,
            paper: paperOf(store),
          ),
        ),
        rule(),
      ]);
    }
    if (yearReady(store) case final int y) {
      body.addAll([
        GestureDetector(
          onTap: () => openYear(context, store, y),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            color: _ink,
            child: Row(children: [
              Expanded(child: Text('YOUR $y, ON ONE RECEIPT', style: m(19, color: paperOf(store)))),
              Text('OPEN >', style: m(19, color: paperOf(store))),
            ]),
          ),
        ),
        rule(),
      ]);
    }
    if (statementReady(store)) {
      // the first week of a month: last month's statement is waiting
      body.addAll([
        GestureDetector(
          onTap: () => openStatement(context, store),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(border: Border.all(color: _ink, width: 2)),
            child: Row(children: [
              Expanded(child: Text('LAST MONTH\'S STATEMENT IS READY', style: m(19))),
              Text('OPEN >', style: m(19)),
            ]),
          ),
        ),
        rule(),
      ]);
    }
    body.addAll([
      Center(child: Text('*** NO SIGNAL NEEDED ***', style: m(20))),
      if (sug != null && sug.card.code.isNotEmpty) Center(child: Text('TAP THE BARCODE TO SHOW IT', style: m(15, color: _faded))),
      Center(child: Text(_footer(now), style: m(17, color: _faded))),
    ]);

    return PhysicalShape(
      clipper: const _TornEdges(),
      color: paperOf(store),
      elevation: 6,
      shadowColor: Colors.black,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
      ),
    );
  }
}

/// Dotted leader between a label and its value.
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 16,
        child: CustomPaint(painter: _DotsPainter()),
      );
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = _faded;
    for (var x = 4.0; x < size.width - 4; x += 7) {
      canvas.drawRect(Rect.fromLTWH(x, size.height - 4, 2.5, 2.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _DotsPainter old) => false;
}

/// Zig-zag torn paper at the top and bottom.
class _TornEdges extends CustomClipper<Path> {
  const _TornEdges();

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
  bool shouldReclip(covariant _TornEdges old) => false;
}


/// The last line of the receipt changes once a day, the same all day.
const _footers = [
  'THANK YOU FOR NOT UPLOADING',
  'KEEP THIS RECEIPT',
  'CASH, CARD OR COUNTER?',
  'NO ACCOUNT REQUIRED',
  'PRINTED ON THIS PHONE ONLY',
  'COME AGAIN',
];

String _footer(DateTime now) {
  final day = DateTime(now.year, now.month, now.day).difference(DateTime(2026)).inDays;
  return _footers[day % _footers.length];
}

import 'perf.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'statement.dart';
import 'store.dart';
import 'today.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';
import 'platform.dart';

/// STATS: what you actually do with your cards, in numbers and percentages.
/// One period picker drives the whole page, and every number compares
/// itself with the period before. All counted on this phone.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.store});
  final Store store;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

/// One colour per card type, for the share bar and its legend.
const _typeCol = <String, Color>{
  'points': Color(0xFFE8B64C),
  'stamps': Color(0xFFC98B5A),
  'member': Color(0xFFE5484D),
  'gift': Color(0xFF7ED6A5),
  'id': Color(0xFF7AA2F7),
  'ticket': Color(0xFFC38FFF),
};

class _StatsPageState extends State<StatsPage> {
  int _range = 30; // days; 0 = all time
  static bool _more = false; // the deeper stats, remembered while the app is open

  Store get store => widget.store;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    return ShownBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final today = _day(now);
        final all = store.usage
            .map((e) => MapEntry(e.key, DateTime.fromMillisecondsSinceEpoch(e.value)))
            .toList();
        final first = all.isEmpty ? today : all.map((e) => e.value).reduce((a, b) => a.isBefore(b) ? a : b);
        // the period, and the one just before it (for the ▲▼ comparisons)
        final span = _range == 0 ? math.max(1, today.difference(_day(first)).inDays + 1) : _range;
        final from = today.subtract(Duration(days: span - 1));
        final prevFrom = from.subtract(Duration(days: span));
        final cur = all.where((e) => !e.value.isBefore(from)).toList();
        final prev = _range == 0
            ? const <MapEntry<CardItem, DateTime>>[]
            : all.where((e) => !e.value.isBefore(prevFrom) && e.value.isBefore(from)).toList();

        final activeDays = cur.map((e) => _day(e.value)).toSet().length;
        final prevActive = prev.map((e) => _day(e.value)).toSet().length;
        final usedCards = cur.map((e) => e.key.id).toSet();
        final wallet = store.cards.where((c) => c.type != 'ticket').toList();
        final usedShare = wallet.isEmpty ? 0.0 : wallet.where((c) => usedCards.contains(c.id)).length / wallet.length;

        // streaks: days in a row with at least one show
        final days = all.map((e) => _day(e.value)).toSet();
        // today counts once you've shown a card; until then the streak runs to yesterday
        var streak = 0;
        var d = days.contains(today) ? today : today.subtract(const Duration(days: 1));
        while (days.contains(d)) {
          streak++;
          d = d.subtract(const Duration(days: 1));
        }
        var best = 0, run = 0;
        final sorted = days.toList()..sort();
        for (var i = 0; i < sorted.length; i++) {
          run = i > 0 && sorted[i].difference(sorted[i - 1]).inDays == 1 ? run + 1 : 1;
          best = math.max(best, run);
        }

        // per card and per type, this period
        final byCard = <CardItem, int>{};
        final byType = <String, int>{};
        for (final e in cur) {
          byCard[e.key] = (byCard[e.key] ?? 0) + 1;
          byType[e.key.type] = (byType[e.key.type] ?? 0) + 1;
        }
        final ranked = byCard.entries.toList()..sort((a, b) => b.value - a.value);

        // when: weekday and time of day
        final wd = List<int>.filled(7, 0);
        final parts = List<int>.filled(4, 0); // morning, afternoon, evening, night
        for (final e in cur) {
          wd[e.value.weekday - 1]++;
          final h = e.value.hour;
          parts[h >= 5 && h < 12 ? 0 : (h >= 12 && h < 17 ? 1 : (h >= 17 && h < 22 ? 2 : 3))]++;
        }

        // per day for the chart (up to 30 columns; longer periods group by week)
        final weekly = span > 31;
        final buckets = weekly ? (span / 7).ceil().clamp(1, 26) : span;
        final counts = List<int>.filled(buckets, 0);
        for (final e in cur) {
          final back = today.difference(_day(e.value)).inDays;
          final i = buckets - 1 - (weekly ? back ~/ 7 : back);
          if (i >= 0 && i < buckets) counts[i]++;
        }
        final maxC = counts.fold<int>(1, math.max);

        final pointsValue = store.cards.where((c) => c.type == 'points').fold<double>(0, (a, c) {
          final r = c.n('rate', 0);
          return a + (r > 0 ? c.n('points') / r : 0);
        });
        final giftLeft = store.cards.where((c) => c.type == 'gift').fold<double>(0, (a, c) => a + c.n('balance').toDouble());
        final asleep = wallet.where((c) {
          final last = c.log.isEmpty ? c.created : c.log.last;
          return now.difference(DateTime.fromMillisecondsSinceEpoch(last)).inDays >= 60;
        }).toList();

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
            children: [
              Text('Stats', style: ui(34, weight: FontWeight.w800, color: Colors.white, spacing: -1)),
              Text('COUNTED ON THIS PHONE · NEVER UPLOADED', style: pixel(9, color: Pal.muted)),
              const SizedBox(height: 16),
              if (store.flag('measure')) ...[
                _speed(),
                const SizedBox(height: 12),
              ],
              _periods(),
              const SizedBox(height: 12),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                // as tall as what's in them, whatever the phone or text size
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 82 + MediaQuery.textScalerOf(context).scale(96),
                ),
                children: [
                  _kpi('SHOWS', '${cur.length}', _delta(cur.length, prev.length), 'times at the counter',
                      _bars(counts.length > 30 ? counts.sublist(counts.length - 30) : counts)),
                  _kpi('ACTIVE DAYS', '${(activeDays / span * 100).round()}%', _delta(activeDays, prevActive),
                      '$activeDays of $span days', _dayGrid(days, today, math.min(span, 35))),
                  _kpi('STREAK', '$streak', null, 'days now · best $best', _streakRow(days, today)),
                  _kpi('WALLET USED', '${(usedShare * 100).round()}%', null,
                      '${wallet.where((c) => usedCards.contains(c.id)).length} of ${wallet.length} cards',
                      _cardDots(wallet, usedCards)),
                ],
              ),
              const SizedBox(height: 12),
              Panel(
                tag: 'S-03',
                title: 'MOST USED',
                trailing: ranked.isEmpty ? null : Text('% OF SHOWS', style: pixel(8, color: Pal.muted)),
                child: ranked.isEmpty
                    ? Text('A quiet stretch. The next card you show at a till lands here.', style: ui(15, color: Pal.muted))
                    : Column(children: [
                        for (final e in ranked.take(6))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            // name on its own line with the bar under it: full names, nothing touching
                            child: Row(children: [
                              CardChip.of(e.key, size: 34),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Expanded(
                                      child: Text(e.key.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: ui(14, weight: FontWeight.w700)),
                                    ),
                                    const SizedBox(width: 10),
                                    Text('${(e.value / cur.length * 100).round()}%', style: mono(20)),
                                  ]),
                                  const SizedBox(height: 6),
                                  _segBar(e.value / ranked.first.value, e.key.main, segments: 20),
                                ]),
                              ),
                            ]),
                          ),
                      ]),
              ),
              // everything past this is for people who like numbers
              const SizedBox(height: 12),
              Pressable(
                onTap: () => setState(() => _more = !_more),
                child: Container(
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Pal.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Pal.line),
                  ),
                  child: Text(_more ? 'FEWER STATS' : 'MORE STATS', style: pixel(10, color: store.tint)),
                ),
              ),
              if (_more) ...[
                const SizedBox(height: 12),
                Panel(
                  tag: 'S-01',
                  title: weekly ? 'SHOWS PER WEEK' : 'SHOWS PER DAY',
                  trailing: Text('AVG ${(cur.length / span * 7).toStringAsFixed(1)} / WEEK', style: pixel(8, color: Pal.muted)),
                  child: SizedBox(
                    height: 132,
                    child: cur.isEmpty
                        ? Center(child: Text('Nothing shown yet in this stretch.', style: ui(14, color: Pal.muted)))
                        : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            for (var i = 0; i < buckets; i++)
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: buckets > 20 ? 0.8 : 1.5),
                                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                    if (buckets <= 14 && counts[i] > 0) Text('${counts[i]}', style: mono(15)),
                                    _pixelColumn(counts[i] / maxC, i == buckets - 1 ? store.tint : Pal.ink),
                                    const SizedBox(height: 4),
                                    Text(
                                        weekly
                                            ? (i % 4 == 0 ? 'W${buckets - i}' : '')
                                            : buckets <= 14
                                                ? daysShort[from.add(Duration(days: i)).weekday - 1][0]
                                                : (i % 5 == 0 ? '${from.add(Duration(days: i)).day}' : ''),
                                        style: pixel(6, color: Pal.faint)),
                                  ]),
                                ),
                              ),
                          ]),
                  ),
                ),
                if (byType.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(
                    tag: 'S-02',
                    title: 'SHARE OF SHOWS',
                    child: _share(byType, cur.length),
                  ),
                ],
                if (cur.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(tag: 'S-04', title: 'WHEN YOU SHOW CARDS', child: _when(wd, parts, cur.length)),
                ],
                if (pointsValue > 0 || giftLeft > 0) ...[
                  const SizedBox(height: 12),
                  Panel(
                    tag: 'S-05',
                    title: 'WHAT YOUR WALLET IS WORTH',
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(aed(pointsValue + giftLeft), style: mono(52, color: Colors.white)),
                      const SizedBox(height: 8),
                      if (pointsValue + giftLeft > 0)
                        _twoPart(pointsValue / (pointsValue + giftLeft), const Color(0xFFE8B64C), const Color(0xFF7ED6A5)),
                      const SizedBox(height: 8),
                      Row(children: [
                        _dot(const Color(0xFFE8B64C)),
                        Text(' Points ${aed(pointsValue)}', style: ui(13, color: Pal.muted)),
                        const SizedBox(width: 14),
                        _dot(const Color(0xFF7ED6A5)),
                        Text(' Gift cards ${aed(giftLeft)}', style: ui(13, color: Pal.muted)),
                      ]),
                    ]),
                  ),
                ],
                if (asleep.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Panel(
                    tag: 'S-06',
                    title: 'SLEEPING CARDS',
                    trailing: Text('${(asleep.length / math.max(1, wallet.length) * 100).round()}% OF WALLET',
                        style: pixel(8, color: Pal.muted)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Not shown in 60 days. Archive the ones you don\'t need (long-press → Archive).',
                          style: ui(13, color: Pal.muted, height: 1.35)),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final c in asleep.take(8))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: Pal.surface2, borderRadius: BorderRadius.circular(10)),
                            child: Text(c.name, style: ui(13, weight: FontWeight.w700)),
                          ),
                      ]),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                // last month as a long receipt
                Pressable(
                  onTap: () => openStatement(context, store),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: paperOf(store), borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      const Icon(Icons.receipt_long_rounded, color: Color(0xFF16141A)),
                      const SizedBox(width: 12),
                      Expanded(child: Text('MONTHLY STATEMENT', style: mono(24, color: const Color(0xFF16141A)))),
                      Text('OPEN >', style: mono(20, color: const Color(0xFF16141A))),
                    ]),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // ---------- pieces ----------

  /// The top card: how fast you get from opening the app to a barcode.
  Widget _speed() {
    final ttb = store.medianTtb;
    final slow = store.slowestCard;
    final l = store.ttb;
    final under = l.isEmpty ? 0 : (l.where((x) => x <= 2000).length / l.length * 100).round();
    // the last ten against the ten before: getting faster or slower?
    int? trend;
    if (l.length >= 6) {
      final half = math.min(10, l.length ~/ 2);
      int med(List<int> x) => (List<int>.of(x)..sort())[x.length ~/ 2];
      final a = med(l.sublist(l.length - half)), b = med(l.sublist(l.length - half * 2, l.length - half));
      if (b > 0) trend = ((a - b) / b * 100).round();
    }
    return Panel(
      tag: 'S-00',
      title: 'TIME TO BARCODE',
      border: alpha(Pal.good, 0.4),
      color: const Color(0xFF0F1A14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(ttb == null ? '--' : '${(ttb / 1000).toStringAsFixed(1)}s', style: mono(76, color: Pal.good)),
          const Spacer(),
          if (l.isNotEmpty)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$under%', style: mono(34, color: Colors.white)),
              Text('UNDER 2S', style: pixel(7, color: Pal.muted)),
            ]),
        ]),
        Text(
            ttb == null
                ? 'Open the app and show a card. The median shows up here.'
                : 'Median from opening the app to a barcode on screen, over your last ${l.length} times. Goal: under 2s.',
            style: ui(14, color: Pal.ink, height: 1.4)),
        if (l.length >= 2) ...[
          const SizedBox(height: 12),
          SizedBox(height: 34, child: CustomPaint(painter: _Spark(l.length > 30 ? l.sublist(l.length - 30) : l))),
        ],
        if (ttb != null) ...[
          const SizedBox(height: 10),
          _segBar((ttb / 4000).clamp(0.0, 1.0), Pal.good, mark: 0.5),
          const SizedBox(height: 6),
          Row(children: [
            Text('0S', style: pixel(8, color: Pal.muted)),
            const Spacer(),
            Text('GOAL 2S', style: pixel(8)),
            const Spacer(),
            Text('4S', style: pixel(8, color: Pal.muted)),
          ]),
        ],
        if (trend != null) ...[
          const SizedBox(height: 10),
          Text(
              trend < 0
                  ? '▼ ${-trend}% faster than before. Nice.'
                  : trend > 0
                      ? '▲ $trend% slower than before.'
                      : 'Same speed as before.',
              style: ui(13, weight: FontWeight.w700, color: trend <= 0 ? Pal.good : Pal.warn)),
        ],
        if (slow != null) ...[
          const SizedBox(height: 6),
          Text(
              'Slowest card: ${slow.key.name}, ${(slow.value / 1000).toStringAsFixed(1)}s. A shorter name makes it quicker to search.',
              style: ui(13, color: Pal.muted, height: 1.4)),
        ],
      ]),
    );
  }

  Widget _periods() => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Pal.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pal.line)),
        child: Row(children: [
          for (final r in const [7, 30, 90, 0])
            Expanded(
              child: GestureDetector(
                onTap: () {
                  buzz('tick');
                  setState(() => _range = r);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _range == r ? store.tint : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(r == 0 ? 'ALL' : '${r}D', style: pixel(9, color: _range == r ? onColor(store.tint) : Pal.ink)),
                ),
              ),
            ),
        ]),
      );

  /// ▲ 23% / ▼ 10% against the period before; null when there's nothing to compare.
  (String, Color)? _delta(int now, int before) {
    if (_range == 0) return null;
    // nothing in the period before (a new phone or a new app): nothing to compare
    if (before == 0) return null;
    final p = ((now - before) / before * 100).round();
    if (p == 0) return ('= SAME', Pal.muted);
    return p > 0 ? ('▲ $p%', Pal.good) : ('▼ ${-p}%', Pal.warn);
  }

  // COUNTER's colours, for the little charts in the tiles
  static const _retro = [
    Color(0xFFFF5A5F), Color(0xFFFFC145), Color(0xFF7ED6A5), Color(0xFF5FD4E8), Color(0xFF7AA2F7), Color(0xFFC38FFF),
  ];

  /// Shows per day as pixel columns, coloured left to right through the palette.
  Widget _bars(List<int> counts) {
    final top = counts.fold<int>(1, math.max);
    return LayoutBuilder(builder: (context, box) {
      final n = counts.length;
      final gap = n > 20 ? (box.maxWidth < 130 ? 1.0 : 2.0) : 3.0;
      final bw = ((box.maxWidth - gap * (n - 1)) / n).floorToDouble().clamp(2.0, 14.0);
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < n; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Container(
            width: bw,
            height: counts[i] == 0 ? 3 : (4 + 34 * counts[i] / top).roundToDouble(),
            color: counts[i] == 0 ? Pal.line : _retro[(i * _retro.length) ~/ n],
          ),
        ],
      ]);
    });
  }

  /// One square per day, lit on the days a card came out.
  Widget _dayGrid(Set<DateTime> days, DateTime today, int n) => Wrap(spacing: 3, runSpacing: 3, children: [
        for (var i = n - 1; i >= 0; i--)
          Container(
            width: 9,
            height: 9,
            color: days.contains(today.subtract(Duration(days: i))) ? _retro[2] : Pal.line,
          ),
      ]);

  /// The last 7 days, warming up through the streak.
  Widget _streakRow(Set<DateTime> days, DateTime today) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.bottomLeft,
      child: Row(children: [
        for (var i = 6; i >= 0; i--) ...[
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.only(right: 4),
            color: days.contains(today.subtract(Duration(days: i)))
                ? Color.lerp(_retro[1], _retro[0], (6 - i) / 6)!
                : Pal.line,
          ),
        ],
      ]));

  /// Every card in the wallet as a chip of its own colour; dim if it stayed in the drawer.
  Widget _cardDots(List<CardItem> wallet, Set<String> used) => Wrap(spacing: 4, runSpacing: 4, children: [
        for (final c in wallet.take(24))
          Container(
            width: 18,
            height: 12,
            decoration: BoxDecoration(
              color: used.contains(c.id) ? c.main : alpha(c.main, 0.18),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ]);

  Widget _kpi(String label, String value, (String, Color)? delta, String sub, [Widget? art]) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Pal.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: pixel(9, color: Pal.muted))),
            if (delta != null) Text(delta.$1, style: pixel(8, color: delta.$2)),
          ]),
          const SizedBox(height: 10),
          if (art != null) ClipRect(child: SizedBox(height: 40, child: Align(alignment: Alignment.bottomLeft, child: art))),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: mono(64, color: Colors.white, height: 1)),
          ),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ui(12, color: Pal.faint)),
        ]),
      );

  /// One bar split by card type, with a legend of percentages.
  Widget _share(Map<String, int> byType, int total) {
    final order = byType.entries.toList()..sort((a, b) => b.value - a.value);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 18,
          child: Row(children: [
            for (final e in order)
              Expanded(
                flex: math.max(1, (e.value / total * 1000).round()),
                child: Container(
                  margin: const EdgeInsets.only(right: 2),
                  color: _typeCol[e.key] ?? Pal.ink,
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      for (final e in order)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            _dot(_typeCol[e.key] ?? Pal.ink),
            const SizedBox(width: 8),
            Expanded(child: Text(typeOf(e.key).label, style: ui(14, weight: FontWeight.w600))),
            Text('${e.value}', style: mono(18, color: Pal.muted)),
            SizedBox(
              width: 56,
              child: Text('${(e.value / total * 100).round()}%', textAlign: TextAlign.right, style: mono(22)),
            ),
          ]),
        ),
    ]);
  }

  /// Which days and which part of the day, as percentages.
  Widget _when(List<int> wd, List<int> parts, int total) {
    final maxD = wd.fold<int>(1, math.max);
    final top = wd.indexOf(wd.reduce(math.max));
    final names = const ['Morning', 'Afternoon', 'Evening', 'Night'];
    final topPart = parts.indexOf(parts.reduce(math.max));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Mostly ${const ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'][top]}, '
          'in the ${names[topPart].toLowerCase()}.',
          style: ui(17, weight: FontWeight.w800, color: Colors.white)),
      const SizedBox(height: 12),
      SizedBox(
        height: 90,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('${(wd[i] / total * 100).round()}%', style: pixel(6, color: i == top ? Colors.white : Pal.faint)),
                  const SizedBox(height: 3),
                  Container(
                    height: 54 * wd[i] / maxD + 2,
                    color: i == top ? store.tint : Pal.ink.withValues(alpha: 0.75),
                  ),
                  const SizedBox(height: 4),
                  Text(daysShort[i][0], style: pixel(7, color: Pal.faint)),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: Container(
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: i == topPart ? alpha(store.tint, 0.18) : Pal.surface2,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                Text('${(parts[i] / total * 100).round()}%', style: mono(22, color: Colors.white)),
                Text(names[i].toUpperCase(), style: pixel(6, color: Pal.muted)),
              ]),
            ),
          ),
      ]),
    ]);
  }

  Widget _twoPart(double frac, Color a, Color b) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 12,
          child: Row(children: [
            Expanded(flex: math.max(1, (frac * 1000).round()), child: Container(color: a)),
            const SizedBox(width: 2),
            Expanded(flex: math.max(1, ((1 - frac) * 1000).round()), child: Container(color: b)),
          ]),
        ),
      );

  Widget _dot(Color c) => Container(width: 10, height: 10, color: c);

  Widget _pixelColumn(double frac, Color color) {
    const blocks = 12;
    final on = frac > 0 ? math.max(1, (frac.clamp(0.0, 1.0) * blocks).ceil()) : 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(blocks, (i) {
        final lit = (blocks - i) <= on;
        return Container(
          height: 6,
          margin: const EdgeInsets.only(top: 2),
          color: lit ? color : alpha(Pal.line, 0.5),
        );
      }),
    );
  }

  Widget _segBar(double frac, Color color, {int segments = 24, double? mark}) {
    // anything above zero gets at least one block, so a card shown once still shows
    final raw = (frac.clamp(0.0, 1.0) * segments).round();
    final on = frac > 0 && raw == 0 ? 1 : raw;
    // very dark card colours vanish on the dark panel: lift them a little
    if (color.computeLuminance() < 0.12) color = Color.lerp(color, Colors.white, 0.45)!;
    final m = mark == null ? -1 : (mark * segments).round();
    return Row(
      children: List.generate(
        segments,
        (i) => Expanded(
          child: Container(
            height: 12,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            color: i == m ? Colors.white : (i < on ? color : Pal.line),
          ),
        ),
      ),
    );
  }
}

/// A small line of your last times to barcode, with the 2s goal dotted in.
class _Spark extends CustomPainter {
  _Spark(this.v);
  final List<int> v;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(4000, v.reduce(math.max)).toDouble();
    double y(num ms) => size.height - (ms / top).clamp(0.0, 1.0) * size.height;
    final goal = Paint()..color = alpha(Colors.white, 0.35);
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, y(2000), 3, 1), goal);
    }
    final p = Path();
    for (var i = 0; i < v.length; i++) {
      final x = v.length == 1 ? 0.0 : i / (v.length - 1) * size.width;
      if (i == 0) {
        p.moveTo(x, y(v[i]));
      } else {
        p.lineTo(x, y(v[i]));
      }
    }
    canvas.drawPath(
        p,
        Paint()
          ..color = Pal.good
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawCircle(Offset(size.width, y(v.last)), 3.5, Paint()..color = Pal.good);
  }

  @override
  bool shouldRepaint(covariant _Spark old) => old.v != v;
}

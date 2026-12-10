import 'package:flutter/material.dart';

import 'statement.dart';
import 'store.dart';
import 'today.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.store});
  final Store store;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  int _range = 14; // days

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final all = store.usage;
        int countOn(DateTime d) => all.where((e) {
              final x = DateTime.fromMillisecondsSinceEpoch(e.value);
              return x.year == d.year && x.month == d.month && x.day == d.day;
            }).length;
        final days = List.generate(
            _range, (i) => today.subtract(Duration(days: _range - 1 - i)));
        final counts = days.map(countOn).toList();
        final maxC = counts.fold<int>(1, (a, b) => b > a ? b : a);
        final week = all
            .where((e) => DateTime.fromMillisecondsSinceEpoch(e.value)
                .isAfter(today.subtract(const Duration(days: 6))))
            .length;
        var streak = 0;
        for (var i = 0; i < 365; i++) {
          if (countOn(today.subtract(Duration(days: i))) > 0) {
            streak++;
          } else if (i > 0) {
            break;
          }
        }
        final ranked = store.sortedByUse(store.cards).where((c) => c.uses > 0).toList();
        final topUses = ranked.isEmpty ? 1 : ranked.first.uses;
        final pointsCards = store.cards.where((c) => c.type == 'points');
        final pointsValue = pointsCards.fold<double>(0, (a, c) {
          final r = c.n('rate', 0);
          return a + (r > 0 ? c.n('points') / r : 0);
        });
        final giftLeft = store.cards
            .where((c) => c.type == 'gift')
            .fold<double>(0, (a, c) => a + c.n('balance').toDouble());
        final ttb = store.medianTtb;
        final slow = store.slowestCard;

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
            children: [
              Text('Stats',
                  style: ui(34,
                      weight: FontWeight.w800, color: Colors.white, spacing: -1)),
              Text('COUNTED ON THIS PHONE · NEVER UPLOADED',
                  style: pixel(9, color: Pal.muted)),
              const SizedBox(height: 16),
              // last month as a long receipt
              Pressable(
                onTap: () => openStatement(context, store),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: paperOf(store), borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    const Icon(Icons.receipt_long_rounded, color: Color(0xFF16141A)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('MONTHLY STATEMENT', style: mono(24, color: const Color(0xFF16141A))),
                    ),
                    Text('OPEN >', style: mono(20, color: const Color(0xFF16141A))),
                  ]),
                ),
              ),
              if (store.flag('measure'))
                Panel(
                  tag: 'S-00',
                  title: 'TIME TO BARCODE',
                  border: alpha(Pal.good, 0.4),
                  color: const Color(0xFF0F1A14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(ttb == null ? '--' : '${(ttb / 1000).toStringAsFixed(1)}s',
                          style: mono(76, color: Pal.good)),
                      Text(
                          ttb == null
                              ? 'Open the app and show a card. The median shows up here.'
                              : 'Median from opening the app to a barcode on screen. Goal: under 2s.',
                          style: ui(14, color: Pal.ink, height: 1.4)),
                      if (ttb != null) ...[
                        const SizedBox(height: 12),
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
                      if (slow != null) ...[
                        const SizedBox(height: 12),
                        Text(
                            'Slowest card: ${slow.key.name}, ${(slow.value / 1000).toStringAsFixed(1)}s. A shorter name makes it quicker to search.',
                            style: ui(13, color: Pal.muted, height: 1.4)),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.45,
                children: [
                  _kpi('SHOWS', '${all.length}', 'all time'),
                  _kpi('THIS WEEK', '$week', 'last 7 days'),
                  _kpi('STREAK', '$streak', streak == 1 ? 'day' : 'days'),
                  _kpi('CARDS', '${store.cards.length}',
                      '${store.upcomingTickets.length} upcoming tickets'),
                ],
              ),
              const SizedBox(height: 12),
              Panel(
                tag: 'S-01',
                title: 'SHOWS PER DAY',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final r in const [7, 14, 30])
                    GestureDetector(
                      onTap: () => setState(() => _range = r),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _range == r ? Pal.ink : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _range == r ? Pal.ink : Pal.line),
                        ),
                        child: Text('${r}D',
                            style: pixel(9,
                                color: _range == r ? Colors.black : Pal.ink)),
                      ),
                    ),
                ]),
                child: SizedBox(
                  height: 140,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < days.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1.5),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (_range <= 14 && counts[i] > 0)
                                  Text('${counts[i]}', style: mono(16)),
                                _pixelColumn(counts[i] / maxC,
                                    i == days.length - 1 ? store.accent : Pal.ink),
                                const SizedBox(height: 4),
                                Text(
                                    _range <= 14
                                        ? daysShort[days[i].weekday - 1][0]
                                        : (i % 5 == 0 ? '${days[i].day}' : ''),
                                    style: pixel(7, color: Pal.faint)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Panel(
                tag: 'S-02',
                title: 'MOST USED',
                child: ranked.isEmpty
                    ? Text('Nothing yet. Show a card and it lands here.',
                        style: ui(15, color: Pal.muted))
                    : Column(children: [
                        for (final c in ranked.take(8))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(children: [
                              CardChip.of(c, size: 34),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 90,
                                child: Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ui(14, weight: FontWeight.w700)),
                              ),
                              Expanded(child: _segBar(c.uses / topUses, c.main, segments: 16)),
                              const SizedBox(width: 10),
                              Text('${c.uses}', style: mono(22)),
                            ]),
                          ),
                      ]),
              ),
              const SizedBox(height: 12),
              Panel(
                tag: 'S-03',
                title: 'BY TYPE',
                child: Column(children: [
                  for (final t in cardTypes)
                    if (store.cards.any((c) => c.type == t.id))
                      Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        decoration: const BoxDecoration(
                            border: Border(top: BorderSide(color: Pal.line))),
                        child: Row(children: [
                          Expanded(child: Text(t.label, style: pixel(10))),
                          Text(
                              '${store.cards.where((c) => c.type == t.id).length} CARDS · ${store.cards.where((c) => c.type == t.id).fold<int>(0, (a, c) => a + c.uses)} SHOWS',
                              style: pixel(9, color: Pal.muted)),
                        ]),
                      ),
                ]),
              ),
              if (pointsValue > 0 || giftLeft > 0) ...[
                const SizedBox(height: 12),
                Panel(
                  tag: 'S-04',
                  title: 'WHAT YOUR WALLET IS WORTH',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(aed(pointsValue + giftLeft), style: mono(56, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(
                        '${aed(pointsValue)} in points · ${aed(giftLeft)} on gift cards',
                        style: ui(14, color: Pal.muted)),
                  ]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _kpi(String label, String value, String sub) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Pal.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Pal.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: pixel(9, color: Pal.muted)),
            const Spacer(),
            Text(value, style: mono(48, color: Colors.white)),
            Text(sub, style: ui(12, color: Pal.faint)),
          ],
        ),
      );

  Widget _pixelColumn(double frac, Color color) {
    const blocks = 12;
    final on = (frac.clamp(0.0, 1.0) * blocks).ceil();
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

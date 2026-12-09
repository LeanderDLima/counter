import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'seats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';

/// '21:15' on the day of [day], or null.
DateTime? timeOn(DateTime? day, String hhmm) {
  if (day == null) return null;
  final m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(hhmm);
  if (m == null) return null;
  final h = int.parse(m.group(1)!), mi = int.parse(m.group(2)!);
  if (h > 23 || mi > 59) return null;
  var d = DateTime(day.year, day.month, day.day, h, mi);
  // a time after midnight belongs to the next day
  if (d.isBefore(day.subtract(const Duration(hours: 3)))) d = d.add(const Duration(days: 1));
  return d;
}

String hm(DateTime? d) => d == null ? '--:--' : clockLabel(d);

Widget _row(String k, String v, {Color color = Colors.white, Widget? trailing}) => Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
      child: Row(children: [
        Expanded(child: Text(k, style: pixel(9, color: Pal.muted))),
        Flexible(
          child: Text(v,
              textAlign: TextAlign.right,
              style: ui(16, weight: FontWeight.w700, color: color)),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ]),
    );

// ---------------------------------------------------------------------------
// Tickets: something different for each kind
// ---------------------------------------------------------------------------

class TicketExtras extends StatelessWidget {
  const TicketExtras({super.key, required this.store, required this.card});
  final Store store;
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final k = ticketKindOf(c);
    final w = c.date('when');
    final now = DateTime.now();
    final out = <Widget>[];
    switch (k.id) {
      case 'movie':
        final ads = c.n('ads', 20).toInt();
        final film = w?.add(Duration(minutes: ads));
        out.add(Panel(
          tag: 'F-01',
          title: 'THE FILM',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('ACTUALLY STARTS', style: pixel(9, color: Pal.muted)),
            Text(hm(film), style: mono(64, color: Colors.white)),
            Text('AFTER ~$ads MIN OF ADS AND TRAILERS. NO NEED TO RUSH.',
                style: pixel(8, color: c.main)),
            if (c.s('snack').isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('SNACK PICKUP', style: pixel(9, color: Pal.muted)),
              const SizedBox(height: 4),
              Text(c.s('snack'), style: mono(34, color: Colors.white)),
            ],
            if (c.s('format2').isNotEmpty || c.s('rating').isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (c.s('format2').isNotEmpty) Tag(c.s('format2').toUpperCase(), color: c.main),
                if (c.s('rating').isNotEmpty) Tag(c.s('rating').toUpperCase(), color: Pal.line, fg: Pal.ink),
              ]),
            ],
          ]),
        ));
        break;
      case 'concert':
        final doors = w?.subtract(Duration(minutes: c.n('doors', k.doors).toInt()));
        final steps = <MapEntry<String, DateTime?>>[
          MapEntry('DOORS', doors),
          if (c.s('support').isNotEmpty) MapEntry(c.s('support').toUpperCase(), w),
          MapEntry('HEADLINER', timeOn(w, c.s('headliner')) ?? (c.s('support').isEmpty ? w : null)),
          if (c.s('curfew').isNotEmpty) MapEntry('CURFEW', timeOn(w, c.s('curfew'))),
        ];
        var current = -1;
        for (var i = 0; i < steps.length; i++) {
          final t = steps[i].value;
          if (t != null && now.isAfter(t)) current = i;
        }
        out.add(Panel(
          tag: 'C-02',
          title: 'SET TIMES',
          child: Column(children: [
            for (var i = 0; i < steps.length; i++)
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
                child: Row(children: [
                  Container(
                    width: 12,
                    height: 12,
                    color: i == current ? c.main : (i < current ? Pal.muted : Pal.line),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(steps[i].key,
                        style: ui(16,
                            weight: FontWeight.w700,
                            color: i == current ? c.main : Colors.white)),
                  ),
                  Text(hm(steps[i].value), style: mono(28, color: Colors.white)),
                ]),
              ),
            if (c.s('zone').isNotEmpty || c.s('gate').isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    [
                      if (c.s('zone').isNotEmpty) 'ZONE ${c.s('zone').toUpperCase()}',
                      if (c.s('gate').isNotEmpty) 'ENTER AT ${c.s('gate').toUpperCase()}',
                    ].join(' · '),
                    style: pixel(9, color: c.main)),
              ),
            ],
          ]),
        ));
        break;
      case 'sport':
        final h = c.n('scoreH').toInt(), a = c.n('scoreA').toInt();
        Widget team(String name, String key, int score) => Expanded(
              child: Column(children: [
                Text(name.isEmpty ? (key == 'scoreH' ? 'HOME' : 'AWAY') : name.toUpperCase(),
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: ui(17, weight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 4),
                Text('$score', style: mono(72, color: Colors.white)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _miniBtn('–', () {
                    if (score > 0) store.update(c, (x) => x.data[key] = score - 1);
                  }),
                  const SizedBox(width: 8),
                  _miniBtn('+', () {
                    HapticFeedback.mediumImpact();
                    store.update(c, (x) => x.data[key] = score + 1);
                  }, color: c.main),
                ]),
              ]),
            );
        out.add(Panel(
          tag: 'M-02',
          title: c.s('comp').isEmpty ? 'MATCH' : c.s('comp').toUpperCase(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              team(c.s('home'), 'scoreH', h),
              Padding(
                padding: const EdgeInsets.only(top: 34),
                child: Text('VS', style: pixel(12, color: Pal.muted)),
              ),
              team(c.s('away'), 'scoreA', a),
            ]),
            const SizedBox(height: 8),
            Text('KEEP SCORE AS IT HAPPENS. SAVED ON THIS PHONE, FOR THE MEMORIES.',
                textAlign: TextAlign.center, style: pixel(7, color: Pal.faint)),
            if (c.s('block').isNotEmpty || c.s('gate').isNotEmpty) ...[
              const SizedBox(height: 8),
              _row('GATE · BLOCK',
                  [c.s('gate'), c.s('block')].where((e) => e.isNotEmpty).join(' · ')),
            ],
          ]),
        ));
        break;
      case 'theatre':
        final iv = c.n('interval').toInt();
        final at = iv > 0 ? w?.add(Duration(minutes: iv)) : null;
        out.add(Panel(
          tag: 'H-01',
          title: 'THE PERFORMANCE',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (at != null) ...[
              Text('INTERVAL AT', style: pixel(9, color: Pal.muted)),
              Text(hm(at), style: mono(64, color: Colors.white)),
              Text(
                  now.isBefore(at)
                      ? 'ORDER INTERVAL DRINKS BEFORE THE SHOW TO SKIP THE QUEUE'
                      : 'SECOND HALF',
                  style: pixel(8, color: c.main)),
              const SizedBox(height: 10),
            ],
            if (c.s('level').isNotEmpty) _row('LEVEL', c.s('level')),
            if (c.s('dress').isNotEmpty) _row('DRESS CODE', c.s('dress')),
            if (c.s('cast').isNotEmpty) _row('CAST', c.s('cast')),
          ]),
        ));
        break;
      case 'park':
        final closes = timeOn(w, c.s('closes'));
        if (closes != null) {
          final left = closes.difference(now);
          out.add(Panel(
            tag: 'K-01',
            title: 'PARK HOURS',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(left.isNegative ? 'PARK CLOSED' : 'TIME LEFT TODAY',
                  style: pixel(9, color: Pal.muted)),
              Text(left.isNegative ? 'CLOSED' : countdown(left),
                  style: mono(64, color: Colors.white)),
              Text('CLOSES ${hm(closes)}', style: pixel(8, color: c.main)),
              if (c.s('express').isNotEmpty) ...[
                const SizedBox(height: 8),
                _row('EXPRESS PASS', c.s('express')),
              ],
            ]),
          ));
          out.add(const SizedBox(height: 12));
        }
        out.add(PlanChecklist(store: store, card: c));
        break;
      case 'event':
        if (c.s('days').isNotEmpty || c.s('zone').isNotEmpty || c.s('gate').isNotEmpty) {
          out.add(Panel(
            tag: 'E-01',
            title: 'THE EVENT',
            child: Column(children: [
              if (c.s('days').isNotEmpty) _row('DAYS VALID', c.s('days')),
              if (c.s('zone').isNotEmpty) _row('HALL / ZONE', c.s('zone')),
              if (c.s('gate').isNotEmpty) _row('ENTRANCE', c.s('gate')),
            ]),
          ));
          out.add(const SizedBox(height: 12));
        }
        out.add(PlanChecklist(store: store, card: c));
        break;
    }
    if (c.s('ref').isNotEmpty) {
      if (out.isNotEmpty) out.add(const SizedBox(height: 12));
      out.add(Panel(
        tag: 'B-01',
        title: 'BOOKING REF',
        trailing: GestureDetector(
          onTap: () {
            Clipboard.setData(ClipboardData(text: c.s('ref')));
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('BOOKING REF COPIED')));
          },
          child: Text('COPY', style: pixel(9, color: c.main)),
        ),
        child: Text(c.s('ref'), style: mono(40, color: Colors.white)),
      ));
    }
    if (out.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out),
    );
  }
}

Widget _miniBtn(String label, VoidCallback onTap, {Color color = Pal.surface2}) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 52,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Pal.line),
        ),
        child: Text(label, style: mono(30, color: onColor(color))),
      ),
    );

// ---------------------------------------------------------------------------
// Points: what a purchase earns you
// ---------------------------------------------------------------------------

class PointsCalc extends StatefulWidget {
  const PointsCalc({super.key, required this.card});
  final CardItem card;

  @override
  State<PointsCalc> createState() => _PointsCalcState();
}

class _PointsCalcState extends State<PointsCalc> {
  final _spend = TextEditingController();

  @override
  void dispose() {
    _spend.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final earn = c.n('earn', 1);
    final rate = c.n('rate', 100);
    final spend = double.tryParse(_spend.text.replaceAll(',', '')) ?? 0;
    final pts = spend * earn;
    final goal = c.n('goal');
    final after = c.n('points') + pts;
    return Panel(
      tag: 'V-02',
      title: 'EARN CALCULATOR',
      trailing: c.s('tier').isEmpty ? null : Tag(c.s('tier').toUpperCase(), color: c.main),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _spend,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          style: mono(34, color: Colors.white),
          decoration: InputDecoration(labelText: 'IF I SPEND ($currencyLabel)', hintText: '250'),
        ),
        const SizedBox(height: 12),
        Text(spend <= 0 ? '—' : '+${groupDigits(pts)} PTS',
            style: mono(56, color: spend <= 0 ? Pal.faint : c.main)),
        if (spend > 0)
          Text(
              [
                if (rate > 0) 'WORTH ≈ ${aed(pts / rate)}',
                'YOU\'D HAVE ${groupDigits(after)}',
                if (goal > 0 && after >= goal) 'REWARD UNLOCKED',
              ].join(' · '),
              style: pixel(9, color: Pal.muted)),
        const SizedBox(height: 6),
        Text('${groupDigits(earn)} PTS PER $currencyLabel 1 SPENT · CHANGE IT IN EDIT',
            style: pixel(7, color: Pal.faint)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Stamps: at your pace, when is the freebie?
// ---------------------------------------------------------------------------

void logStamp(CardItem x) {
  final l = (x.data['stampLog'] is List)
      ? (x.data['stampLog'] as List).whereType<num>().map((e) => e.toInt()).toList()
      : <int>[];
  l.add(DateTime.now().millisecondsSinceEpoch);
  if (l.length > 60) l.removeRange(0, l.length - 60);
  x.data['stampLog'] = l;
}

class StampPace extends StatelessWidget {
  const StampPace({super.key, required this.card});
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final log = (c.data['stampLog'] is List)
        ? (c.data['stampLog'] as List).whereType<num>().map((e) => e.toInt()).toList()
        : <int>[];
    if (log.isEmpty) return const SizedBox.shrink();
    final last = DateTime.fromMillisecondsSinceEpoch(log.last);
    final ago = DateTime.now().difference(last).inDays;
    final left = c.n('total', 10).toInt() - c.n('stamps').toInt();
    String? pace;
    if (log.length >= 2 && left > 0) {
      final span = log.last - log.first;
      final avgDays = span / (log.length - 1) / 86400000;
      final days = (avgDays * left).ceil();
      final when = DateTime.now().add(Duration(days: days));
      pace = days <= 0
          ? 'AT YOUR PACE · FREE TODAY'
          : 'AT YOUR PACE · FREE IN ~$days DAY${days == 1 ? '' : 'S'} (${dateLabel(when)})';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        tag: 'S-02',
        title: 'YOUR PACE',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(ago == 0 ? 'LAST STAMP TODAY' : 'LAST STAMP ${ago}D AGO',
              style: mono(34, color: Colors.white)),
          if (pace != null) Text(pace, style: pixel(9, color: c.main)),
          Text('${log.length} STAMPS LOGGED SINCE ${dateLabel(DateTime.fromMillisecondsSinceEpoch(log.first))}',
              style: pixel(7, color: Pal.faint)),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Membership: cost per visit, guest passes, opening hours
// ---------------------------------------------------------------------------

class MemberValue extends StatelessWidget {
  const MemberValue({super.key, required this.store, required this.card});
  final Store store;
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final fee = c.n('fee');
    final guests = c.n('guests').toInt();
    final hours = c.s('hours');
    final v = c.visitsThisMonth();
    if (fee <= 0 && guests <= 0 && hours.isEmpty) {
      return Panel(
        tag: 'M-03',
        title: 'IS IT WORTH IT?',
        child: Text('Add the monthly fee when you edit this card, and COUNTER works out what each visit costs you.',
            style: ui(14, color: Pal.muted, height: 1.4)),
      );
    }
    final per = fee > 0 ? fee / (v == 0 ? 1 : v) : 0;
    // 'worth it' when a visit costs under a quarter of the fee (4+ visits)
    final worth = fee > 0 ? (v / 8).clamp(0.0, 1.0) : 0.0;
    return Panel(
      tag: 'M-03',
      title: 'IS IT WORTH IT?',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (fee > 0) ...[
          Text(v == 0 ? 'NO VISITS YET THIS MONTH' : 'EACH VISIT COST YOU',
              style: pixel(9, color: Pal.muted)),
          Text(v == 0 ? aed(fee) : aed(per), style: mono(64, color: Colors.white)),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < 16; i++)
              Expanded(
                child: Container(
                  height: 12,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  color: i < (worth * 16).round()
                      ? Color.lerp(Pal.warn, Pal.good, i / 15)
                      : Pal.line,
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Text(
              v >= 8
                  ? 'GREAT VALUE THIS MONTH'
                  : v >= 4
                      ? 'GETTING YOUR MONEY\'S WORTH'
                      : '${4 - v} MORE VISIT${4 - v == 1 ? '' : 'S'} TO MAKE IT WORTH IT',
              style: pixel(9, color: c.main)),
        ],
        if (guests > 0) ...[
          const SizedBox(height: 10),
          _row('GUEST PASSES LEFT', '$guests',
              trailing: _miniBtn('USE', () {
                HapticFeedback.mediumImpact();
                store.update(c, (x) => x.data['guests'] = guests - 1);
              }, color: c.main)),
        ],
        if (hours.isNotEmpty) _row('OPENING HOURS', hours),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Gift cards: split a bill between the card and you
// ---------------------------------------------------------------------------

class SplitBill extends StatefulWidget {
  const SplitBill({super.key, required this.card});
  final CardItem card;

  @override
  State<SplitBill> createState() => _SplitBillState();
}

class _SplitBillState extends State<SplitBill> {
  final _bill = TextEditingController();

  @override
  void dispose() {
    _bill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final bal = c.n('balance').toDouble();
    final bill = double.tryParse(_bill.text.replaceAll(',', '')) ?? 0;
    final card = math.min(bill, bal);
    final you = bill - card;
    return Panel(
      tag: 'G-03',
      title: 'AT THE TILL',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _bill,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          style: mono(34, color: Colors.white),
          decoration: InputDecoration(labelText: 'THE BILL ($currencyLabel)', hintText: '180'),
        ),
        if (bill > 0) ...[
          const SizedBox(height: 10),
          _row('GIFT CARD PAYS', aed(card), color: c.main),
          _row('YOU PAY', aed(you)),
          _row('LEFT ON THE CARD AFTER', aed(bal - card)),
        ],
        if (c.s('where').isNotEmpty) ...[
          const SizedBox(height: 6),
          _row('WORKS AT', c.s('where')),
        ],
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// IDs: when the card itself runs out
// ---------------------------------------------------------------------------

class IdExpiry extends StatelessWidget {
  const IdExpiry({super.key, required this.card});
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final e = c.date('idExpiry');
    if (e == null && c.s('issuer').isEmpty) return const SizedBox.shrink();
    final d = e == null ? 0 : daysUntil(e);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        tag: 'I-02',
        title: 'THE CARD ITSELF',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (e != null) ...[
            Text(d < 0 ? 'EXPIRED' : 'VALID FOR', style: pixel(9, color: Pal.muted)),
            Text(d < 0 ? dateLabel(e) : inDays(d),
                style: mono(56, color: d <= 30 ? Pal.warn : Colors.white)),
            Text('EXPIRES ${dateLabel(e)}${d <= 60 && d >= 0 ? ' · TIME TO RENEW' : ''}',
                style: pixel(9, color: d <= 60 ? Pal.warn : c.main)),
          ],
          if (c.s('issuer').isNotEmpty) _row('ISSUED BY', c.s('issuer')),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Smart suggestion: the card you probably need right now. Never opens it.
// ---------------------------------------------------------------------------

class Suggestion {
  const Suggestion(this.card, this.why);
  final CardItem card;
  final String why;
}

Suggestion? suggestNow(Store s) {
  final now = DateTime.now();
  for (final t in s.upcomingTickets) {
    final w = t.date('when');
    if (w == null) continue;
    final d = w.difference(now);
    if (d.inMinutes <= 180 && d.inMinutes > -30) {
      return Suggestion(t, d.isNegative ? 'STARTED ${hm(w)}' : 'STARTS ${hm(w)}');
    }
  }
  Suggestion? best;
  var bestScore = 0.0;
  final mins = now.hour * 60 + now.minute;
  for (final c in s.activeCards) {
    if (c.log.length < 3) continue;
    if (c.lastUsed != null && now.millisecondsSinceEpoch - c.lastUsed! < 2 * 3600000) continue;
    var score = 0.0;
    for (final t in c.log) {
      final d = DateTime.fromMillisecondsSinceEpoch(t);
      final m = d.hour * 60 + d.minute;
      var diff = (m - mins).abs();
      if (diff > 720) diff = 1440 - diff;
      if (diff <= 45) {
        score += 1;
        if (d.weekday == now.weekday) score += 0.5;
      }
    }
    if (score > bestScore) {
      bestScore = score;
      best = Suggestion(c, 'YOU USUALLY SHOW IT AROUND NOW');
    }
  }
  return bestScore >= 3 ? best : null;
}

class SuggestBar extends StatelessWidget {
  const SuggestBar(
      {super.key, required this.store, required this.s, required this.onOpen, required this.onHide});
  final Store store;
  final Suggestion s;
  final VoidCallback onOpen;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final c = s.card;
    return Pressable(
      onTap: onOpen,
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(colors: [alpha(c.main, 0.35), alpha(c.second, 0.12)]),
          border: Border.all(color: alpha(c.main, 0.6)),
        ),
        padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
        child: Row(children: [
          CardChip.of(c, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SUGGESTED · ${s.why}', style: pixel(7, color: c.main)),
                const SizedBox(height: 2),
                Text(c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui(17, weight: FontWeight.w800, color: Colors.white)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Hide suggestion',
            onPressed: onHide,
            icon: const Icon(Icons.close_rounded, size: 18, color: Pal.muted),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Use it or lose it: anything running out soon
// ---------------------------------------------------------------------------

List<MapEntry<CardItem, String>> expiringSoon(Store s) {
  final out = <MapEntry<CardItem, String>>[];
  for (final c in s.activeCards) {
    final a = alertOf(c);
    if (a == null || a == 'REWARD READY') continue;
    out.add(MapEntry(c, a));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Theme packs: one tap sets the app colour
// ---------------------------------------------------------------------------

const themePacks = <MapEntry<String, int>>[
  MapEntry('CLASSIC', 0xFFE5484D),
  MapEntry('GAME BOY', 0xFF9BBC0F),
  MapEntry('AMBER CRT', 0xFFFFB000),
  MapEntry('CGA', 0xFF55FFFF),
  MapEntry('VAPORWAVE', 0xFFFF71CE),
  MapEntry('MATRIX', 0xFF00FF41),
  MapEntry('COBALT', 0xFF3D7BFF),
  MapEntry('PAPER', 0xFFECE8DF),
];

// ---------------------------------------------------------------------------
// Easter egg: BYTE, a pixel pet that grows every time you use a card.
// Find it by typing /byte in search, or tapping the settings footer 7 times.
// ---------------------------------------------------------------------------

const _petStages = <List<String>>[
  [
    '............',
    '....####....',
    '...######...',
    '..########..',
    '..##.##.##..',
    '..########..',
    '..##.##.##..',
    '..########..',
    '...######...',
    '....####....',
    '............',
    '............',
  ],
  [
    '............',
    '............',
    '....####....',
    '...######...',
    '..##.##.##..',
    '..########..',
    '..##....##..',
    '...######...',
    '....#..#....',
    '...##..##...',
    '............',
    '............',
  ],
  [
    '...#....#...',
    '...##..##...',
    '..########..',
    '.##.####.##.',
    '.##########.',
    '.###....###.',
    '..##.##.##..',
    '..########..',
    '.#.######.#.',
    '...#....#...',
    '..##....##..',
    '............',
  ],
  [
    '..#......#..',
    '..##.##.##..',
    '.##########.',
    '##.######.##',
    '############',
    '###.####.###',
    '.###....###.',
    '..########..',
    '#.########.#',
    '#.#......#.#',
    '..##....##..',
    '.###....###.',
  ],
];

class PetPage extends StatefulWidget {
  const PetPage({super.key, required this.store});
  final Store store;

  @override
  State<PetPage> createState() => _PetPageState();
}

class _PetPageState extends State<PetPage> with SingleTickerProviderStateMixin {
  late final AnimationController _bob =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final uses = s.all.fold<int>(0, (a, c) => a + c.uses);
    final level = uses ~/ 10;
    final stage = level == 0 ? 0 : level < 5 ? 1 : level < 15 ? 2 : 3;
    const names = ['AN EGG', 'BABY BYTE', 'TEEN BYTE', 'MEGA BYTE'];
    final toNext = 10 - uses % 10;
    return Scaffold(
      appBar: AppBar(title: const Text('BYTE')),
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _bob,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, -10 * Curves.easeInOut.transform(_bob.value)),
              child: child,
            ),
            child: PixelArt(_petStages[stage], size: 180, ink: s.accent, accent: s.accent),
          ),
          const SizedBox(height: 24),
          Text(names[stage], style: mono(56, color: Colors.white)),
          Text('LEVEL $level · $uses CARDS SHOWN', style: pixel(10, color: Pal.muted)),
          const SizedBox(height: 8),
          Text('SHOW $toNext MORE TO LEVEL UP', style: pixel(9, color: s.accent)),
          const SizedBox(height: 30),
          Text('BYTE LIVES ON YOUR PHONE AND EATS BARCODES.',
              style: pixel(8, color: Pal.faint)),
        ]),
      ),
    );
  }
}

/// A short timer that rebuilds a widget every second (for countdowns).
class Ticker1s extends StatefulWidget {
  const Ticker1s({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  State<Ticker1s> createState() => _Ticker1sState();
}

class _Ticker1sState extends State<Ticker1s> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'pixel.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

/// Talks to MainActivity: brightness up and screen awake while a barcode
/// is showing, back to normal when you leave.
const _screen = MethodChannel('counter/screen');

Future<void> setCounterScreen({required bool bright, required bool awake}) async {
  try {
    await _screen.invokeMethod<void>(
        'counterMode', <String, bool>{'bright': bright, 'awake': awake});
  } catch (_) {}
}

/// Opens a card with a soft zoom, fade and blur.
Future<void> openCard(BuildContext context, Store store, CardItem c) {
  final motion = store.flag('motion');
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: motion ? 420 : 0),
    reverseTransitionDuration: Duration(milliseconds: motion ? 300 : 0),
    pageBuilder: (context, a, b) => CardView(store: store, cardId: c.id),
    transitionsBuilder: (context, a, b, child) {
      final v = Curves.easeOutCubic.transform(a.value);
      return Opacity(
        opacity: v,
        child: Transform.scale(
          scale: 0.92 + 0.08 * v,
          child: ImageFiltered(
            enabled: v < 0.98,
            imageFilter:
                dui.ImageFilter.blur(sigmaX: 12 * (1 - v), sigmaY: 12 * (1 - v)),
            child: child,
          ),
        ),
      );
    },
  ));
}

class CardView extends StatefulWidget {
  const CardView({super.key, required this.store, required this.cardId});
  final Store store;
  final String cardId;

  @override
  State<CardView> createState() => _CardViewState();
}

class _CardViewState extends State<CardView> {
  bool _big = false;
  Timer? _tick;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    setCounterScreen(
        bright: store.flag('brightness'), awake: store.flag('awake'));
    final c = store.byId(widget.cardId);
    if (c != null && c.type == 'ticket') {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    setCounterScreen(bright: false, awake: false);
    super.dispose();
  }

  void _tapFeedback() => haptic(store.flag('haptics'));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = store.byId(widget.cardId);
        if (c == null) return const Scaffold(body: SizedBox.shrink());
        final t = typeOf(c.type);
        final a = c.main, b = c.second;
        final alert = alertOf(c);
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            leadingWidth: 120,
            leading: TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
              label: Text('BACK', style: pixel(11)),
            ),
            actions: [
              if (store.flag('brightness'))
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(child: _LiveChip(color: a)),
                ),
            ],
          ),
          body: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 560,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.6, -0.95),
                    radius: 1.2,
                    colors: [alpha(a, 0.5), alpha(b, 0.15), Colors.black],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 60, 16, 40),
                children: [
                  _face(c, t),
                  const SizedBox(height: 12),
                  BarcodeView(
                    code: c.code,
                    format: c.format,
                    height: _big ? 140 : 96,
                    numberSize: _big ? 22 : 15,
                    quiet: store.number('quiet').toDouble(),
                    hideNumber: store.flag('hideNumbers'),
                    rotate: store.opt('rotate') == 'on',
                  ),
                  if (alert != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: alpha(Pal.warn, 0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: alpha(Pal.warn, 0.4)),
                      ),
                      child: Text('⚠ $alert', style: pixel(11, color: Pal.warn)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                        child: SoftButton(
                            label: _big ? 'Smaller' : 'Bigger',
                            onPressed: () => setState(() => _big = !_big))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: SoftButton(
                            label: 'Copy',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: c.code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('NUMBER COPIED')));
                            })),
                    const SizedBox(width: 8),
                    Expanded(
                        child: SoftButton(
                            label: 'Edit',
                            onPressed: () =>
                                openAddCard(context, store, editing: c))),
                  ]),
                  const SizedBox(height: 14),
                  ..._typePanels(c),
                  if (c.note.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Panel(
                        tag: 'N-01',
                        title: 'NOTE',
                        child: Text(c.note, style: ui(16, height: 1.4))),
                  ],
                  if (store.flag('raw')) ...[
                    const SizedBox(height: 12),
                    _raw(c),
                  ],
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _face(CardItem c, CardType t) {
    final fg = onColor(c.main);
    return Container(
      height: 150,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: alpha(c.main, 0.7)),
        boxShadow: [
          BoxShadow(
              color: alpha(c.main, 0.3), blurRadius: 50, offset: const Offset(0, 20))
        ],
      ),
      child: LiveGradient(
        a: c.main,
        b: c.second,
        pattern: c.s('pattern', 'dots'),
        dither: store.flag('dither'),
        animate: store.flag('motion'),
        borderRadius: 25,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag('${store.tagOf(c)} · ${t.label}',
                        color: alpha(Colors.black, 0.35), fg: Colors.white),
                    const Spacer(),
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui(40,
                            weight: FontWeight.w800,
                            color: fg,
                            height: 1,
                            spacing: -1.4)),
                    const SizedBox(height: 6),
                    Text(summaryOf(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pixel(9, color: fg)),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.topRight,
                child: PixelArt(t.art, size: 64, ink: fg, accent: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _typePanels(CardItem c) {
    switch (c.type) {
      case 'points':
        return [_points(c)];
      case 'stamps':
        return [_stamps(c)];
      case 'member':
        return [_member(c)];
      case 'gift':
        return _gift(c);
      case 'id':
        return [_id(c)];
      case 'ticket':
        return [_ticket(c)];
      default:
        return const [];
    }
  }

  Widget _bar(double frac, Color color, {int segments = 24}) {
    final f = frac.clamp(0.0, 1.0);
    final on = (f * segments).round();
    return Row(
      children: List.generate(
        segments,
        (i) => Expanded(
          child: AnimatedContainer(
            duration: Duration(milliseconds: 200 + i * 12),
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            color: i < on ? color : Pal.line,
          ),
        ),
      ),
    );
  }

  Widget _big2(String value, String unit, {Color color = Colors.white}) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: mono(72, color: color)),
            ),
          ),
          const SizedBox(width: 8),
          Text(unit, style: pixel(12, color: Pal.muted)),
        ],
      );

  // ---------- points ----------
  Widget _points(CardItem c) {
    final pts = c.n('points');
    final rate = c.n('rate', 100);
    final goal = c.n('goal');
    final exp = c.date('expiry');
    return Panel(
      tag: 'V-01',
      title: "WHAT IT'S WORTH",
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _big2(groupDigits(pts), 'PTS'),
        if (rate > 0)
          Text('≈ ${aed(pts / rate)}  ·  ${groupDigits(rate)} PTS = AED 1',
              style: ui(15, color: Pal.muted)),
        if (goal > 0) ...[
          const SizedBox(height: 16),
          _bar(pts / goal, c.main),
          const SizedBox(height: 8),
          Text(
              pts >= goal
                  ? 'REWARD UNLOCKED · ${c.s('goalLabel', 'NEXT REWARD').toUpperCase()}'
                  : '${groupDigits(goal - pts)} TO ${c.s('goalLabel', 'NEXT REWARD').toUpperCase()}',
              style: pixel(10, color: c.main)),
        ],
        if (exp != null) ...[
          const SizedBox(height: 14),
          Text('EXPIRES ${dateLabel(exp)} · ${inDays(daysUntil(exp))}',
              style: pixel(10,
                  color: daysUntil(exp) <= 30 ? Pal.warn : Pal.muted)),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: BigButton(
              label: '+ Add points',
              color: c.main,
              height: 52,
              onPressed: () async {
                final v = await numberDialog(context, 'ADD POINTS', 'e.g. 120');
                if (v != null) {
                  _tapFeedback();
                  store.update(c, (x) => x.data['points'] = x.n('points') + v.round());
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SoftButton(
              label: '– Use points',
              height: 52,
              onPressed: () async {
                final v = await numberDialog(context, 'USE POINTS', 'e.g. 500');
                if (v != null) {
                  _tapFeedback();
                  store.update(c, (x) {
                    final n = x.n('points') - v.round();
                    x.data['points'] = n < 0 ? 0 : n;
                  });
                }
              },
            ),
          ),
        ]),
      ]),
    );
  }

  // ---------- stamps ----------
  Widget _stamps(CardItem c) {
    final s = c.n('stamps').toInt();
    final total = c.n('total', 10).toInt().clamp(1, 30);
    final ready = s >= total;
    final reward = c.s('reward', 'Free reward');
    return Panel(
      tag: 'S-01',
      title: 'STAMP CARD · ${reward.toUpperCase()}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(total, (i) {
            final on = i < s;
            return AnimatedScale(
              scale: on ? 1 : 0.92,
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 54,
                height: 54,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: on ? c.main : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: on ? c.main : Pal.line, width: 1.5),
                  boxShadow: on
                      ? [BoxShadow(color: alpha(c.main, 0.4), blurRadius: 14)]
                      : null,
                ),
                child: PixelArt(iconCup,
                    size: 34,
                    ink: on ? onColor(c.main) : Pal.line,
                    accent: on ? onColor(c.main) : Pal.line),
              ),
            );
          }),
        ),
        const SizedBox(height: 16),
        Text(ready ? 'REWARD READY' : 'FREE IN ${total - s}',
            style: mono(44, color: ready ? c.main : Colors.white)),
        Text(
            '$s OF $total STAMPS · REDEEMED ${c.n('redeemed').toInt()} TIME${c.n('redeemed').toInt() == 1 ? '' : 'S'}',
            style: pixel(9, color: Pal.muted)),
        const SizedBox(height: 16),
        if (ready)
          BigButton(
            label: 'Redeem: $reward',
            color: c.main,
            height: 56,
            onPressed: () {
              HapticFeedback.heavyImpact();
              store.update(c, (x) {
                x.data['stamps'] = 0;
                x.data['redeemed'] = x.n('redeemed').toInt() + 1;
              });
            },
          )
        else
          Row(children: [
            Expanded(
              flex: 3,
              child: BigButton(
                label: '+1 stamp',
                color: c.main,
                height: 56,
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  store.update(c, (x) => x.data['stamps'] = x.n('stamps').toInt() + 1);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SoftButton(
                label: '–1',
                height: 56,
                onPressed: s == 0
                    ? null
                    : () {
                        _tapFeedback();
                        store.update(
                            c, (x) => x.data['stamps'] = x.n('stamps').toInt() - 1);
                      },
              ),
            ),
          ]),
      ]),
    );
  }

  // ---------- membership ----------
  Widget _member(CardItem c) {
    final visits = c.visitsThisMonth();
    final renews = c.date('renews');
    final now = DateTime.now();
    final days = List.generate(14, (i) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: 13 - i));
      final hit = c.log.any((t) {
        final x = DateTime.fromMillisecondsSinceEpoch(t);
        return x.year == d.year && x.month == d.month && x.day == d.day;
      });
      return MapEntry(d, hit);
    });
    final plan = c.s('plan');
    return Panel(
      tag: 'M-01',
      title: plan.isEmpty ? 'MEMBERSHIP' : plan,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _big2('$visits', 'VISITS · ${monthsShort[now.month - 1]}'),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final e in days)
              Expanded(
                child: Column(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    color: e.value ? c.main : Pal.line,
                  ),
                  const SizedBox(height: 4),
                  Text(daysShort[e.key.weekday - 1][0],
                      style: pixel(7, color: Pal.faint)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('LAST 14 DAYS · COUNTED EACH TIME YOU SHOW THIS CARD',
            style: pixel(8, color: Pal.muted)),
        if (renews != null) ...[
          const SizedBox(height: 14),
          Text('RENEWS ${dateLabel(renews)} · ${inDays(daysUntil(renews))}',
              style: pixel(10,
                  color: daysUntil(renews) <= 14 ? Pal.warn : Pal.ink)),
        ],
      ]),
    );
  }

  // ---------- gift ----------
  List<Widget> _gift(CardItem c) {
    final bal = c.n('balance');
    final start = c.n('start');
    final exp = c.date('expiry');
    final pin = c.s('pin');
    final spends = (c.data['spends'] is List)
        ? List<dynamic>.from(c.data['spends'] as List)
        : <dynamic>[];
    return [
      Panel(
        tag: 'G-01',
        title: 'BALANCE',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _big2(bal.toStringAsFixed(2), 'AED'),
          if (start > 0) ...[
            const SizedBox(height: 12),
            _bar(bal / start, c.main),
            const SizedBox(height: 8),
            Text('${aed(start - bal)} SPENT OF ${aed(start)}',
                style: pixel(9, color: Pal.muted)),
          ],
          if (exp != null) ...[
            const SizedBox(height: 10),
            Text('VALID TO ${dateLabel(exp)} · ${inDays(daysUntil(exp))}',
                style: pixel(10,
                    color: daysUntil(exp) <= 30 ? Pal.warn : Pal.muted)),
          ],
          if (pin.isNotEmpty) ...[
            const SizedBox(height: 14),
            _PinRow(pin: pin),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              flex: 3,
              child: BigButton(
                label: 'Log a spend',
                color: c.main,
                height: 52,
                onPressed: () async {
                  final v = await numberDialog(context, 'SPENT (AED)', 'e.g. 45.50');
                  if (v != null && v > 0) {
                    _tapFeedback();
                    store.update(c, (x) {
                      final nb = x.n('balance') - v;
                      x.data['balance'] = nb < 0 ? 0 : double.parse(nb.toStringAsFixed(2));
                      final l = (x.data['spends'] is List)
                          ? List<dynamic>.from(x.data['spends'] as List)
                          : <dynamic>[];
                      l.add({'a': v, 't': DateTime.now().millisecondsSinceEpoch});
                      x.data['spends'] = l;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: SoftButton(
                label: 'Top up',
                height: 52,
                onPressed: () async {
                  final v = await numberDialog(context, 'TOP UP (AED)', 'e.g. 100');
                  if (v != null && v > 0) {
                    _tapFeedback();
                    store.update(c, (x) {
                      x.data['balance'] = double.parse((x.n('balance') + v).toStringAsFixed(2));
                      if (x.n('start') < x.n('balance')) x.data['start'] = x.data['balance'];
                    });
                  }
                },
              ),
            ),
          ]),
        ]),
      ),
      if (spends.isNotEmpty) ...[
        const SizedBox(height: 12),
        Panel(
          tag: 'G-02',
          title: 'SPENDS',
          child: Column(
            children: [
              for (final s in spends.reversed.take(8))
                if (s is Map)
                  Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Pal.line))),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                            dateLabel(DateTime.fromMillisecondsSinceEpoch(
                                (s['t'] as num? ?? 0).toInt())),
                            style: pixel(9, color: Pal.muted)),
                      ),
                      Text('– ${aed((s['a'] as num? ?? 0))}',
                          style: mono(24, color: Colors.white)),
                    ]),
                  ),
            ],
          ),
        ),
      ],
    ];
  }

  // ---------- id ----------
  Widget _id(CardItem c) {
    final due = c.date('due');
    final label = c.s('dueLabel');
    return Panel(
      tag: 'I-01',
      title: 'DUE DATES',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (due == null)
          Text('NOTHING DUE', style: mono(40, color: Pal.muted))
        else ...[
          _big2(inDays(daysUntil(due)), label.isEmpty ? 'DUE' : label.toUpperCase(),
              color: daysUntil(due) <= 3 ? Pal.warn : Colors.white),
          Text(dateLabel(due), style: pixel(10, color: Pal.muted)),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: SoftButton(
              label: due == null ? 'Set a due date' : 'Change',
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: due ?? DateTime.now().add(const Duration(days: 14)),
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (d == null || !mounted) return;
                final l = await textDialog(context, 'WHAT IS DUE?', 'e.g. 2 books',
                    initial: label);
                store.update(c, (x) {
                  x.data['due'] = d.millisecondsSinceEpoch;
                  x.data['dueLabel'] = l ?? label;
                });
              },
            ),
          ),
          if (due != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: SoftButton(
                label: 'Done',
                onPressed: () => store.update(c, (x) {
                  x.data.remove('due');
                  x.data.remove('dueLabel');
                }),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  // ---------- ticket ----------
  Widget _ticket(CardItem c) {
    final w = c.date('when');
    final d = w?.difference(DateTime.now());
    String status;
    String big;
    if (w == null || d == null) {
      status = 'NO DATE SET';
      big = '--:--:--';
    } else if (!d.isNegative) {
      status = 'STARTS IN';
      big = d.inHours >= 48 ? '${d.inDays} DAYS' : countdown(d);
    } else if (d.inHours > -3) {
      status = 'ON NOW';
      big = 'ENJOY';
    } else {
      status = 'ENDED';
      big = 'DONE';
    }
    Widget row(String k, String v) => Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Pal.line))),
          child: Row(children: [
            SizedBox(width: 90, child: Text(k, style: pixel(9, color: Pal.muted))),
            Expanded(
                child: Text(v,
                    textAlign: TextAlign.right,
                    style: ui(16, weight: FontWeight.w700, color: Colors.white))),
          ]),
        );
    return Panel(
      tag: 'T-01',
      title: 'STATUS BOARD',
      border: alpha(c.main, 0.5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(status, style: pixel(10, color: c.main)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(big, style: mono(80, color: Colors.white)),
        ),
        const SizedBox(height: 12),
        if (w != null) row('WHEN', dateTimeLabel(w)),
        if (c.s('venue').isNotEmpty) row('VENUE', c.s('venue')),
        if (c.s('seats').isNotEmpty) row('SEATS', c.s('seats')),
      ]),
    );
  }

  Widget _raw(CardItem c) {
    final enc = const JsonEncoder.withIndent('  ').convert({
      'id': c.id,
      'type': c.type,
      'code': c.code,
      'format': c.format,
      'shows': c.uses,
      'created': DateTime.fromMillisecondsSinceEpoch(c.created).toIso8601String(),
      'last': c.lastUsed == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(c.lastUsed!).toIso8601String(),
      'data': c.data,
    });
    return Panel(
      tag: 'R-01',
      title: 'RAW DATA',
      child: Text(enc, style: mono(18, color: Pal.muted, height: 1.2)),
    );
  }
}

class _LiveChip extends StatefulWidget {
  const _LiveChip({required this.color});
  final Color color;

  @override
  State<_LiveChip> createState() => _LiveChipState();
}

class _LiveChipState extends State<_LiveChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: alpha(Colors.black, 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: alpha(Colors.white, 0.2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        FadeTransition(
          opacity: _c,
          child: Container(width: 8, height: 8, color: widget.color),
        ),
        const SizedBox(width: 8),
        Text('BRIGHTNESS MAX', style: pixel(9)),
      ]),
    );
  }
}

class _PinRow extends StatefulWidget {
  const _PinRow({required this.pin});
  final String pin;

  @override
  State<_PinRow> createState() => _PinRowState();
}

class _PinRowState extends State<_PinRow> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _show = !_show),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: Pal.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Pal.line)),
        child: Row(children: [
          Text('PIN', style: pixel(10, color: Pal.muted)),
          const SizedBox(width: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(_show ? widget.pin : '••••',
                  key: ValueKey(_show), style: mono(30, color: Colors.white)),
            ),
          ),
          Text(_show ? 'TAP TO HIDE' : 'TAP TO SHOW',
              style: pixel(9, color: Pal.muted)),
        ]),
      ),
    );
  }
}

// ---------- dialogs ----------

Future<double?> numberDialog(BuildContext context, String title, String hint) async {
  final ctl = TextEditingController();
  final v = await showDialog<double>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: pixel(13)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: mono(36, color: Colors.white),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (s) => Navigator.pop(d, double.tryParse(s.replaceAll(',', ''))),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(
            onPressed: () =>
                Navigator.pop(d, double.tryParse(ctl.text.replaceAll(',', ''))),
            child: const Text('OK')),
      ],
    ),
  );
  return v;
}

Future<String?> textDialog(BuildContext context, String title, String hint,
    {String initial = ''}) async {
  final ctl = TextEditingController(text: initial);
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: pixel(13)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        style: ui(18, color: Colors.white),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (s) => Navigator.pop(d, s.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Skip')),
        FilledButton(
            onPressed: () => Navigator.pop(d, ctl.text.trim()),
            child: const Text('OK')),
      ],
    ),
  );
  return v;
}

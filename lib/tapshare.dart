import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'backup.dart';
import 'card_face.dart';
import 'platform.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Where a shared card points: COUNTER's website, with the card after the #.
/// A phone with COUNTER opens it straight in the app; one without opens the
/// page, which says what it is and where to get COUNTER. Browsers never send
/// what's after the # anywhere, so the card stays between the two phones.
const shareBase = 'https://leanderdlima.github.io/counter/s/#';

String shareLinkOf(List<CardItem> cards) =>
    shareBase + cards.map((c) => encodeShared(c).substring(sharePrefix.length)).join('~');

/// Tap phones to share one card, or a few. While the sheet is open this phone
/// answers NFC like a tag holding them; when the other phone has read them
/// all, this one buzzes, ticks and closes.
Future<void> showNfcShare(BuildContext context, Store store, CardItem first) async {
  final state = await Launch.i.nfcState();
  if (!context.mounted) return;
  if (state != 'on') {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(state == 'off'
            ? 'TURN ON NFC IN YOUR PHONE\'S SETTINGS, OR USE THE QR CODE'
            : 'THIS PHONE CAN\'T SHARE BY NFC · USE THE QR CODE')));
    if (state != 'off') showShareQr(context, first);
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.black,
    isScrollControlled: true,
    builder: (_) => _TapShare(store: store, first: first),
  );
  await Launch.i.nfcShare(null);
}

class _TapShare extends StatefulWidget {
  const _TapShare({required this.store, required this.first});
  final Store store;
  final CardItem first;

  @override
  State<_TapShare> createState() => _TapShareState();
}

class _TapShareState extends State<_TapShare> with TickerProviderStateMixin {
  late List<CardItem> _cards = [widget.first];
  bool _sent = false;
  // the rings pulse out from the top edge, where the phones meet
  late final AnimationController _rings =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  // the card leans towards the top edge, and flies off it once it's gone
  late final AnimationController _lean =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();
  late final Animation<double> _glow = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.7, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.7).chain(CurveTween(curve: Curves.easeInOut)), weight: 1),
  ]).animate(_rings);
  late final AnimationController _away =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  @override
  void initState() {
    super.initState();
    Launch.i.nfcShare(shareLinkOf(_cards));
    Launch.i.nfcSent.addListener(_arrived);
  }

  void _arrived() {
    if (_sent || !mounted) return;
    buzz('heavy');
    sfx('stamp');
    setState(() => _sent = true);
    _rings.stop();
    _lean.stop();
    _away.forward();
    Future<void>.delayed(const Duration(milliseconds: 1300), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  Future<void> _addMore() async {
    final chosen = {for (final c in _cards) c.id};
    final all = widget.store.cards.where((c) => !c.isPast).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text('SHARE WHICH CARDS?', style: pixel(12)),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              for (final c in all)
                CheckboxListTile(
                  value: chosen.contains(c.id),
                  onChanged: (v) => set(() => v == true ? chosen.add(c.id) : chosen.remove(c.id)),
                  title: Text(c.name, style: ui(15, color: Colors.white)),
                  secondary: CardChip.of(c, size: 30),
                  dense: true,
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('CANCEL')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('DONE')),
          ],
        ),
      ),
    );
    if (ok != true || chosen.isEmpty || !mounted) return;
    setState(() => _cards = [for (final c in all) if (chosen.contains(c.id)) c]);
    await Launch.i.nfcShare(shareLinkOf(_cards));
  }

  @override
  void dispose() {
    Launch.i.nfcSent.removeListener(_arrived);
    _rings.dispose();
    _lean.dispose();
    _away.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _cards.first;
    final n = _cards.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_sent ? 'SENT' : 'TAP PHONES · ${n == 1 ? c.name.toUpperCase() : '$n CARDS'}',
              style: pixel(12, color: _sent ? Pal.good : Pal.ink)),
          const SizedBox(height: 14),
          SizedBox(
            height: 230,
            child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
              // the card's own colour glowing under it
              Positioned(
                top: 20,
                child: IgnorePointer(
                  // drawn once; only its opacity breathes, so nothing is rebuilt per frame
                  child: FadeTransition(
                    opacity: _glow,
                    child: RepaintBoundary(
                      child: Container(
                        width: 340,
                        height: 220,
                        decoration: BoxDecoration(
                          gradient: RadialGradient(colors: [alpha(readable(c.main), 0.42), Colors.transparent]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // pulses going up off the top of the phone, where the other one goes
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Rings(_rings, readable(c.main), _sent)),
                  ),
                ),
              ),
              // the cards, a little stack if there are several
              AnimatedBuilder(
                animation: Listenable.merge([_lean, _away]),
                builder: (context, child) {
                  // it wants out: every few seconds it pushes up against the top
                  // edge, knocks, and sinks back
                  final push = _push(_lean.value) * (1 - _away.value);
                  final knock = _knock(_lean.value) * (1 - _away.value);
                  // once it's sent it slides straight up and out of the top of
                  // the phone, the edge the other phone is touching
                  final away = Curves.easeInCubic.transform(_away.value);
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..translate(0.0, 56 - 40 * push - 1100 * away)
                      ..rotateX(0.32 * (1 - push) * (1 - _away.value))
                      ..rotateZ(knock),
                    child: child,
                  );
                },
                child: RepaintBoundary(
                  child: SizedBox(
                  width: 230,
                  child: Stack(clipBehavior: Clip.none, children: [
                    for (var i = math.min(n, 3) - 1; i >= 0; i--)
                      Transform.translate(
                        offset: Offset(i * 8.0, i * 8.0),
                        child: AspectRatio(
                          aspectRatio: 1.586,
                          child: CardFace(card: _cards[i], store: widget.store, showIcon: false, animate: false),
                        ),
                      ),
                  ]),
                  ),
                ),
              ),
              if (_sent)
                Positioned(
                  top: 70,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Transform.scale(
                      scale: v,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(color: Pal.good, borderRadius: BorderRadius.circular(18)),
                        child: const Icon(Icons.check_rounded, size: 40, color: Colors.black),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Text(
              _sent
                  ? (n == 1 ? 'It\'s on the other phone.' : 'All $n are on the other phone.')
                  : 'Hold the backs of the phones together, top edges touching. The other one needs NFC on and its screen unlocked.',
              textAlign: TextAlign.center,
              style: ui(15, color: Pal.muted, height: 1.4)),
          if (!_sent) ...[
            const SizedBox(height: 6),
            Text('NO COUNTER ON IT? IT OPENS A PAGE TO GET IT',
                textAlign: TextAlign.center, style: pixel(7, color: Pal.faint)),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: SoftButton(label: n == 1 ? 'Add more cards' : 'Change cards', onPressed: _addMore)),
              if (n == 1) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: SoftButton(
                    label: 'QR code',
                    onPressed: () {
                      Navigator.pop(context);
                      showShareQr(context, c);
                    },
                  ),
                ),
              ],
            ]),
          ],
        ]),
      ),
    );
  }
}

/// How far up the card is pushing, 0 resting to 1 against the top.
double _push(double t) {
  double s(double a, double b) => Curves.easeInOut.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
  return 0.25 * s(0.0, 0.3) + 0.75 * s(0.3, 0.46) - s(0.58, 0.74);
}

/// The little knock-knock wobble while it's up there.
double _knock(double t) {
  if (t < 0.46 || t > 0.6) return 0;
  final q = (t - 0.46) / 0.14;
  return 0.03 * math.sin(q * math.pi * 3) * (1 - q);
}

class _Rings extends CustomPainter {
  // repaints straight from the controller, no widget rebuilds
  _Rings(this.anim, this.color, this.done) : super(repaint: anim);
  final Animation<double> anim;
  final Color color;
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    if (done) return;
    final t = anim.value;
    // arcs rising from the top of the card, widening as they go up and out
    final x = size.width / 2;
    const from = 50.0, to = -170.0;
    for (var i = 0; i < 3; i++) {
      final q = (t + i / 3) % 1.0;
      final e = Curves.easeOut.transform(q);
      final y = from + (to - from) * e;
      final w = 120 + 260 * e;
      final fade = q < 0.12 ? q / 0.12 : 1 - q;
      canvas.drawArc(
        Rect.fromCenter(center: Offset(x, y + w * 0.16), width: w, height: w * 0.32),
        math.pi * 1.08,
        math.pi * 0.84,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.square
          ..color = color.withValues(alpha: 0.6 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Rings old) => old.done != done || old.color != color;
}

/// What the other phone shows: the cards drop in, one sheet, Add or Not now.
/// A card you already have (same code) is offered as an update instead.
Future<List<CardItem>> showReceived(BuildContext context, Store store, List<CardItem> got) async {
  CardItem? existing(CardItem c) {
    for (final x in store.all) {
      if (x.code.isNotEmpty && x.code == c.code && x.type == c.type) return x;
    }
    return null;
  }

  final dupes = [for (final c in got) existing(c)];
  final updates = dupes.where((d) => d != null).length;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.black,
    isScrollControlled: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(got.length == 1 ? 'FROM ANOTHER PHONE' : '${got.length} CARDS FROM ANOTHER PHONE', style: pixel(12)),
          const SizedBox(height: 16),
          SizedBox(
            height: 170,
            child: Center(
              // they slide down in from the top edge, where the phones touched,
              // the way they left the other one
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, v, child) => Transform.translate(
                  offset: Offset(0, -1100 * (1 - v)),
                  child: child,
                ),
                child: SizedBox(
                  width: 220,
                  child: Stack(clipBehavior: Clip.none, children: [
                    for (var i = math.min(got.length, 3) - 1; i >= 0; i--)
                      Transform.translate(
                        offset: Offset(i * 8.0, i * 8.0),
                        child: AspectRatio(
                          aspectRatio: 1.586,
                          child: CardFace(card: got[i], store: store, showIcon: false, animate: false),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
              got.length == 1
                  ? (updates == 1
                      ? 'You already have ${got.first.name}. Update it with this one, colours and all?'
                      : '${got.first.name}, colours and all.')
                  : '${got.map((c) => c.name).take(4).join(', ')}${got.length > 4 ? '…' : ''}'
                      '${updates > 0 ? '. $updates you already have will be updated.' : '.'}',
              textAlign: TextAlign.center,
              style: ui(15, color: Pal.muted, height: 1.4)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: SoftButton(label: 'Not now', onPressed: () => Navigator.pop(s, false))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: store.tint, padding: const EdgeInsets.symmetric(vertical: 15)),
                onPressed: () => Navigator.pop(s, true),
                child: Text(
                    got.length == 1 ? (updates == 1 ? 'UPDATE IT' : 'ADD IT') : 'ADD ALL',
                    style: pixel(11, color: Colors.black)),
              ),
            ),
          ]),
        ]),
      ),
    ),
  );
  if (ok != true) return const [];
  final saved = <CardItem>[];
  for (var i = 0; i < got.length; i++) {
    final old = dupes[i];
    final c = got[i];
    if (old != null) {
      // keep the one you have (its history, stamps, files), take the new look and details
      await store.update(old, (x) {
        x.name = c.name;
        x.color = c.color;
        x.color2 = c.color2;
        x.format = c.format;
        if (c.note.isNotEmpty) x.note = c.note;
        for (final e in c.data.entries) {
          x.data[e.key] = e.value;
        }
      });
      saved.add(old);
    } else {
      await store.upsert(c);
      saved.add(c);
    }
  }
  return saved;
}

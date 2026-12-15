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
    backgroundColor: Pal.surface,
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
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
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
            height: 210,
            child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
              // rings from the top edge, where the other phone goes
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _rings,
                  builder: (context, _) => CustomPaint(painter: _Rings(_rings.value, readable(c.main), _sent)),
                ),
              ),
              // the cards, a little stack if there are several
              AnimatedBuilder(
                animation: Listenable.merge([_lean, _away]),
                builder: (context, child) {
                  final lean = Curves.easeInOut.transform(_lean.value);
                  // once it's sent it slides straight up and out of the top of
                  // the phone, the edge the other phone is touching
                  final away = Curves.easeInCubic.transform(_away.value);
                  return Transform.translate(
                    offset: Offset(0, 46 - 14 * lean * (1 - _away.value) - 1100 * away),
                    child: child,
                  );
                },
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
              if (_sent)
                Positioned(
                  top: 70,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutBack,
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

class _Rings extends CustomPainter {
  _Rings(this.t, this.color, this.done);
  final double t;
  final Color color;
  final bool done;

  @override
  void paint(Canvas canvas, Size size) {
    if (done) return;
    final c = Offset(size.width / 2, 0);
    for (var i = 0; i < 3; i++) {
      final q = (t + i / 3) % 1.0;
      canvas.drawCircle(
        c,
        30 + q * size.height * 0.9,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: 0.5 * (1 - q)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Rings old) => old.t != t || old.done != done;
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
    backgroundColor: Pal.surface,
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

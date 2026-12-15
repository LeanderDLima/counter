import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_view.dart';
import 'faces.dart';
import 'seats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';
import 'platform.dart';
import 'perf.dart';

/// Full screen: just the code, huge, on paper, with what the person at the
/// counter needs to see. Tap anywhere to close.
void openFullCode(BuildContext context, Store store, CardItem c) {
  buzz('click');
  Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, a, b) => _FullCode(store: store, c: c),
    transitionsBuilder: (_, a, b, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(t), child: child),
      );
    },
  ));
}

class _FullCode extends StatefulWidget {
  const _FullCode({required this.store, required this.c});
  final Store store;
  final CardItem c;

  @override
  State<_FullCode> createState() => _FullCodeState();
}

class _FullCodeState extends State<_FullCode> with TickerProviderStateMixin {
  // the background drifts slowly, like lyrics in a music app; it rests in
  // battery saver and when Animations are off
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 12));
  // and swells once, behind the code, as it opens
  late final AnimationController _swell =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  // tap the code: the whole screen goes white with a black code, which any
  // scanner reads; tap it again for the colours
  bool _plain = false;
  // slide up or down along either edge to set the brightness
  double _level = 1;
  bool _sliding = false;

  void _setLevel(double v) {
    final l = v.clamp(0.05, 1.0);
    if ((l * 20).round() != (_level * 20).round()) buzz('tick');
    setState(() => _level = l);
    setCounterScreen(bright: true, awake: true, level: _level);
  }

  Widget _edge(double h) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: (_) => setState(() => _sliding = true),
        onVerticalDragUpdate: (d) => _setLevel(_level - d.delta.dy / (h * 0.55)),
        onVerticalDragEnd: (_) => setState(() => _sliding = false),
        onVerticalDragCancel: () => setState(() => _sliding = false),
        child: const SizedBox(width: 44),
      );

  @override
  void initState() {
    super.initState();
    if (widget.store.flag('motion') && !Perf.saver.value) _swell.forward();
    Perf.calmChanges.addListener(_sync);
    _poke();
    _loadPicture();
    setCounterScreen(bright: true, awake: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  // the card's own picture, shrunk to a few pixels: stretched back up it's a
  // soft blur of the picture, and its pixels give the palette
  dui.Image? _pic;
  List<Color>? _picPalette;

  Future<void> _loadPicture() async {
    final bytes = cardBgBytes(widget.c);
    if (bytes == null) return;
    try {
      final codec = await dui.instantiateImageCodec(bytes, targetWidth: 24);
      final img = (await codec.getNextFrame()).image;
      final data = await img.toByteData(format: dui.ImageByteFormat.rawRgba);
      if (!mounted || data == null) return;
      setState(() {
        _pic = img;
        _picPalette = _paletteFrom(data, img.width * img.height);
      });
    } catch (_) {}
  }

  /// The picture's main colours: pixels grouped into buckets, the busiest
  /// and most colourful first, near-duplicates dropped.
  static List<Color>? _paletteFrom(ByteData d, int n) {
    final buckets = <int, (int, int, int, int)>{};
    for (var i = 0; i < n; i++) {
      final r = d.getUint8(i * 4), g = d.getUint8(i * 4 + 1), b = d.getUint8(i * 4 + 2);
      final k = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5);
      final o = buckets[k] ?? (0, 0, 0, 0);
      buckets[k] = (o.$1 + r, o.$2 + g, o.$3 + b, o.$4 + 1);
    }
    final cols = [
      for (final v in buckets.values) Color.fromARGB(255, v.$1 ~/ v.$4, v.$2 ~/ v.$4, v.$3 ~/ v.$4),
    ];
    double score(Color c) {
      final hsl = HSLColor.fromColor(c);
      final cnt = buckets.values.firstWhere((v) => Color.fromARGB(255, v.$1 ~/ v.$4, v.$2 ~/ v.$4, v.$3 ~/ v.$4) == c).$4;
      return cnt * (0.35 + hsl.saturation) * (hsl.lightness > 0.06 ? 1 : 0.3);
    }
    cols.sort((x, y) => score(y).compareTo(score(x)));
    final out = <Color>[];
    for (final c in cols) {
      if (out.every((o) =>
          ((o.r - c.r).abs() + (o.g - c.g).abs() + (o.b - c.b).abs()) > 0.25)) {
        out.add(c);
      }
      if (out.length == 6) break;
    }
    final base = [...out];
    for (var i = 0; base.isNotEmpty && out.length < 6; i++) {
      out.add(base[i % base.length]);
    }
    return out.length == 6 ? out : null;
  }

  // drift only while someone's looking: it rests after 10 s without a touch,
  // in battery saver, and with Animations off
  // the background keeps moving for 20 s after the last touch here (the rest
  // of the app rests after 10), then holds still until you touch again
  Timer? _idle;
  bool _resting = false;
  void _poke() {
    _resting = false;
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 20), () {
      _resting = true;
      _sync();
    });
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final run = widget.store.flag('motion') && !Perf.saver.value && !_resting && !_plain;
    if (run && !_drift.isAnimating) _drift.repeat();
    if (!run && _drift.isAnimating) _drift.stop();
  }

  @override
  void dispose() {
    _idle?.cancel();
    Perf.calmChanges.removeListener(_sync);
    _drift.dispose();
    _swell.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    setCounterScreen(bright: widget.store.flag('brightness'), awake: widget.store.flag('awake'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final store = widget.store;
    final square = isSquare(c.format);
    final w = c.date('when');
    final seats = c.type == 'ticket' ? seatListOf(c) : const <String>[];
    final paper = _plain ? Colors.white : codePaperOf(c);
    final ink = _plain ? Colors.black : codeInkOf(c);
    final fg = _plain ? Colors.black : Colors.white;
    final size = MediaQuery.of(context).size;
    return Listener(
      onPointerDown: (_) => _poke(),
      child: GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: _plain ? Colors.white : Colors.black,
        body: Stack(children: [
          if (!_plain) ...[
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.2),
                  radius: 1.1,
                  colors: [alpha(c.main, 0.55), alpha(c.second, 0.15), Colors.black],
                ),
              ),
            ),
          ),
          // soft blobs of the card's colours drifting behind everything
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_drift, _swell]),
                  builder: (context, _) => CustomPaint(
                    painter: _Drift(
                      t: _drift.value,
                      swell: math.sin(_swell.value * math.pi),
                      a: c.main,
                      b: c.second,
                      pic: _pic,
                      palette: _picPalette,
                    ),
                  ),
                ),
              ),
            ),
          ),
          ],
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text('COUNTER', style: pixel(14, color: fg)),
                  const Spacer(),
                  Tag(c.type == 'ticket' ? ticketKindOf(c).label : typeOf(c.type).label,
                      color: alpha(fg, 0.12), fg: fg),
                ]),
                const Spacer(),
                Text(c.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle(c, 34, fg)),
                const SizedBox(height: 6),
                Text(summaryOf(c),
                    textAlign: TextAlign.center, style: pixel(9, color: alpha(fg, 0.7))),
                const SizedBox(height: 22),
                // shrinks to fit, so seats and times below are never pushed off
                Flexible(
                  flex: 10,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: size.width - 44,
                      child: GestureDetector(
                  // tapping the code switches colours instead of closing
                  onTap: c.code.isEmpty
                      ? null
                      : () {
                          buzz('click');
                          setState(() => _plain = !_plain);
                          _sync();
                        },
                  child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: paper,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: _plain ? null : [BoxShadow(color: alpha(c.main, 0.5), blurRadius: 60)],
                  ),
                  child: c.code.isEmpty
                      ? SizedBox(
                          height: 120,
                          child: Center(
                              child: Text('NO CODE ON THIS CARD',
                                  style: pixel(10, color: Colors.black))),
                        )
                      : BarcodeView(
                          code: c.code,
                          format: c.format,
                          // a QR is drawn at 1.9x this, so this keeps it inside the paper
                          height: square ? (size.width - 124) / 1.9 : 150,
                          quiet: store.number('quiet').toDouble(),
                          hideNumber: false,
                          numberSize: 20,
                          ink: ink,
                          paper: paper,
                          onNumberTap: () => showCashierNumber(context, c.code, ink, paper),
                        ),
                      ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (c.code.isNotEmpty)
                  Text(_plain ? 'TAP THE CODE FOR COLOUR · TAP THE NUMBER FOR THE CASHIER' : 'SCANNER NOT WORKING? TAP THE CODE FOR BLACK ON WHITE',
                      textAlign: TextAlign.center,
                      style: pixel(7, color: alpha(fg, 0.55))),
                const SizedBox(height: 12),
                if (seats.isNotEmpty)
                  // every seat on one line, made smaller if there are a lot
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(seats.join('  ·  '),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: ui(34, weight: FontWeight.w800, color: fg, spacing: -1)),
                  ),
                if (w != null)
                  Text(
                      [
                        dateTimeLabel(w),
                        if (c.s('screen').isNotEmpty) c.s('screen'),
                        if (c.s('gate').isNotEmpty) 'Gate ${c.s('gate')}',
                      ].join('  ·  '),
                      textAlign: TextAlign.center,
                      style: ui(16, weight: FontWeight.w600, color: alpha(fg, 0.75))),
                if (c.s('venue').isNotEmpty)
                  Text(c.s('venue'),
                      textAlign: TextAlign.center,
                      style: ui(15, color: alpha(fg, 0.55))),
                const Spacer(),
                Text('SLIDE AN EDGE FOR BRIGHTNESS · TAP ANYWHERE ELSE TO CLOSE',
                    textAlign: TextAlign.center, style: pixel(7, color: alpha(fg, 0.4))),
              ]),
            ),
          ),
          // the brightness edges, one each side
          Positioned(left: 0, top: 0, bottom: 0, child: _edge(size.height)),
          Positioned(right: 0, top: 0, bottom: 0, child: _edge(size.height)),
          // a pixel meter while sliding
          if (_sliding)
            Positioned(
              right: 54,
              top: size.height * 0.3,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _plain ? alpha(Colors.black, 0.85) : alpha(Colors.black, 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${(_level * 100).round()}%', style: pixel(8, color: Colors.white)),
                    const SizedBox(height: 6),
                    for (var i = 9; i >= 0; i--)
                      Container(
                        width: 18,
                        height: 8,
                        margin: const EdgeInsets.only(bottom: 3),
                        color: _level * 10 > i ? Colors.white : alpha(Colors.white, 0.15),
                      ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      ),
    );
  }
}


/// The number alone, as big as it goes, for the cashier to type in when the
/// scanner won't read the code. Tap anywhere to close.
void showCashierNumber(BuildContext context, String code, Color ink, Color paper) {
  buzz('click');
  final groups = groupedCode(code).split(' ');
  showGeneralDialog<void>(
    context: context,
    barrierColor: Colors.black,
    barrierDismissible: true,
    barrierLabel: 'Close',
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, a, b) => GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Material(
        color: paper,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('FOR THE CASHIER', textAlign: TextAlign.center, style: pixel(11, color: alpha(ink, 0.6))),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 0; i < groups.length; i += 2)
                        Text(groups.sublist(i, (i + 2).clamp(0, groups.length)).join('  '),
                            style: mono(110, color: ink, height: 1.0, spacing: 4)),
                    ]),
                  ),
                ),
              ),
              Text('${code.replaceAll(' ', '').length} CHARACTERS · TAP TO CLOSE',
                  textAlign: TextAlign.center, style: pixel(8, color: alpha(ink, 0.45))),
            ]),
          ),
        ),
      ),
    ),
  );
}


/// Big soft blobs in the card's colours, each on its own slow loop, so the
/// background moves like a lava lamp behind the code. Radial gradients are
/// already blurry, so there's no real blur to pay for.
class _Drift extends CustomPainter {
  _Drift({required this.t, required this.swell, required this.a, required this.b, this.pic, this.palette});
  final double t, swell;
  final Color a, b;

  /// The card's picture (tiny) and colours taken from it, when it has one.
  final dui.Image? pic;
  final List<Color>? palette;

  /// Neighbouring shades of the card's colour, like a music app pulls from
  /// album art: the hue nudged either way, a deep one and a light one.
  List<Color> _palette() {
    final h = HSLColor.fromColor(a);
    Color shift(double dh, double s, double l) => h
        .withHue((h.hue + dh) % 360)
        .withSaturation((h.saturation * s).clamp(0.25, 0.95))
        .withLightness(l.clamp(0.08, 0.72))
        .toColor();
    return [
      shift(0, 1.0, h.lightness),
      shift(-28, 0.95, h.lightness * 0.9),
      shift(32, 0.9, h.lightness * 1.05),
      shift(-55, 0.8, 0.22),
      shift(18, 1.0, 0.42),
      Color.lerp(b, a, 0.4)!,
    ];
  }

  /// Richer colour, never washed towards white or grey. A grey card stays grey.
  static Color _vivid(Color c) {
    final h = HSLColor.fromColor(c);
    if (h.saturation < 0.12) return c;
    return h.withSaturation(math.max(h.saturation, 0.8)).withLightness(h.lightness.clamp(0.18, 0.5)).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = math.max(w, h);
    final p = t * 2 * math.pi;
    final pal = (palette ?? _palette()).map(_vivid).toList();
    // the whole screen takes the card's colour, deep at the bottom
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(pal[0], Colors.black, 0.78)!,
            Color.lerp(pal[3], Colors.black, 0.86)!,
            Color.lerp(pal[1], Colors.black, 0.93)!,
          ],
        ).createShader(Offset.zero & size),
    );
    // the picture itself, stretched up from a few pixels so it's one big
    // blur, drifting slowly
    final img = pic;
    if (img != null) {
      final grow = 1.35 + 0.12 * math.sin(p);
      final dw = w * grow, dh = dw * img.height / img.width;
      final dst = Rect.fromCenter(
        center: Offset(w / 2 + w * 0.12 * math.cos(p), h / 2 + h * 0.1 * math.sin(p * 2)),
        width: math.max(dw, h * grow * img.width / img.height),
        height: math.max(dh, h * grow),
      );
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = const Color(0x4AFFFFFF),
      );
    }
    // big soft blobs, each on its own slow loop
    // spread over the whole screen, top to bottom, each wandering far enough
    // to be seen moving; light and dark shades so the motion reads
    Color lift(Color c, double l) => Color.lerp(c, l > 0 ? Colors.white : Colors.black, l.abs())!;
    final blobs = <(Offset, double, Color, double)>[
      (Offset(w * (0.25 + 0.35 * math.sin(p)), h * (0.15 + 0.12 * math.cos(p * 2))), 0.5, pal[0], 0.85),
      (Offset(w * (0.8 + 0.3 * math.cos(p + 1)), h * (0.38 + 0.18 * math.sin(p + 2))), 0.42, lift(pal[3], -0.55), 0.85),
      (Offset(w * (0.3 + 0.4 * math.sin(p * 2 + 3)), h * (0.62 + 0.14 * math.cos(p + 4))), 0.5, pal[2], 0.75),
      (Offset(w * (0.75 + 0.35 * math.cos(p * 2 + 5)), h * (0.82 + 0.12 * math.sin(p * 2 + 1))), 0.5, lift(pal[3], -0.6), 0.85),
      (Offset(w * (0.2 + 0.35 * math.sin(p + 2)), h * (0.95 + 0.08 * math.cos(p * 3))), 0.45, pal[4], 0.7),
      (Offset(w * (0.55 + 0.4 * math.cos(p + 2.5)), h * (0.5 + 0.35 * math.sin(p * 2 + 4))), 0.45, pal[5], 0.45),
      (Offset(w * (0.5 + 0.45 * math.sin(p * 3 + 1)), h * (0.72 + 0.22 * math.cos(p * 2 + 2))), 0.4, lift(pal[0], -0.65), 0.75),
    ];
    var k = 0;
    for (final (c, rad, col, op) in blobs) {
      // each blob also breathes a little, on its own beat
      final radius = r * rad * (1 + 0.14 * math.sin(p * (2 + k) + k));
      final o = op * 0.9 * (0.72 + 0.28 * math.sin(p * 3 + k * 1.7));
      k++;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [col.withValues(alpha: o), col.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: radius)),
      );
    }
    // a slow ring of the card's colour widening out from behind the code,
    // twice a loop
    for (var i = 0; i < 2; i++) {
      final q = (t * 2 + i * 0.5) % 1.0;
      final c = Offset(w / 2, h * 0.36);
      canvas.drawCircle(
        c,
        r * (0.2 + 0.7 * q),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 26 * (1 - q) + 2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
          ..color = pal[0].withValues(alpha: 0.22 * (1 - q) * (1 - q)),
      );
    }
    // pixel motes floating up, a few at a time: COUNTER's dust in the light
    final rnd = math.Random(7);
    final mote = Paint();
    for (var i = 0; i < 22; i++) {
      final x0 = rnd.nextDouble(), speed = 1 + rnd.nextInt(2), phase = rnd.nextDouble();
      final q = (t * speed + phase) % 1.0;
      final x = w * x0 + 14 * math.sin(p * 2 + i);
      final y = h * (1.05 - 1.1 * q);
      final sz = (2 + rnd.nextInt(3)) * 2.0;
      mote.color = Color.lerp(pal[i % 3], Colors.white, 0.55)!.withValues(alpha: 0.32 * math.sin(q * math.pi));
      canvas.drawRect(Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(), sz, sz), mote);
    }
    // the swell as the code opens, centred behind it
    if (swell > 0.001) {
      final c = Offset(w / 2, h * 0.45);
      canvas.drawCircle(
        c,
        r * 0.7,
        Paint()
          ..shader = RadialGradient(colors: [a.withValues(alpha: 0.5 * swell), a.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: r * 0.7)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Drift old) =>
      old.t != t || old.swell != swell || old.a != a || old.b != b || old.pic != pic || old.palette != palette;
}

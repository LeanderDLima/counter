import 'dart:math' as math;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'dart:ui' as dui;

import 'editions.dart';
import 'material.dart';
import 'perf.dart';
import 'pixel.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Card finishes: how the face of a card is painted.
/// Nine materials, each catching light its own way (see material.dart).
const cardFinishes = <String>['gradient', 'solid', 'glass', 'frost', 'metal', 'chrome', 'holo', 'pearl', 'carbon'];

const finishLabel = <String, String>{
  'gradient': 'GRADIENT',
  'solid': 'MATTE',
  'glass': 'GLASS',
  'frost': 'FROSTED',
  'metal': 'BRUSHED',
  'chrome': 'MIRROR',
  'holo': 'PRISM', // Holo is an edition; this is the rainbow material
  'pearl': 'PEARL',
  'carbon': 'CARBON',
};

/// A card's finish; the old Noir is now Carbon.
String finishOf(CardItem c) {
  final f = c.s('finish', 'gradient');
  return f == 'noir' ? 'carbon' : f;
}

/// How thick the card is when it tilts: thin, standard or thick.
const cardThickness = <String>['thin', 'standard', 'thick'];
double thicknessOf(CardItem c) => const {'thin': 0.35, 'thick': 1.7}[c.s('thick', 'standard')] ?? 1.0;

/// Where the light on it comes from (see cardLights).
String lightOf(CardItem c) => c.s('light', 'studio');

/// Its texture, and how much light it throws back (your shine slider).
String textureOf(CardItem c) => c.s('texture', 'none');
double shineOf(CardItem c) {
  final v = c.data['shine'];
  return v is num ? v.toDouble().clamp(0.0, 2.0) : 1.0;
}

/// How a card's name is set on its face.
const cardFonts = <String>['modern', 'pixel', 'terminal'];

/// Corner styles.
const cardCorners = <String>['round', 'soft', 'sharp'];

double cornerOf(CardItem c, double round) {
  switch (c.s('corners', 'round')) {
    case 'sharp':
      return 4;
    case 'soft':
      return round * 0.55;
    default:
      return round;
  }
}

TextStyle nameStyle(CardItem c, double size, Color color) {
  switch (c.s('font', 'modern')) {
    case 'pixel':
      return pixel(size * 0.55, color: color, height: 1.1);
    case 'terminal':
      return mono(size * 1.1, color: color, height: 0.95);
    default:
      return ui(size, weight: FontWeight.w800, color: color, height: 1, spacing: -1.2);
  }
}

/// Text colour that works on a card's finish.
Color faceInk(CardItem c) {
  switch (finishOf(c)) {
    case 'glass':
    case 'carbon':
      return Colors.white;
    case 'metal':
    case 'chrome':
    case 'pearl':
      return const Color(0xFF15141A);
    case 'frost':
      return onColor(Color.lerp(c.main, Colors.white, 0.45)!);
    default:
      // a gradient from a light colour into a dark one (yellow into black):
      // the name crosses both, so the ink is picked for the middle of it
      // the one that still reads at its worst spot, not just in the middle
      // (the gradient fades past the second colour, towards black: cardGradient)
      final end = Color.lerp(Colors.black, c.second, 0.8)!;
      if (onColor(c.main) != onColor(end)) {
        double worst(Color ink) => [Color.lerp(c.main, c.second, 0.5)!, Color.lerp(c.main, c.second, 0.65)!, end]
            .map((x) => contrastRatio(ink, x))
            .reduce((a, b) => a < b ? a : b);
        return worst(Colors.white) >= worst(Colors.black) ? Colors.white : Colors.black;
      }
      return onColor(c.main);
  }
}

/// The colour of everything else on the face (labels, numbers, the icon):
/// your pick, or one that reads on the finish.
Color subInk(CardItem c) {
  final v = c.data['subColor'];
  return v is int ? Color(v) : faceInk(c);
}

/// The colour of the card's name: your pick, or one that reads on the finish.
Color nameInk(CardItem c) {
  final v = c.data['nameColor'];
  return v is int ? Color(v) : faceInk(c);
}

/// The painted surface of a card, in its finish. Wraps LiveGradient for the
/// default finish so the existing drift and dither keep working.
class CardSurface extends StatelessWidget {
  const CardSurface({
    super.key,
    required this.card,
    required this.store,
    required this.radius,
    this.child,
    this.animate,
    this.decor = true,
    this.corners,
  });
  final BorderRadius? corners;
  final CardItem card;
  final Store store;
  final double radius;
  final Widget? child;
  final bool? animate;

  /// Seal and stickers on top (off for tiny previews).
  final bool decor;

  @override
  Widget build(BuildContext context) =>
      EditionLayer(card: card, radius: radius, corners: corners, decor: decor, child: _surface(context));

  Widget _surface(BuildContext context) {
    final c = card;
    final r = radius;
    // the shape: usually rounded all round, but a ticket's top is only rounded on top
    final br = corners ?? BorderRadius.circular(r);
    // the texture is pressed into the surface, under the writing
    final tex = textureOf(c);
    final child = tex == 'none'
        ? this.child
        : Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: TextureLayer(tex)),
            if (this.child != null) this.child! else const SizedBox.expand(),
          ]);
    final anim = animate ?? store.flag('motion');
    final pattern = c.s('pattern', 'dots');
    // your own picture on the front: cropped to the card, maybe pixelated
    final bg = cardBgBytes(c);
    if (bg != null) {
      final px = c.n('bgPx').toInt() > 0;
      return ClipRRect(
        borderRadius: br,
        child: Stack(fit: StackFit.passthrough, children: [
          Positioned.fill(
            child: Image.memory(bg,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                // decode at screen width at most: the same picture, a fraction of
                // the memory on a big photo (pixel-art backgrounds keep every pixel)
                cacheWidth: px ? null : _screenPx(context),
                filterQuality: px ? FilterQuality.none : FilterQuality.medium),
          ),
          // a soft shade at the bottom so the name stays readable on any picture
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [alpha(Colors.black, 0.05), alpha(Colors.black, 0.0), alpha(Colors.black, 0.45)],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
          if (child != null) child,
        ]),
      );
    }
    switch (finishOf(c)) {
      case 'solid':
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: ColoredBox(color: c.main)),
            Positioned.fill(child: PatternLayer(pattern, opacity: 0.16)),
            if (child != null) child,
          ]),
        );
      case 'glass':
        final frosted = GlassBackdrop.of(context) && store.flag('glassBlur');
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            // real glass: the card behind shows through blurred, and a light
            // shade keeps the writing readable on whatever is under it
            if (frosted)
              Positioned.fill(
                child: BackdropFilter(
                  filter: dui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
                  child: const ColoredBox(color: Color(0x33000000)),
                ),
              ),
            // tinted glass, not clear glass: it carries its own colour, so the card
            // looks the same in the wallet (black behind it) and on its own page
            // (a coloured glow behind it). Only a little of what's behind shows.
            Positioned.fill(
              child: ColoredBox(color: alpha(Color.lerp(c.main, Colors.black, 0.25)!, frosted ? 0.6 : 0.72)),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [alpha(Color.lerp(c.main, Colors.white, 0.25)!, 0.55), alpha(c.second, 0.18), alpha(Colors.white, 0.08)],
                  ),
                  border: Border.all(color: alpha(Colors.white, 0.28)),
                  borderRadius: br,
                ),
              ),
            ),
            Positioned(
              left: -40,
              top: -60,
              width: 200,
              height: 160,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [alpha(Colors.white, 0.22), Colors.transparent]),
                ),
              ),
            ),
            if (child != null) child,
          ]),
        );
      case 'holo':
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: _Holo(a: c.main, b: c.second, animate: anim)),
            Positioned.fill(child: PatternLayer(pattern, opacity: 0.16)),
            if (child != null) child,
          ]),
        );
      case 'metal':
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(c.main, Colors.white, 0.75)!,
                      Color.lerp(c.main, Colors.white, 0.35)!,
                      Color.lerp(c.main, Colors.white, 0.85)!,
                      Color.lerp(c.main, Colors.black, 0.1)!,
                      Color.lerp(c.main, Colors.white, 0.6)!,
                    ],
                    stops: const [0, 0.3, 0.5, 0.72, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: CustomPaint(painter: _Brushed())),
            if (child != null) child,
          ]),
        );
      case 'frost':
        // milky glass: the colour diffused behind a pale, grainy pane
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(c.main, Colors.white, 0.55)!,
                      Color.lerp(c.second, Colors.white, 0.35)!,
                    ],
                  ),
                ),
              ),
            ),
            const Positioned.fill(child: TextureLayer('sand')),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: br,
                  border: Border.all(color: alpha(Colors.white, 0.45), width: 1.2),
                ),
              ),
            ),
            if (child != null) child,
          ]),
        );
      case 'chrome':
        // a mirror: sharp bands of sky and ground, tinted by the colour
        final hi = Color.lerp(c.main, Colors.white, 0.92)!;
        final mid = Color.lerp(c.main, Colors.white, 0.55)!;
        final lo = Color.lerp(c.main, Colors.black, 0.35)!;
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [hi, mid, hi, lo, mid, hi],
                    stops: const [0, 0.38, 0.46, 0.5, 0.78, 1],
                  ),
                ),
              ),
            ),
            if (child != null) child,
          ]),
        );
      case 'pearl':
        // soft white with colour floating in it
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: ColoredBox(color: Color.lerp(c.main, const Color(0xFFF7F3EE), 0.78)!)),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.7, -0.6),
                    radius: 1.1,
                    colors: [alpha(const Color(0xFFFFC9E8), 0.55), alpha(const Color(0xFFFFC9E8), 0)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.8, 0.7),
                    radius: 1.0,
                    colors: [alpha(const Color(0xFFB9F2E4), 0.55), alpha(const Color(0xFFB9F2E4), 0)],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.6, -0.8),
                    radius: 0.8,
                    colors: [alpha(c.main, 0.35), alpha(c.main, 0)],
                  ),
                ),
              ),
            ),
            if (child != null) child,
          ]),
        );
      case 'carbon':
        // woven carbon fibre with a stripe of your colour
        return ClipRRect(
          borderRadius: br,
          child: Stack(fit: StackFit.passthrough, children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF0E0E11))),
            Positioned.fill(child: CustomPaint(painter: _Weave())),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 4,
              child: ColoredBox(color: c.main),
            ),
            if (child != null) child,
          ]),
        );
      default:
        return LiveGradient(
          a: c.main,
          b: c.second,
          pattern: pattern,
          dither: store.flag('dither'),
          animate: anim,
          borderRadius: r,
          child: child,
        );
    }
  }
}

class _Holo extends StatefulWidget {
  const _Holo({required this.a, required this.b, required this.animate});
  final Color a;
  final Color b;
  final bool animate;

  @override
  State<_Holo> createState() => _HoloState();
}

class _HoloState extends State<_Holo> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));

  // the shift is slow (6 s a loop), so 30 redraws a second look the same as
  // 120 and cost a quarter of the work
  final _shown = ValueNotifier<double>(0);
  final _clock = Stopwatch()..start();
  void _step() {
    if (_clock.elapsedMilliseconds < 33) return;
    _clock.reset();
    _shown.value = _c.value;
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_step);
    Perf.calmChanges.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final run = widget.animate && !Perf.calm;
    if (run && !_c.isAnimating) _c.repeat();
    if (!run && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    Perf.calmChanges.removeListener(_sync);
    _c.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: _shown,
      builder: (context, v, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: SweepGradient(
            center: Alignment(math.cos(v * 2 * math.pi) * 0.6, -0.4),
            transform: GradientRotation(v * 2 * math.pi),
            colors: [
              widget.a,
              const Color(0xFF7CF2FF),
              widget.b,
              const Color(0xFFFF9BE6),
              const Color(0xFFFFF59B),
              widget.a,
            ],
          ),
        ),
      ),
    );
  }
}

/// Carbon fibre: little twill tiles, each lit along its weave.
class _Weave extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const t = 6.0;
    final a = Paint()
      ..shader = const LinearGradient(colors: [Color(0xFF26262C), Color(0xFF141418)])
          .createShader(const Rect.fromLTWH(0, 0, t, t));
    final b = Paint()
      ..shader = const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF23232A), Color(0xFF111115)])
          .createShader(const Rect.fromLTWH(0, 0, t, t));
    for (var y = 0.0, row = 0; y < size.height; y += t, row++) {
      for (var x = 0.0, col = 0; x < size.width; x += t, col++) {
        canvas.save();
        canvas.translate(x, y);
        canvas.drawRect(const Rect.fromLTWH(0.4, 0.4, t - 0.8, t - 0.8), (row + col).isEven ? a : b);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Weave old) => false;
}

class _Brushed extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..strokeWidth = 1;
    final r = math.Random(7);
    for (var y = 0.0; y < size.height; y += 2) {
      p.color = Color.fromARGB(r.nextInt(18), 255, 255, 255);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Brushed old) => false;
}


/// A card's own front picture, decoded once and kept.
final _bgCache = <String, Uint8List>{};
Uint8List? cardBgBytes(CardItem c) {
  final b = c.s('bg');
  if (b.isEmpty) return null;
  final key = '${c.id}:${b.length}:${b.hashCode}';
  return _bgCache[key] ??= base64Decode(b);
}


/// The screen's width in real pixels: the most detail a card picture can show.
int _screenPx(BuildContext context) {
  final mq = MediaQuery.of(context);
  return (mq.size.width * mq.devicePixelRatio).round().clamp(320, 1600).toInt();
}

/// A card's name on one line: a long one shrinks a little to fit, and is only
/// cut off when it would get too small to read across a counter.
class FitName extends StatelessWidget {
  const FitName(this.c, this.size, {super.key});
  final CardItem c;
  final double size;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final p = TextPainter(
          text: TextSpan(text: c.name, style: nameStyle(c, size, Colors.white)),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final k = p.width <= box.maxWidth ? 1.0 : (box.maxWidth / p.width * 0.99).clamp(0.6, 1.0);
        p.dispose();
        return Text(c.name,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: nameStyle(c, size * k, nameInk(c)));
      });
}

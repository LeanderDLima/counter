import 'dart:math' as math;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'editions.dart';
import 'perf.dart';
import 'pixel.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Card finishes: how the face of a card is painted.
const cardFinishes = <String>['gradient', 'solid', 'glass', 'holo', 'metal', 'noir'];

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
  switch (c.s('finish', 'gradient')) {
    case 'glass':
    case 'noir':
      return Colors.white;
    case 'metal':
      return const Color(0xFF15141A);
    default:
      return onColor(c.main);
  }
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
    final anim = animate ?? store.flag('motion');
    final pattern = c.s('pattern', 'dots');
    // your own picture on the front: cropped to the card, maybe pixelated
    final bg = cardBgBytes(c);
    if (bg != null) {
      final px = c.n('bgPx').toInt() > 0;
      return ClipRRect(
        borderRadius: corners ?? BorderRadius.circular(r),
        child: Stack(fit: StackFit.passthrough, children: [
          Positioned.fill(
            child: Image.memory(bg,
                fit: BoxFit.cover,
                gaplessPlayback: true,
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
          if (child != null) child!,
        ]),
      );
    }
    switch (c.s('finish', 'gradient')) {
      case 'solid':
        return ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: ColoredBox(color: c.main)),
            Positioned.fill(child: PatternLayer(pattern, opacity: 0.16)),
            if (child != null) child!,
          ]),
        );
      case 'glass':
        return ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [alpha(c.main, 0.45), alpha(c.second, 0.12), alpha(Colors.white, 0.06)],
                  ),
                  border: Border.all(color: alpha(Colors.white, 0.28)),
                  borderRadius: BorderRadius.circular(r),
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
            if (child != null) child!,
          ]),
        );
      case 'holo':
        return ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(child: _Holo(a: c.main, b: c.second, animate: anim)),
            Positioned.fill(child: PatternLayer(pattern, opacity: 0.16)),
            if (child != null) child!,
          ]),
        );
      case 'metal':
        return ClipRRect(
          borderRadius: BorderRadius.circular(r),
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
            if (child != null) child!,
          ]),
        );
      case 'noir':
        return ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(fit: StackFit.passthrough, children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF0C0B0F))),
            Positioned.fill(child: PatternLayer(pattern, opacity: 0.16)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 4,
              child: ColoredBox(color: c.main),
            ),
            if (child != null) child!,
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

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: SweepGradient(
            center: Alignment(math.cos(_c.value * 2 * math.pi) * 0.6, -0.4),
            transform: GradientRotation(_c.value * 2 * math.pi),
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

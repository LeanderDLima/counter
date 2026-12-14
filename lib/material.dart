import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// A card is made of a material: a surface (its finish), how strongly it
/// reflects light, and a texture that breaks that reflection up.

/// Textures you can press into a card, under MORE LOOKS.
const cardTextures = <String>['none', 'grain', 'linen', 'halftone', 'leather', 'guilloche', 'sand'];

const textureLabel = <String, String>{
  'none': 'SMOOTH',
  'grain': 'GRAIN',
  'linen': 'LINEN',
  'halftone': 'HALFTONE',
  'leather': 'LEATHER',
  'guilloche': 'GUILLOCHE',
  'sand': 'SANDBLAST',
};

/// How strongly each finish reflects light (before your shine slider).
const finishReflect = <String, double>{
  'solid': 0.14,
  'frost': 0.32,
  'gradient': 0.55,
  'glass': 0.8,
  'holo': 0.6,
  'pearl': 0.55,
  'carbon': 0.5,
  'metal': 0.75,
  'chrome': 1.0,
};

/// Where the light comes from. Studio follows the material (the new one);
/// Classic is the old soft glow; Window is a pane of daylight; Neon is a
/// coloured light from the edge.
const cardLights = <String>['studio', 'classic', 'window', 'neon'];

const lightLabel = <String, String>{
  'studio': 'STUDIO',
  'classic': 'CLASSIC',
  'window': 'WINDOW',
  'neon': 'NEON',
};

/// The shape of a finish's highlight.
enum Spec { soft, gloss, brushed, mirror, pearl }

Spec specOf(String finish) {
  switch (finish) {
    case 'solid':
    case 'frost':
      return Spec.soft;
    case 'metal':
      return Spec.brushed;
    case 'chrome':
      return Spec.mirror;
    case 'pearl':
      return Spec.pearl;
    default:
      return Spec.gloss;
  }
}

// ---------------------------------------------------------------------------
// Textures: drawn once per size into a picture and reused, so tilting costs
// nothing but a redraw of the highlight.
// ---------------------------------------------------------------------------

final _texCache = <String, ui.Picture>{};

/// [glint] draws only the raised bits, in white, for light to catch.
ui.Picture texturePicture(String tex, Size size, {bool glint = false}) {
  final key = '$tex:${size.width.round()}x${size.height.round()}:$glint';
  final hit = _texCache[key];
  if (hit != null) return hit;
  if (_texCache.length > 40) _texCache.clear();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Offset.zero & size);
  _paintTexture(canvas, size, tex, glint);
  return _texCache[key] = rec.endRecording();
}

void _paintTexture(Canvas canvas, Size s, String tex, bool glint) {
  final r = math.Random(tex.hashCode);
  final light = Paint()..color = Color.fromRGBO(255, 255, 255, glint ? 0.9 : 0.10);
  final dark = Paint()..color = const Color.fromRGBO(0, 0, 0, 0.10);
  switch (tex) {
    case 'grain':
      final up = <Offset>[], down = <Offset>[];
      final n = (s.width * s.height / 14).round();
      for (var i = 0; i < n; i++) {
        final o = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
        (r.nextBool() ? up : down).add(o);
      }
      canvas.drawPoints(ui.PointMode.points, up, light..strokeWidth = 1.1);
      if (!glint) canvas.drawPoints(ui.PointMode.points, down, dark..strokeWidth = 1.1);
      break;
    case 'linen':
      final p = Paint()..strokeWidth = 0.8;
      for (var y = 0.0; y < s.height; y += 2.2) {
        final a = 0.03 + r.nextDouble() * 0.09;
        p.color = glint ? Color.fromRGBO(255, 255, 255, a * 6) : Color.fromRGBO(255, 255, 255, a);
        canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
      }
      for (var x = 0.0; x < s.width; x += 2.2) {
        final a = 0.03 + r.nextDouble() * 0.08;
        p.color = glint ? Color.fromRGBO(255, 255, 255, a * 4) : Color.fromRGBO(0, 0, 0, a);
        canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
      }
      break;
    case 'halftone':
      const step = 6.0;
      for (var y = step / 2; y < s.height; y += step) {
        for (var x = step / 2; x < s.width; x += step) {
          final t = ((x / s.width) * 0.6 + (y / s.height) * 0.4);
          final rad = 0.5 + 2.1 * t;
          canvas.drawCircle(Offset(x, y), rad, glint ? light : (Paint()..color = const Color.fromRGBO(255, 255, 255, 0.09)));
        }
      }
      break;
    case 'leather':
      final n = (s.width * s.height / 40).round();
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = const Color.fromRGBO(0, 0, 0, 0.14);
      for (var i = 0; i < n; i++) {
        final c = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
        final rad = 1.6 + r.nextDouble() * 2.6;
        if (!glint) canvas.drawCircle(c, rad, rim);
        canvas.drawCircle(c - Offset(rad * 0.3, rad * 0.3), rad * 0.45, light);
      }
      break;
    case 'guilloche':
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glint ? 0.9 : 0.6
        ..color = Color.fromRGBO(255, 255, 255, glint ? 0.85 : 0.13);
      for (var k = 0; k < 16; k++) {
        final path = Path();
        for (var x = 0.0; x <= s.width; x += 3) {
          final y = s.height / 2 +
              math.sin(x / s.width * math.pi * 4 + k * 0.4) * s.height * 0.28 +
              math.sin(x / s.width * math.pi * 9 + k) * s.height * 0.06;
          x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
        }
        canvas.drawPath(path, p);
      }
      break;
    case 'sand':
      final up = <Offset>[], down = <Offset>[];
      final n = (s.width * s.height / 6).round();
      for (var i = 0; i < n; i++) {
        final o = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
        (r.nextDouble() < 0.45 ? up : down).add(o);
      }
      canvas.drawPoints(ui.PointMode.points, up, light..strokeWidth = 0.9);
      if (!glint) canvas.drawPoints(ui.PointMode.points, down, dark..strokeWidth = 0.9);
      break;
  }
}

/// The texture pressed into a card's face, always there, faint.
class TextureLayer extends StatelessWidget {
  const TextureLayer(this.texture, {super.key});
  final String texture;

  @override
  Widget build(BuildContext context) => texture == 'none'
      ? const SizedBox.shrink()
      : IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _TexPainter(texture))));
}

class _TexPainter extends CustomPainter {
  _TexPainter(this.tex);
  final String tex;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawPicture(texturePicture(tex, size));
  }

  @override
  bool shouldRepaint(covariant _TexPainter old) => old.tex != tex;
}

// ---------------------------------------------------------------------------
// The light: one highlight that sits on the surface and slides across it as
// the card turns. Its shape comes from the finish, its strength from the
// finish times your shine slider, and a texture catches it in little glints.
// ---------------------------------------------------------------------------

class SpecPainter extends CustomPainter {
  SpecPainter({
    required this.x,
    required this.y,
    required this.finish,
    required this.shine,
    required this.texture,
    this.light = 'studio',
    this.tint = const Color(0xFF7AA2F7),
  });
  final double x, y;
  final String finish;
  final double shine;
  final String texture;
  final String light;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final w = size.width, h = size.height;
    // where the light lands: moves the opposite way to the turn, like a real reflection
    final c = Offset(w * (0.5 - x * 0.95).clamp(-0.2, 1.2), h * (0.3 + y * 0.95).clamp(-0.2, 1.2));

    if (light == 'classic') {
      // the original: one soft white glow, the same on every finish
      final s = 0.28 * shine;
      if (s <= 0.01) return;
      final ax = (-x * 2).clamp(-1.2, 1.2), ay = (y * 2 - 0.4).clamp(-1.2, 1.2);
      final at = rect.center + Offset(ax * w / 2, ay * h / 2);
      canvas.drawRect(
          rect,
          Paint()
            ..shader = RadialGradient(colors: [Color.fromRGBO(255, 255, 255, s.clamp(0.0, 1.0)), const Color(0x00FFFFFF)])
                .createShader(Rect.fromCircle(center: at, radius: 0.9 * math.min(w, h))));
      return;
    }

    final s = (finishReflect[finish] ?? 0.55) * shine;
    if (s <= 0.01) return;
    final textured = texture != 'none';
    final k = textured ? 0.65 : 1.0;
    Color white(double a) => Color.fromRGBO(255, 255, 255, (a * k).clamp(0.0, 1.0));

    if (light == 'window') {
      // daylight through a window: two tall panes and the bar between them,
      // slanted, sliding across the card as it turns
      canvas.save();
      canvas.clipRect(rect);
      canvas.translate(c.dx, h / 2);
      canvas.rotate(-0.32);
      final pane = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [white(0.36 * s), white(0.16 * s), white(0.04 * s)],
        ).createShader(Rect.fromLTWH(-w * 0.2, -h, w * 0.4, h * 2));
      final pw = w * 0.15, gap = w * 0.025;
      canvas.drawRect(Rect.fromLTWH(-pw - gap / 2, -h, pw, h * 2), pane);
      canvas.drawRect(Rect.fromLTWH(gap / 2, -h, pw, h * 2), pane);
      canvas.restore();
      _glints(canvas, size, c, s, textured);
      return;
    }

    if (light == 'neon') {
      // a coloured light off to the side: the edge it faces glows in the
      // card's second colour, with a tinted bloom where it lands
      final dir = Alignment((-x * 1.4).clamp(-1.0, 1.0), (y * 1.4 - 0.6).clamp(-1.0, 1.0));
      canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: dir,
              end: Alignment(-dir.x, -dir.y),
              colors: [tint.withValues(alpha: (0.55 * s).clamp(0.0, 1.0)), tint.withValues(alpha: 0)],
              stops: const [0, 0.45],
            ).createShader(rect));
      canvas.drawRect(
          rect,
          Paint()
            ..blendMode = BlendMode.screen
            ..shader = RadialGradient(colors: [
              Color.lerp(tint, Colors.white, 0.5)!.withValues(alpha: (0.4 * s).clamp(0.0, 1.0)),
              tint.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: c, radius: w * 0.45)));
      _glints(canvas, size, c, s, textured);
      return;
    }

    switch (specOf(finish)) {
      case Spec.soft:
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(colors: [white(0.22 * s), white(0)])
                  .createShader(Rect.fromCircle(center: c, radius: w * 0.95)));
        break;
      case Spec.gloss:
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(colors: [white(0.42 * s), white(0.10 * s), white(0)], stops: const [0, 0.35, 1])
                  .createShader(Rect.fromCircle(center: c, radius: w * 0.6)));
        _band(canvas, size, c, 0.16 * s * k, 0.10);
        break;
      case Spec.brushed:
        // stretched along the brushing: a long thin streak
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.scale(1, 0.22);
        canvas.drawCircle(
            Offset.zero,
            w * 0.9,
            Paint()
              ..shader = RadialGradient(colors: [white(0.55 * s), white(0.12 * s), white(0)], stops: const [0, 0.4, 1])
                  .createShader(Rect.fromCircle(center: Offset.zero, radius: w * 0.9)));
        canvas.restore();
        break;
      case Spec.mirror:
        _band(canvas, size, c, 0.75 * s * k, 0.035);
        _band(canvas, size, c + Offset(w * 0.22, 0), 0.30 * s * k, 0.02);
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(colors: [white(0.5 * s), white(0)])
                  .createShader(Rect.fromCircle(center: c, radius: w * 0.18)));
        break;
      case Spec.pearl:
        final hue = (200 + x * 140 + y * 80) % 360;
        final tint = HSVColor.fromAHSV(1, hue, 0.35, 1).toColor();
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(colors: [
                tint.withValues(alpha: (0.45 * s * k).clamp(0.0, 1.0)),
                white(0.12 * s),
                white(0),
              ], stops: const [0, 0.45, 1])
                  .createShader(Rect.fromCircle(center: c, radius: w * 0.7)));
        break;
    }

    _glints(canvas, size, c, s, textured);
  }

  /// A texture catches the light: its raised bits glint where the highlight is.
  void _glints(Canvas canvas, Size size, Offset c, double s, bool textured) {
    final rect = Offset.zero & size;
    final w = size.width;
    if (textured) {
      canvas.saveLayer(rect, Paint());
      canvas.drawPicture(texturePicture(texture, size, glint: true));
      canvas.drawRect(
          rect,
          Paint()
            ..blendMode = BlendMode.srcIn
            ..shader = RadialGradient(colors: [
              Color.fromRGBO(255, 255, 255, (0.75 * s).clamp(0.0, 1.0)),
              Color.fromRGBO(255, 255, 255, (0.18 * s).clamp(0.0, 1.0)),
              const Color.fromRGBO(255, 255, 255, 0),
            ], stops: const [0, 0.4, 1])
                .createShader(Rect.fromCircle(center: c, radius: w * 0.55)));
      canvas.restore();
    }
  }

  /// A diagonal streak of light through [c].
  void _band(Canvas canvas, Size size, Offset c, double a, double width) {
    if (a <= 0) return;
    final w = size.width, h = size.height;
    final t = ((c.dx / w) * 0.7 + (c.dy / h) * 0.3).clamp(0.05, 0.95);
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0x00FFFFFF),
              Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0)),
              const Color(0x00FFFFFF),
            ],
            stops: [(t - width).clamp(0.0, 1.0), t, (t + width).clamp(0.0, 1.0)],
          ).createShader(Offset.zero & Size(w, h)));
  }

  @override
  bool shouldRepaint(covariant SpecPainter old) =>
      old.x != x ||
      old.y != y ||
      old.finish != finish ||
      old.shine != shine ||
      old.texture != texture ||
      old.light != light ||
      old.tint != tint;
}

/// The card's thickness: many thin slices, so the side reads as one solid
/// edge that shades smoothly, not three stacked layers. Plus a soft shadow
/// that moves with the card.
class EdgePainter extends CustomPainter {
  EdgePainter({
    required this.x,
    required this.y,
    required this.depth,
    required this.color,
    required this.radius,
    this.clipper,
    this.shadow = true,
  });
  final double x, y, depth, radius;
  final Color color;
  final CustomClipper<Path>? clipper;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = clipper?.getClip(size) ??
        (Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius))));
    if (shadow) {
      canvas.drawPath(
          shape.shift(Offset(x * 10, 16 - y * 10)),
          Paint()
            ..color = const Color.fromRGBO(0, 0, 0, 0.45)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
    }
    final n = (depth * 1.5).clamp(4, 14).round();
    final p = Paint();
    for (var i = n; i >= 1; i--) {
      final f = i / n;
      p.color = Color.lerp(color, Colors.black, 0.22 + 0.38 * f)!;
      // the side you see is the one turned towards you: tip the right edge away
      // and the left edge shows, tip the top away and the bottom shows (and the
      // other way round), with a little thickness along the bottom at rest
      canvas.drawPath(shape.shift(Offset(x * depth * f, depth * f * (0.6 - y * 1.3))), p);
    }
  }

  @override
  bool shouldRepaint(covariant EdgePainter old) =>
      old.x != x || old.y != y || old.depth != depth || old.color != color || old.radius != radius;
}

/// Set by the wallet stack: glass cards there blur the card behind them.
class GlassBackdrop extends InheritedWidget {
  const GlassBackdrop({super.key, required this.on, required super.child});
  final bool on;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassBackdrop>()?.on ?? false;

  @override
  bool updateShouldNotify(GlassBackdrop old) => old.on != on;
}

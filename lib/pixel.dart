import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Draws a bitmap from rows of characters: '.' empty, '#' ink, 'a' accent.
class PixelArt extends StatelessWidget {
  const PixelArt(this.rows,
      {super.key,
      this.size = 24,
      this.ink = Pal.ink,
      this.accent = Pal.warn,
      this.reveal = 1});
  final List<String> rows;
  final double size;
  final Color ink;
  final Color accent;

  /// 0..1: draw only the first part of the rows (for scan-in effects).
  final double reveal;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _PixelPainter(rows, ink, accent, reveal),
    );
  }
}

class _PixelPainter extends CustomPainter {
  _PixelPainter(this.rows, this.ink, this.accent, this.reveal);
  final List<String> rows;
  final Color ink;
  final Color accent;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    if (rows.isEmpty) return;
    final h = rows.length;
    final w = rows.first.length;
    final cell = math.min(size.width / w, size.height / h);
    final ox = (size.width - cell * w) / 2;
    final oy = (size.height - cell * h) / 2;
    final pi = Paint()..color = ink;
    final pa = Paint()..color = accent;
    final shown = (h * reveal).ceil();
    for (var y = 0; y < math.min(h, shown); y++) {
      final r = rows[y];
      for (var x = 0; x < r.length; x++) {
        final ch = r[x];
        if (ch == '.') continue;
        canvas.drawRect(
            Rect.fromLTWH(ox + x * cell, oy + y * cell, cell + 0.3, cell + 0.3),
            ch == 'a' ? pa : pi);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelPainter old) =>
      old.rows != rows ||
      old.ink != ink ||
      old.accent != accent ||
      old.reveal != reveal;
}

/// A fine checker of dark pixels laid over gradients, so they read as
/// 'printed on a screen' rather than smooth.
class Dither extends StatelessWidget {
  const Dither({super.key, this.opacity = 0.22, this.cell = 2});
  final double opacity;
  final double cell;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _DitherPainter(opacity, cell), size: Size.infinite),
    );
  }
}

class _DitherPainter extends CustomPainter {
  _DitherPainter(this.opacity, this.cell);
  final double opacity;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = alpha(Colors.black, opacity);
    final step = cell * 2;
    for (double y = 0; y < size.height; y += step) {
      for (double x = 0; x < size.width; x += step) {
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), p);
        canvas.drawRect(Rect.fromLTWH(x + cell, y + cell, cell, cell), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DitherPainter old) =>
      old.opacity != opacity || old.cell != cell;
}

/// Card patterns from the design: dots, grid, stripes, waves, topo.
const cardPatterns = ['none', 'dots', 'grid', 'stripes', 'waves', 'topo'];

class PatternLayer extends StatelessWidget {
  const PatternLayer(this.pattern, {super.key, this.opacity = 0.28, this.shift = 0});
  final String pattern;
  final double opacity;

  /// 0..1, slides the pattern slowly when animated.
  final double shift;

  @override
  Widget build(BuildContext context) {
    if (pattern == 'none') return const SizedBox.shrink();
    return IgnorePointer(
      child: ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          colors: [Colors.white, Colors.transparent],
          stops: [0.1, 0.95],
        ).createShader(r),
        blendMode: BlendMode.dstIn,
        child: CustomPaint(
            painter: _PatternPainter(pattern, opacity, shift),
            size: Size.infinite),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter(this.pattern, this.opacity, this.shift);
  final String pattern;
  final double opacity;
  final double shift;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = alpha(Colors.white, opacity)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final f = Paint()..color = alpha(Colors.white, opacity * 1.4);
    final off = shift * 40;
    switch (pattern) {
      case 'dots':
        for (double y = 5; y < size.height; y += 10) {
          for (double x = 5 - off % 10; x < size.width; x += 10) {
            canvas.drawCircle(Offset(x, y), 1.3, f);
          }
        }
        break;
      case 'grid':
        for (double x = -(off % 14); x < size.width; x += 14) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
        for (double y = 0; y < size.height; y += 14) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        break;
      case 'stripes':
        p.strokeWidth = 2;
        for (double x = -size.height - (off % 10); x < size.width; x += 10) {
          canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
        }
        break;
      case 'waves':
        for (double y = 6; y < size.height; y += 12) {
          final path = Path()..moveTo(-off % 20 - 20, y);
          for (double x = -off % 20 - 20; x < size.width + 20; x += 20) {
            path.quadraticBezierTo(x + 5, y - 5, x + 10, y);
            path.quadraticBezierTo(x + 15, y + 5, x + 20, y);
          }
          canvas.drawPath(path, p);
        }
        break;
      case 'topo':
        final c = Offset(size.width * 0.15 + off, size.height * 0.5);
        for (double r = 8; r < size.width * 1.2; r += 8) {
          canvas.drawCircle(c, r, p);
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter old) =>
      old.pattern != pattern || old.shift != shift || old.opacity != opacity;
}

/// Horizontal CRT scanlines for the retro screens.
class Scanlines extends StatelessWidget {
  const Scanlines({super.key, this.opacity = 0.18});
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _ScanPainter(opacity), size: Size.infinite),
    );
  }
}

class _ScanPainter extends CustomPainter {
  _ScanPainter(this.opacity);
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = alpha(Colors.black, opacity);
    for (double y = 0; y < size.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant _ScanPainter old) => old.opacity != opacity;
}

/// Pixel avatars for the member card.
const avatars = <List<String>>[
  [
    '............',
    '...######...',
    '..#......#..',
    '.#..#..#..#.',
    '.#........#.',
    '.#..#..#..#.',
    '.#...##...#.',
    '..#......#..',
    '...######...',
    '..#......#..',
    '.#........#.',
    '############',
  ],
  [
    '.#........#.',
    '.##......##.',
    '.#.######.#.',
    '.#........#.',
    '.#.##..##.#.',
    '.#........#.',
    '.#...##...#.',
    '..#.#..#.#..',
    '...######...',
    '..##....##..',
    '.#..#..#..#.',
    '.#........#.',
  ],
  [
    '.....##.....',
    '.....##.....',
    '..########..',
    '..#......#..',
    '..#.##.#.#..',
    '..#......#..',
    '..#.####.#..',
    '..########..',
    '....#..#....',
    '.##########.',
    '.#.#....#.#.',
    '.#.#....#.#.',
  ],
  [
    '............',
    '...######...',
    '..#......#..',
    '.#........#.',
    '.#.##..##.#.',
    '.#.##..##.#.',
    '.#........#.',
    '..#.#..#.#..',
    '...#.##.#...',
    '....#..#....',
    '............',
    '............',
  ],
  [
    '............',
    '.....##.....',
    '....####....',
    '....####....',
    '############',
    '.##########.',
    '..########..',
    '...######...',
    '..###..###..',
    '..##....##..',
    '.##......##.',
    '............',
  ],
  [
    '............',
    '..##....##..',
    '.####..####.',
    '############',
    '############',
    '.##########.',
    '..########..',
    '...######...',
    '....####....',
    '.....##.....',
    '............',
    '............',
  ],
];
const avatarNames = ['YOU', 'CAT', 'BOT', 'GHOST', 'STAR', 'HEART'];

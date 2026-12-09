import 'package:flutter/material.dart';

import 'pixel.dart';

/// Ten pixel postage stamps for stamp cards. '#' is dark ink, 'a' is the
/// light highlight, the rest is the stamp's own colour.
class StampDesign {
  const StampDesign(this.name, this.color, this.art);
  final String name;
  final Color color;
  final List<String> art;
}

List<String> _norm(List<String> rows) => [
      for (var i = 0; i < 16; i++)
        (i < rows.length ? rows[i] : '').padRight(16, '.').substring(0, 16)
    ];

final stampDesigns = <StampDesign>[
  StampDesign('CAT', const Color(0xFFD35B45), _norm([
    '................',
    '................',
    '..#.......#.....',
    '..##.....##.....',
    '..#########.....',
    '..#.a#.a#.#.....',
    '..#########.....',
    '...#######......',
    '...########.....',
    '..##########....',
    '..##########.#..',
    '..##########.#..',
    '..##########.#..',
    '...#.#..#.#..#..',
    '...#.#..#.#.##..',
  ])),
  StampDesign('COFFEE', const Color(0xFF9A6A45), _norm([
    '................',
    '.....a..a.......',
    '....a..a........',
    '.....a..a.......',
    '................',
    '..##########....',
    '..#aaaaaaaa####.',
    '..#aaaaaaaa#..#.',
    '..#aaaaaaaa#..#.',
    '..#aaaaaaaa####.',
    '..#aaaaaaaa#....',
    '...#aaaaaa#.....',
    '....######......',
    '.############...',
  ])),
  StampDesign('STAR', const Color(0xFF3D6FE0), _norm([
    '................',
    '.......##.......',
    '.......##.......',
    '......####......',
    '......#aa#......',
    '.##############.',
    '..############..',
    '...##########...',
    '....########....',
    '....###..###....',
    '...###....###...',
    '...##......##...',
    '..##........##..',
  ])),
  StampDesign('HEART', const Color(0xFFE76FA8), _norm([
    '................',
    '................',
    '..####...####...',
    '.######.######..',
    '.#aa##########..',
    '.#a###########..',
    '.#############..',
    '..###########...',
    '...#########....',
    '....#######.....',
    '.....#####......',
    '......###.......',
    '.......#........',
  ])),
  StampDesign('ROCKET', const Color(0xFF4C8BD8), _norm([
    '................',
    '.......##.......',
    '......####......',
    '......#aa#......',
    '.....##aa##.....',
    '.....######.....',
    '.....##aa##.....',
    '.....######.....',
    '....########....',
    '...##.####.##...',
    '...#..####..#...',
    '.......aa.......',
    '......a..a......',
    '.......aa.......',
  ])),
  StampDesign('MUSHROOM', const Color(0xFF4FA37E), _norm([
    '................',
    '.....######.....',
    '...##aa####aa...',
    '..###aa####aa#..',
    '.##############.',
    '.#aa####aa#####.',
    '.##############.',
    '....########....',
    '.....#a##a#.....',
    '.....######.....',
    '.....######.....',
    '.....######.....',
    '....########....',
  ])),
  StampDesign('GHOST', const Color(0xFF8E74D8), _norm([
    '................',
    '.....######.....',
    '....########....',
    '...##########...',
    '...##aa##aa##...',
    '...##aa##aa##...',
    '...##########...',
    '...##########...',
    '...##########...',
    '...##########...',
    '...##.##.##.##..',
    '...#..#..#..#...',
  ])),
  StampDesign('PLANET', const Color(0xFFE59A35), _norm([
    '................',
    '................',
    '.......#####....',
    '.....#########..',
    '....###aa######.',
    '.aa.##########..',
    '..aa###########.',
    '....aaaa#######.',
    '....##aaaa####..',
    '.....######aa...',
    '.......####..aa.',
  ])),
  StampDesign('CROWN', const Color(0xFF2FB06E), _norm([
    '................',
    '................',
    '................',
    '..#....#....#...',
    '..##..###..##...',
    '..###.###.###...',
    '..###########...',
    '..#a###a###a#...',
    '..###########...',
    '..###########...',
    '..aaaaaaaaaaa...',
  ])),
  StampDesign('BOLT', const Color(0xFFE0483E), _norm([
    '................',
    '........####....',
    '.......####.....',
    '......####......',
    '.....####.......',
    '....#########...',
    '.......#####....',
    '......####......',
    '.....###........',
    '....###.........',
    '....##..........',
    '...##...........',
  ])),
];

Color _shade(Color c, double l) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness + l).clamp(0.0, 1.0)).toColor();
}

/// A perforated pixel postage stamp, drawn entirely on a pixel grid:
/// tooth perforations, two-tone paper, bevelled field, tonal art.
class PostageStamp extends StatelessWidget {
  const PostageStamp(
      {super.key,
      required this.design,
      this.size = 64,
      this.label,
      this.empty = false});
  final StampDesign design;
  final double size;
  final String? label;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 26 / 22,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _StampPainter(design, empty))),
        if (!empty && label != null)
          Positioned(
            right: size * 4 / 22,
            bottom: size * 3.2 / 22,
            child: Text(label!,
                style: TextStyle(
                    fontFamily: 'Silkscreen',
                    fontSize: size * 0.16,
                    height: 1,
                    color: _shade(design.color, 0.38))),
          ),
      ]),
    );
  }
}

class _StampPainter extends CustomPainter {
  _StampPainter(this.design, this.empty);
  final StampDesign design;
  final bool empty;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 22, h = 26;
    final cw = size.width / w, ch = size.height / h;
    void px(int x, int y, Color c) =>
        canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.3, ch + 0.3), Paint()..color = c);

    if (empty) {
      const c = Color(0xFF2A2733);
      for (var x = 1; x < w - 1; x += 2) {
        px(x, 1, c);
        px(x, h - 2, c);
      }
      for (var y = 1; y < h - 1; y += 2) {
        px(1, y, c);
        px(w - 2, y, c);
      }
      return;
    }

    const paperLight = Color(0xFFE8CFAF);
    const paperDark = Color(0xFFA88F74);
    // paper body with tooth perforations, light top-left, shaded bottom-right
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final edgeX = x == 0 || x == w - 1;
        final edgeY = y == 0 || y == h - 1;
        if (edgeX && edgeY) continue;
        if (edgeY && x.isOdd) continue; // teeth along top/bottom
        if (edgeX && y.isOdd) continue; // teeth along sides
        final dark = x + y > (w + h) * 0.62;
        px(x, y, dark ? paperDark : paperLight);
      }
    }
    // the field
    final base = design.color;
    final fDark = _shade(base, -0.14);
    final fLight = _shade(base, 0.12);
    final ink = _shade(base, -0.34);
    final hi = _shade(base, 0.3);
    for (var y = 3; y < h - 3; y++) {
      for (var x = 3; x < w - 3; x++) {
        Color c = base;
        if (x == 3 || y == h - 4) c = fDark; // shadow edges
        if (y == 3 || x == w - 4) c = fLight; // light edges
        px(x, y, c);
      }
    }
    // inner bevel line
    for (var x = 4; x < w - 4; x++) {
      px(x, 4, _shade(base, -0.06));
    }
    // art, 16x16 centred in the field above the number row
    for (var y = 0; y < 16; y++) {
      final row = design.art[y];
      for (var x = 0; x < 16; x++) {
        final ch2 = row[x];
        if (ch2 == '.') continue;
        px(3 + x, 4 + y, ch2 == 'a' ? hi : ink);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StampPainter old) =>
      old.design != design || old.empty != empty;
}

/// Gold pixel frame, like a page in a stamp album.
class StampBookFrame extends StatelessWidget {
  const StampBookFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _FramePainter(),
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const u = 4.0;
    const gold = Color(0xFF9C7246);
    const mid = Color(0xFF6B5034);
    const deep = Color(0xFF453829);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1C1D26));
    void bar(double x, double y, double w, double h, Color c) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = c);
    // outer and inner rules, broken into tones like an old frame
    final cols = [gold, mid, deep, gold, mid];
    final segW = size.width / cols.length;
    for (var i = 0; i < cols.length; i++) {
      bar(i * segW, 0, segW, u, cols[i]);
      bar(i * segW, size.height - u, segW, u, cols[(i + 2) % cols.length]);
      bar(i * segW + u * 2, u * 2.5, segW, u * 0.8, cols[(i + 1) % cols.length]);
      bar(i * segW, size.height - u * 3.3, segW, u * 0.8, cols[(i + 3) % cols.length]);
    }
    final segH = size.height / cols.length;
    for (var i = 0; i < cols.length; i++) {
      bar(0, i * segH, u, segH, cols[(i + 1) % cols.length]);
      bar(size.width - u, i * segH, u, segH, cols[(i + 3) % cols.length]);
      bar(u * 2.5, i * segH, u * 0.8, segH, cols[(i + 2) % cols.length]);
      bar(size.width - u * 3.3, i * segH, u * 0.8, segH, cols[i % cols.length]);
    }
    // corner ornaments
    for (final c in [
      Offset.zero,
      Offset(size.width - u * 5, 0),
      Offset(0, size.height - u * 5),
      Offset(size.width - u * 5, size.height - u * 5),
    ]) {
      bar(c.dx, c.dy, u * 5, u, gold);
      bar(c.dx, c.dy, u, u * 5, gold);
      bar(c.dx + u * 2, c.dy + u * 2, u, u, gold);
    }
  }

  @override
  bool shouldRepaint(covariant _FramePainter old) => false;
}

StampDesign stampOf(int i) => stampDesigns[i.clamp(0, stampDesigns.length - 1)];

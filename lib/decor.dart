import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import 'pixel.dart';
import 'stamps.dart';
import 'store.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Wax seals: pressed pixel wax with an emblem.

const sealEmblems = <String, List<String>>{
  'c': [ // the C from the COUNTER app icon
    '..####..',
    '##....##',
    '#......#',
    '#.......',
    '#.......',
    '#.......',
    '#.......',
    '#......#',
    '##....##',
    '..####..',
  ],
  'star': [
    '....#....',
    '...#.#...',
    '####.####',
    '.#.....#.',
    '..#...#..',
    '.#..#..#.',
    '.#.#.#.#.',
    '.##...##.',
  ],
  'heart': [
    '.##...##.',
    '#..#.#..#',
    '#...#...#',
    '#.......#',
    '.#.....#.',
    '..#...#..',
    '...#.#...',
    '....#....',
  ],
  'crown': [
    '.........',
    '#...#...#',
    '##.###.##',
    '#########',
    '#########',
    '#########',
    '.........',
    '#########',
    '.........',
  ],
  'bolt': [
    '.....###.',
    '....###..',
    '...###...',
    '..######.',
    '.....##..',
    '....##...',
    '...##....',
    '..##.....',
    '.#.......',
  ],
  'moon': [
    '...####..',
    '..##.....',
    '.##......',
    '.##......',
    '.##......',
    '.##......',
    '..##.....',
    '...####..',
    '.........',
  ],
};

/// A seal: a chunky pixel coin with an emblem pressed into it.
class WaxSeal extends StatelessWidget {
  const WaxSeal({super.key, required this.color, this.emblem = 'c', this.size = 34});
  final Color color;
  final String emblem;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _WaxPainter(color, sealEmblems[emblem] ?? sealEmblems['c']!)),
      );
}

/// A pixel wax seal: mostly round with small pressed notches, a soft
/// two-tone rim (lit top left), a groove, and the emblem in light lines.
/// Drawn on a 26x26 grid so it stays crisp at any size.
class _WaxPainter extends CustomPainter {
  _WaxPainter(this.color, this.emblem);
  final Color color;
  final List<String> emblem;

  static const n = 26;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / n;
    Color mix(Color to, double t) => Color.lerp(color, to, t)!;
    void px(int x, int y, Color col) =>
        canvas.drawRect(Rect.fromLTWH(x * c, y * c, c + 0.35, c + 0.35), Paint()..color = col);
    const cx = 12.5, cy = 12.5, r = 11.3;
    double rad(double a) => r + 0.3 * math.sin(a * 11 + 0.7);
    // the shape, then one pass that trims stray single pixels
    var m = List.generate(n, (y) => List.generate(n, (x) => math.sqrt(math.pow(x - cx, 2) + math.pow(y - cy, 2)) <= rad(math.atan2(y - cy, x - cx))));
    int nb(List<List<bool>> mm, int x, int y) {
      var k = 0;
      for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
        final xx = x + dx, yy = y + dy;
        if (xx >= 0 && yy >= 0 && xx < n && yy < n && mm[yy][xx]) k++;
      }
      return k;
    }
    final mm = m;
    m = List.generate(n, (y) => List.generate(n, (x) => mm[y][x] && nb(mm, x, y) >= 3));
    // shadow under it
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (m[y][x] && x + 1 < n && y + 1 < n) px(x + 1, y + 1, const Color(0x38000000));
      }
    }
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (!m[y][x]) continue;
        final dx = x - cx, dy = y - cy;
        final d = math.sqrt(dx * dx + dy * dy);
        final l = (-dx - dy) / (r * 1.4);
        Color col;
        if (nb(m, x, y) < 4) {
          col = mix(Colors.black, 0.32); // the edge
        } else if (d > r - 3.1) {
          col = l > 0.05 ? mix(Colors.white, 0.26) : mix(Colors.black, 0.16); // rim
        } else if (d > r - 4.0) {
          col = mix(Colors.black, 0.13); // groove
        } else {
          col = l > 0.3 ? mix(Colors.white, 0.1) : (l < -0.3 ? mix(Colors.black, 0.07) : color);
        }
        px(x, y, col);
      }
    }
    for (final (x, y) in const [(6, 5), (5, 6), (7, 4)]) {
      px(x, y, mix(Colors.white, 0.55)); // a little glint
    }
    final ox = 13 - emblem[0].length ~/ 2, oy = 13 - emblem.length ~/ 2;
    for (var y = 0; y < emblem.length; y++) {
      for (var x = 0; x < emblem[y].length; x++) {
        if (emblem[y][x] == '#') px(ox + x, oy + y + 1, mix(Colors.black, 0.2));
      }
    }
    for (var y = 0; y < emblem.length; y++) {
      for (var x = 0; x < emblem[y].length; x++) {
        if (emblem[y][x] == '#') px(ox + x, oy + y, mix(Colors.white, 0.42));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WaxPainter old) => old.color != color || old.emblem != emblem;
}

// ---------------------------------------------------------------------------
// Your own stickers: drawn, a pixelated photo, or a photo as it is.

List<Map<String, dynamic>> mineOf(CardItem c) {
  final l = c.data['mine'];
  if (l is! List) return const [];
  return l.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).take(2).toList();
}

/// One custom sticker, on a white postage-stamp frame like the built-in ones.
class MySticker extends StatelessWidget {
  const MySticker({super.key, required this.data, this.size = 34});
  final Map<String, dynamic> data;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget inner;
    switch (data['k']) {
      case 'px':
        final n = (data['n'] as num?)?.toInt() ?? 16;
        final cols = (data['c'] as List).map((e) => (e as num).toInt()).toList();
        inner = CustomPaint(painter: _PxPainter(n, cols));
        break;
      case 'img':
        inner = Image.memory(base64Decode(data['b'] as String), fit: BoxFit.cover, gaplessPlayback: true);
        break;
      default: // drawn
        final rows = (data['rows'] as List).cast<String>();
        inner = PixelArt(rows, size: size, ink: Color((data['ink'] as num?)?.toInt() ?? 0xFF16141A));
    }
    return Container(
      width: size,
      height: size * 1.15,
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.06),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(size * 0.03), child: inner),
    );
  }
}

class _PxPainter extends CustomPainter {
  _PxPainter(this.n, this.cols);
  final int n;
  final List<int> cols;

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / n, ch = size.height / n;
    for (var i = 0; i < cols.length && i < n * n; i++) {
      if (cols[i] == 0) continue;
      canvas.drawRect(Rect.fromLTWH((i % n) * cw, (i ~/ n) * ch, cw + 0.4, ch + 0.4), Paint()..color = Color(cols[i]));
    }
  }

  @override
  bool shouldRepaint(covariant _PxPainter old) => old.cols != cols;
}

/// A photo as a small sticker, kept as it is (no pixels), squared and shrunk.
Map<String, dynamic>? photoSticker(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) return null;
  final side = math.min(src.width, src.height);
  final sq = img.copyCrop(src, x: (src.width - side) ~/ 2, y: (src.height - side) ~/ 2, width: side, height: side);
  final small = img.copyResize(sq, width: 160, height: 160, interpolation: img.Interpolation.average);
  return {'k': 'img', 'b': base64Encode(img.encodeJpg(small, quality: 82))};
}

// ---------------------------------------------------------------------------
// Where things sit on the card: fractions of its width and height.

Offset? placeOf(CardItem c, String key) {
  final m = c.data['place'];
  if (m is! Map) return null;
  final v = m[key];
  if (v is List && v.length == 2) return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  return null;
}

/// Default spots, so a card looks right before anyone drags anything.
Offset defaultPlace(String key) {
  switch (key) {
    // bottom-right corner, clear of the name and the line under it
    case 'seal':
      return const Offset(0.92, 0.8);
    case 's0':
      return const Offset(0.8, 0.8);
    case 's1':
      return const Offset(0.69, 0.84);
    case 's2':
      return const Offset(0.58, 0.8);
    case 'm0':
      return const Offset(0.86, 0.3);
    default:
      return const Offset(0.72, 0.3);
  }
}

/// A mini card you can drag the seal and stickers around on.
class ArrangeBoard extends StatefulWidget {
  const ArrangeBoard({
    super.key,
    required this.background,
    required this.items,
    required this.place,
    required this.onMoved,
  });

  /// The card face behind everything.
  final Widget background;

  /// key -> widget, for each thing that can be moved.
  final Map<String, Widget> items;
  final Map<String, Offset> place;
  final void Function(String key, Offset fraction) onMoved;

  @override
  State<ArrangeBoard> createState() => _ArrangeBoardState();
}

class _ArrangeBoardState extends State<ArrangeBoard> {
  String? _held;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.586,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        return ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(children: [
            Positioned.fill(child: widget.background),
            for (final e in widget.items.entries)
              Builder(builder: (context) {
                final f = widget.place[e.key] ?? defaultPlace(e.key);
                return Positioned(
                  left: f.dx * w - 20,
                  top: f.dy * h - 20,
                  child: GestureDetector(
                    onPanStart: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _held = e.key);
                    },
                    onPanUpdate: (d) {
                      final now = widget.place[e.key] ?? defaultPlace(e.key);
                      final next = Offset(
                        (now.dx + d.delta.dx / w).clamp(0.04, 0.96),
                        (now.dy + d.delta.dy / h).clamp(0.06, 0.94),
                      );
                      widget.onMoved(e.key, next);
                    },
                    onPanEnd: (_) {
                      HapticFeedback.lightImpact();
                      setState(() => _held = null);
                    },
                    child: AnimatedScale(
                      scale: _held == e.key ? 1.2 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: SizedBox(width: 40, height: 40, child: Center(child: e.value)),
                    ),
                  ),
                );
              }),
          ]),
        );
      }),
    );
  }
}

/// Built-in sticker art, for the board and the card.
Widget builtInSticker(int i, {double size = 34}) => PostageStamp(design: stampOf(i), size: size);

/// Theme helpers kept here so the decor file stands alone.
TextStyle decorLabel() => pixel(11, color: Pal.muted);

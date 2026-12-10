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
// Wax seals: a melted blob of wax with an emblem pressed into it.

const sealEmblems = <String, List<String>>{
  'star': [
    '....#....',
    '....#....',
    '...###...',
    '#########',
    '.#######.',
    '..#####..',
    '..##.##..',
    '.##...##.',
    '.#.....#.',
  ],
  'heart': [
    '.........',
    '.##...##.',
    '####.####',
    '#########',
    '#########',
    '.#######.',
    '..#####..',
    '...###...',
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
  'c': [
    '..#####..',
    '.##...##.',
    '##.......',
    '##.......',
    '##.......',
    '##.......',
    '##.......',
    '.##...##.',
    '..#####..',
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
  const WaxSeal({super.key, required this.color, this.emblem = 'star', this.size = 34});
  final Color color;
  final String emblem;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _WaxPainter(color, sealEmblems[emblem] ?? sealEmblems['star']!)),
      );
}

/// A chunky pixel coin seal: thick dark outline, a rim lit from the top
/// left, a pressed groove, a shaded face with the emblem raised out of it,
/// and a little glint. Drawn on a 22x22 grid so it stays crisp.
class _WaxPainter extends CustomPainter {
  _WaxPainter(this.color, this.emblem);
  final Color color;
  final List<String> emblem;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 22;
    final c = size.width / n;
    final outline = Color.lerp(color, Colors.black, 0.62)!;
    final shade = Color.lerp(color, Colors.black, 0.28)!;
    final deep = Color.lerp(color, Colors.black, 0.42)!;
    final lit = Color.lerp(color, Colors.white, 0.32)!;
    final glint = Color.lerp(color, Colors.white, 0.75)!;
    void px(int x, int y, Color col) =>
        canvas.drawRect(Rect.fromLTWH(x * c, y * c, c + 0.35, c + 0.35), Paint()..color = col);
    const cx = 10.5, cy = 10.5, r = 10.0;
    // soft drop shadow, down and to the right
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final d = math.sqrt(math.pow(x - cx - 1, 2) + math.pow(y - cy - 1.4, 2));
        if (d < r) px(x, y, const Color(0x40000000));
      }
    }
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = x - cx, dy = y - cy;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > r) continue;
        final light = (-dx - dy) / (r * 1.4); // +1 top-left, -1 bottom-right
        Color col;
        if (d > r - 1.1) {
          col = outline; // the thick pixel outline
        } else if (d > r - 3.0) {
          col = light > 0.15 ? lit : (light < -0.2 ? shade : color); // rim
        } else if (d > r - 3.9) {
          col = deep; // pressed groove
        } else {
          col = light > 0.35 ? Color.lerp(color, Colors.white, 0.12)! : (light < -0.35 ? Color.lerp(color, Colors.black, 0.1)! : color);
        }
        px(x, y, col);
      }
    }
    // the glint on the rim, top left
    for (final (x, y) in [(5, 4), (4, 5), (6, 3), (3, 7)]) {
      px(x, y, glint);
    }
    // emblem, raised: a dark edge below-right, lit face
    final ox = 11 - emblem[0].length ~/ 2, oy = 11 - emblem.length ~/ 2;
    for (var y = 0; y < emblem.length; y++) {
      for (var x = 0; x < emblem[y].length; x++) {
        if (emblem[y][x] == '#') px(ox + x + 1, oy + y + 1, deep);
      }
    }
    for (var y = 0; y < emblem.length; y++) {
      for (var x = 0; x < emblem[y].length; x++) {
        if (emblem[y][x] == '#') px(ox + x, oy + y, lit);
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
    case 'seal':
      return const Offset(0.1, 0.82);
    case 's0':
      return const Offset(0.9, 0.78);
    case 's1':
      return const Offset(0.78, 0.84);
    case 's2':
      return const Offset(0.66, 0.78);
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

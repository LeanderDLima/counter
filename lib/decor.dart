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
import 'platform.dart';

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
  'pad': [ // secret: the Konami code
    '.........',
    '.#######.',
    '#.#...#.#',
    '###.#.#.#',
    '#.#...#.#',
    '#########',
    '.##...##.',
    '.........',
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
  return l
      .whereType<Map>()
      // a photo sticker whose picture is missing is skipped, not drawn
      .where((m) => m['k'] != 'img' || m['b'] is String)
      .map((m) => Map<String, dynamic>.from(m))
      .take(2)
      .toList();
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
        inner = Image.memory(_stickerBytes(data['b'] as String), fit: BoxFit.cover, gaplessPlayback: true);
        break;
      default: // drawn
        final rows = (data['rows'] as List).cast<String>();
        inner = PixelArt(rows, size: size, ink: Color((data['ink'] as num?)?.toInt() ?? 0xFF16141A));
    }
    // the same perforated paper stamp as the built-in stickers, with your
    // picture in the field
    final cw = size / 22, ch = size * 26 / 22 / 26;
    return SizedBox(
      width: size,
      height: size * 26 / 22,
      child: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: _PaperPainter())),
        Positioned(
          left: 3 * cw,
          top: 3 * ch,
          width: 16 * cw,
          height: 20 * ch,
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: Color(0xFFF4F1EA)),
              FittedBox(fit: BoxFit.cover, child: SizedBox(width: size, height: size, child: inner)),
              // the field's bevel: lit top, shaded bottom, like the printed ones
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0x55FFFFFF), width: 1.2),
                      bottom: BorderSide(color: Color(0x40000000), width: 1.2),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// The stamp paper: tooth perforations, light top-left, shaded bottom-right.
class _PaperPainter extends CustomPainter {
  const _PaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const w = 22, h = 26;
    final cw = size.width / w, ch = size.height / h;
    const light = Color(0xFFE8CFAF), dark = Color(0xFFA88F74);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final ex = x == 0 || x == w - 1, ey = y == 0 || y == h - 1;
        if (ex && ey) continue;
        if (ey && x.isOdd) continue;
        if (ex && y.isOdd) continue;
        canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.3, ch + 0.3),
            Paint()..color = x + y > (w + h) * 0.62 ? dark : light);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PaperPainter old) => false;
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

/// Default spots, so a card looks right before anyone drags anything. They
/// keep clear of the tag (top left), the icon (top right) and the name and
/// the line under it (bottom left), and scatter a little so it looks stuck
/// on by hand.
Offset defaultPlace(String key) {
  switch (key) {
    case 'seal':
      return const Offset(0.92, 0.82);
    case 's0':
      return const Offset(0.8, 0.85);
    case 's1':
      return const Offset(0.7, 0.79);
    case 's2':
      return const Offset(0.56, 0.28);
    case 's3':
      return const Offset(0.66, 0.44);
    case 'm0':
      return const Offset(0.45, 0.5);
    default:
      return const Offset(0.33, 0.44);
  }
}

/// The member card keeps its numbers bottom right, so its seal and stickers
/// sit in the open space above them instead of on top.
Offset memberPlace(String key) => switch (key) {
      'seal' => const Offset(0.9, 0.42),
      's0' => const Offset(0.75, 0.36),
      's1' => const Offset(0.61, 0.24),
      's2' => const Offset(0.47, 0.17),
      _ => defaultPlace(key),
    };

/// How each thing leans before anyone changes it, in degrees.
double defaultTurn(String key) =>
    const {'s0': -9.0, 's1': 0.0, 's2': 9.0, 's3': -5.0, 'm0': -6.0, 'm1': 7.0}[key] ?? 0;

/// Size and turn of one sticker or the seal: (scale, degrees).
(double, double) fxOf(CardItem c, String key) {
  final m = c.data['fx'];
  if (m is Map) {
    final v = m[key];
    if (v is List && v.length == 2) return ((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }
  return (1.0, defaultTurn(key));
}

Widget withFx(Widget child, (double, double) f, {double k = 1}) => Transform.rotate(
      angle: f.$2 * math.pi / 180,
      child: Transform.scale(scale: f.$1 * k, child: child),
    );

/// Stickers grow and shrink with the card they're on, so a sticker looks the
/// same on the big card, a ticket, the editor and a small list tile. 207 is
/// the height of a card on the card page.
double decorScale(double height) => (height / 207).clamp(0.45, 1.3);

/// A mini card you can drag the seal and stickers around on. Tap one to
/// pick it, then change its size and turn underneath.
class ArrangeBoard extends StatefulWidget {
  const ArrangeBoard({
    super.key,
    required this.background,
    required this.items,
    required this.place,
    required this.onMoved,
    this.fx = const {},
    this.selected,
    this.onSelect,
    this.aspect = 1.586,
  });

  /// Width over height of the real thing: a card, or a ticket's top.
  final double aspect;

  /// The card face behind everything.
  final Widget background;

  /// key -> widget, for each thing that can be moved.
  final Map<String, Widget> items;
  final Map<String, Offset> place;
  final void Function(String key, Offset fraction) onMoved;

  /// key -> (scale, degrees).
  final Map<String, (double, double)> fx;
  final String? selected;
  final ValueChanged<String>? onSelect;

  @override
  State<ArrangeBoard> createState() => _ArrangeBoardState();
}

class _ArrangeBoardState extends State<ArrangeBoard> {
  String? _held;

  @override
  Widget build(BuildContext context) {
    // the picked one is drawn last, on top
    final keys = widget.items.keys.toList();
    if (widget.selected != null && keys.remove(widget.selected)) keys.add(widget.selected!);
    return AspectRatio(
      aspectRatio: widget.aspect,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final k = decorScale(h);
        return ClipRRect(
          borderRadius: BorderRadius.circular(Round.box),
          child: Stack(children: [
            Positioned.fill(child: widget.background),
            for (final key in keys)
              Builder(builder: (context) {
                final f = widget.place[key] ?? defaultPlace(key);
                final fx = widget.fx[key] ?? (1.0, defaultTurn(key));
                final picked = widget.selected == key;
                return Positioned(
                  left: f.dx * w - 20,
                  top: f.dy * h - 20,
                  child: GestureDetector(
                    onTap: () {
                      buzz('tick');
                      widget.onSelect?.call(key);
                    },
                    onPanStart: (_) {
                      buzz('tick');
                      widget.onSelect?.call(key);
                      setState(() => _held = key);
                    },
                    onPanUpdate: (d) {
                      final now = widget.place[key] ?? defaultPlace(key);
                      final next = Offset(
                        (now.dx + d.delta.dx / w).clamp(0.04, 0.96),
                        (now.dy + d.delta.dy / h).clamp(0.06, 0.94),
                      );
                      widget.onMoved(key, next);
                    },
                    onPanEnd: (_) {
                      buzz('tick');
                      setState(() => _held = null);
                    },
                    child: AnimatedScale(
                      scale: _held == key ? 1.15 : 1,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: withFx(
                          Container(
                            alignment: Alignment.center,
                            decoration: picked
                                ? BoxDecoration(
                                    border: Border.all(color: Colors.white, width: 1.5),
                                    borderRadius: BorderRadius.circular(Round.tag),
                                  )
                                : null,
                            child: widget.items[key],
                          ),
                          fx,
                          k: k,
                        ),
                      ),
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

// ---------------------------------------------------------------------------
// Draw a sticker in colour: still chunky pixels, a small fixed palette.

const stickerPalette = <int>[
  0xFF16141A, 0xFFFFFFFF, 0xFF9A96A3, 0xFFE5484D, 0xFFF29A3C, 0xFFF2C14E, //
  0xFF5FB85A, 0xFF7ED6E8, 0xFF3C9AF0, 0xFF9E6BE6, 0xFFD95FC8, 0xFF8A5A3C,
];

class ColorPixelEditor extends StatefulWidget {
  const ColorPixelEditor({super.key, required this.onChanged, this.n = 16, this.accent});
  final int n;
  final ValueChanged<List<int>> onChanged;

  /// The card's own colour, offered first.
  final Color? accent;

  @override
  State<ColorPixelEditor> createState() => _ColorPixelEditorState();
}

class _ColorPixelEditorState extends State<ColorPixelEditor> {
  late final List<int> _g = List<int>.filled(widget.n * widget.n, 0);
  late final List<int> _palette = [
    if (widget.accent != null && !stickerPalette.contains(widget.accent!.toARGB32())) widget.accent!.toARGB32(),
    ...stickerPalette,
  ];
  late int _ink = _palette.first;
  String _tool = 'paint'; // paint, erase, fill
  bool _mirror = false;
  final List<List<int>> _undo = [];

  int get n => widget.n;

  void _emit() => widget.onChanged(List<int>.of(_g));

  void _snapshot() {
    _undo.add(List<int>.of(_g));
    if (_undo.length > 40) _undo.removeAt(0);
  }

  void _set(int x, int y, int v) {
    _g[y * n + x] = v;
    if (_mirror) _g[y * n + (n - 1 - x)] = v;
  }

  void _fill(int x, int y) {
    final from = _g[y * n + x], to = _ink;
    if (from == to) return;
    final stack = [(x, y)];
    while (stack.isNotEmpty) {
      final (a, b) = stack.removeLast();
      if (a < 0 || b < 0 || a >= n || b >= n || _g[b * n + a] != from) continue;
      _g[b * n + a] = to;
      stack
        ..add((a + 1, b))
        ..add((a - 1, b))
        ..add((a, b + 1))
        ..add((a, b - 1));
    }
  }

  void _at(Offset p, double w, {bool start = false}) {
    final cell = w / n;
    final x = (p.dx / cell).floor(), y = (p.dy / cell).floor();
    if (x < 0 || y < 0 || x >= n || y >= n) return;
    if (start) _snapshot();
    if (_tool == 'fill') {
      if (start) setState(() => _fill(x, y));
    } else {
      setState(() => _set(x, y, _tool == 'erase' ? 0 : _ink));
    }
    _emit();
  }

  Widget _chip(String label, bool on, VoidCallback tap) => GestureDetector(
        onTap: () {
          buzz('tick');
          tap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: on ? Colors.white : Pal.surface2,
            borderRadius: BorderRadius.circular(Round.tile),
          ),
          child: Text(label, style: pixel(9, color: on ? Pal.bg : Colors.white)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, box) {
        final w = math.min(box.maxWidth, 320.0);
        return Center(
          child: GestureDetector(
            onPanDown: (d) => _at(d.localPosition, w, start: true),
            onPanUpdate: (d) => _at(d.localPosition, w),
            child: CustomPaint(size: Size.square(w), painter: _ColorGridPainter(List<int>.of(_g), n)),
          ),
        );
      }),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        for (final col in _palette)
          GestureDetector(
            onTap: () {
              buzz('tick');
              setState(() {
                _ink = col;
                if (_tool == 'erase') _tool = 'paint';
              });
            },
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Color(col),
                borderRadius: BorderRadius.circular(Round.tag),
                border: Border.all(
                    color: _ink == col && _tool != 'erase' ? Colors.white : Pal.line,
                    width: _ink == col && _tool != 'erase' ? 3 : 1),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        _chip('PAINT', _tool == 'paint', () => setState(() => _tool = 'paint')),
        _chip('FILL', _tool == 'fill', () => setState(() => _tool = 'fill')),
        _chip('ERASE', _tool == 'erase', () => setState(() => _tool = 'erase')),
        _chip('MIRROR', _mirror, () => setState(() => _mirror = !_mirror)),
        _chip('UNDO', false, () {
          if (_undo.isEmpty) return;
          setState(() {
            final last = _undo.removeLast();
            for (var i = 0; i < _g.length; i++) {
              _g[i] = last[i];
            }
          });
          _emit();
        }),
        _chip('CLEAR', false, () {
          _snapshot();
          setState(() => _g.fillRange(0, _g.length, 0));
          _emit();
        }),
      ]),
    ]);
  }
}

class _ColorGridPainter extends CustomPainter {
  _ColorGridPainter(this.g, this.n);
  final List<int> g;
  final int n;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / n;
    final a = Paint()..color = const Color(0xFFEDEBE6), b = Paint()..color = const Color(0xFFDCD9D2);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final v = g[y * n + x];
        final r = Rect.fromLTWH(x * cell, y * cell, cell + 0.4, cell + 0.4);
        canvas.drawRect(r, v == 0 ? ((x + y).isEven ? a : b) : (Paint()..color = Color(v)));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ColorGridPainter old) => true;
}

/// Built-in sticker art, for the board and the card.
Widget builtInSticker(int i, {double size = 34}) => PostageStamp(design: stampOf(i), size: size);

/// Theme helpers kept here so the decor file stands alone.
TextStyle decorLabel() => pixel(10, color: Pal.muted);


// A photo sticker used to be decoded again on every redraw (every tilt), which also
// made Flutter treat it as a new picture each time. Now each one is decoded once.
final _stickerCache = <int, Uint8List>{};
Uint8List _stickerBytes(String b) {
  final key = Object.hash(b.length, b.hashCode);
  if (_stickerCache.length > 64) _stickerCache.clear();
  return _stickerCache[key] ??= base64Decode(b);
}

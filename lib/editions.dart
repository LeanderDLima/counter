import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'decor.dart';
import 'perf.dart';
import 'pixel.dart';
import 'stamps.dart';
import 'store.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// Editions: the same card, a different shine. Think Balatro.
// ---------------------------------------------------------------------------

const cardEditions = <String>['base', 'foil', 'holo', 'poly', 'negative', 'gold', 'glitch'];

/// Editions are earned: every time you show a card counts. Turn this off in
/// Settings → Cards to have them all from the start.
const editionUnlock = <String, int>{
  'base': 0, 'foil': 3, 'holo': 10, 'poly': 20, 'gold': 35, 'negative': 50, 'glitch': 75,
};

int totalShows(Store s) => s.all.fold(0, (a, c) => a + c.uses);

/// How many more shows until [e] opens, or 0 if it's yours already.
int showsToUnlock(Store s, String e) {
  if (!s.flag('unlockEditions')) return 0;
  final left = (editionUnlock[e] ?? 0) - totalShows(s);
  return left > 0 ? left : 0;
}

/// The edition just earned by going from [before] to [after] shows, if any.
String? editionEarned(int before, int after) {
  for (final e in editionUnlock.entries) {
    if (e.value > 0 && before < e.value && after >= e.value) return e.key;
  }
  return null;
}

const editionBlurb = <String, String>{
  'base': 'No shine',
  'foil': 'Steel blue, pressed with fine rings that swing round as you tilt',
  'holo': 'A holographic film, pink to cyan as you tilt',
  'poly': 'Every colour at once, rolling through the rainbow as you tilt',
  'negative': 'Everything inverted',
  'gold': 'Warm gold sheen and a gold rim',
  'glitch': 'Scanlines and a colour split',
};

/// Seals sit in a corner of the card, like a wax stamp.
const cardSeals = <String>['none', 'gold', 'red', 'blue', 'purple', 'green', 'pink'];

Color sealColor(String s) {
  switch (s) {
    case 'gold':
      return const Color(0xFFE8B03C);
    case 'red':
      return const Color(0xFFE04A48);
    case 'blue':
      return const Color(0xFF3C9AF0);
    case 'purple':
      return const Color(0xFF9E6BE6);
    case 'green':
      return const Color(0xFF5FB85A);
    case 'pink':
      return const Color(0xFFD95FC8);
    default:
      return Colors.transparent;
  }
}

/// How the phone is tilted, shared down to the shine layers.
class TiltScope extends InheritedWidget {
  const TiltScope({super.key, required this.x, required this.y, required super.child});
  final double x;
  final double y;

  static Offset of(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<TiltScope>();
    return t == null ? Offset.zero : Offset(t.x, t.y);
  }

  @override
  bool updateShouldNotify(TiltScope old) => old.x != x || old.y != y;
}

List<int> stickersOf(CardItem c) {
  final l = c.data['stickers'];
  if (l is! List) return const [];
  return l.whereType<num>().map((e) => e.toInt()).take(4).toList();
}

/// Wraps a card surface with its edition, seal and stickers.
class EditionLayer extends StatefulWidget {
  const EditionLayer(
      {super.key, required this.card, required this.radius, required this.child, this.decor = true, this.corners});

  /// Corners when they aren't all the same (a ticket's top, rounded only on top).
  final BorderRadius? corners;
  final CardItem card;
  final double radius;
  final Widget child;

  /// Show seal and stickers (off for tiny previews).
  final bool decor;

  @override
  State<EditionLayer> createState() => _EditionLayerState();
}

class _EditionLayerState extends State<EditionLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _t =
      AnimationController(vsync: this, duration: const Duration(seconds: 8));

  String get _ed => widget.card.s('edition', 'base');

  @override
  void initState() {
    super.initState();
    Perf.calmChanges.addListener(_sync);
    _sync();
    _sig = _signatureOf(widget.card);
  }

  void _sync() {
    if (!mounted) return;
    // the sheen sits still and only moves when you tilt the phone
    const animated = false;
    if (animated && !_t.isAnimating) _t.repeat();
    if (!animated && _t.isAnimating) _t.stop();
  }

  @override
  void didUpdateWidget(covariant EditionLayer old) {
    super.didUpdateWidget(old);
    _sync();
    _sig = _signatureOf(widget.card);
  }

  @override
  void dispose() {
    Perf.calmChanges.removeListener(_sync);
    _t.dispose();
    super.dispose();
  }

  static List<double> _hue(double deg) {
    final r = deg * math.pi / 180, c = math.cos(r), s = math.sin(r);
    return [
      0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715, 0.072 - c * 0.072 + s * 0.928, 0, 0,
      0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140, 0.072 - c * 0.072 - s * 0.283, 0, 0,
      0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715, 0.072 + c * 0.928 + s * 0.072, 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  // changes whenever anything drawn on the card could change, so the picture is redrawn.
  // Worked out when the card is (re)built, not on every tilt frame.
  String _sig = '';
  String _signatureOf(CardItem c) =>
      '${c.name}|${c.code}|${c.format}|${c.color}|${c.color2}|${c.uses}|${c.data.toString().hashCode}';

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    final ed = _ed;
    final seal = c.s('seal', 'none');
    final stickers = widget.decor ? stickersOf(c) : const <int>[];
    final mine = widget.decor ? mineOf(c) : const <Map<String, dynamic>>[];
    if (ed == 'base' && (seal == 'none' || !widget.decor) && stickers.isEmpty && mine.isEmpty) {
      return widget.child;
    }
    final tilt = TiltScope.of(context);
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final v = (0.5 + tilt.dx * 0.35 + tilt.dy * 0.2).clamp(0.0, 1.0);
        // cache the card underneath so the moving sheen doesn't redraw it every frame
        Widget body = RepaintBoundary(child: widget.child);
        if ((ed == 'negative' || ed == 'poly') && c.type == 'ticket') {
          // tickets change shape and hold the live QR code, so they keep the live filter
          body = ColorFiltered(
            colorFilter: ColorFilter.matrix(ed == 'negative'
                ? const [-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]
                : _hue(v * 540)),
            child: body,
          );
        } else if (ed == 'negative' || ed == 'poly') {
          // Negative and Polychrome colour the whole card. Done as a live filter, the
          // phone re-renders the card off-screen on every tilt frame, which is what
          // made these cards stutter. Instead the card is drawn once as a picture and
          // the colour change is applied while painting that picture: same look.
          body = _Baked(
            signature: _sig,
            filter: ed == 'negative'
                ? const [-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]
                : _hue(v * 540),
            child: widget.child,
          );
        }
        final shift = (v * 2 - 1) + tilt.dx * 1.4;
        Widget? sheen;
        switch (ed) {
          case 'foil':
            // cold blue rings that swirl out from a point that follows the tilt
            sheen = CustomPaint(painter: _FoilRings(v, tilt));
            break;
          case 'holo':
            // a holographic film: pink and cyan bands through a fine grid
            sheen = CustomPaint(painter: _Holo(tilt));
            break;
          case 'poly':
            // the whole card turns through the rainbow, with a bright sheen and sparkles
            sheen = CustomPaint(painter: _PolySheen(tilt));
            break;
          case 'gold':
            sheen = DecoratedBox(
              decoration: BoxDecoration(
                backgroundBlendMode: BlendMode.softLight,
                borderRadius: (widget.corners ?? BorderRadius.circular(widget.radius)),
                border: Border.all(color: const Color(0xFFF2C14E), width: 3),
                gradient: LinearGradient(
                  begin: Alignment(-1.0 + shift, -1),
                  end: Alignment(1.0 + shift, 1),
                  colors: const [
                    Color(0x88B8860B),
                    Color(0xCCFFE7A3),
                    Color(0x88B8860B),
                  ],
                ),
              ),
            );
            break;
          case 'glitch':
            sheen = CustomPaint(painter: _Glitch(v));
            break;
        }
        return ClipRRect(
          borderRadius: (widget.corners ?? BorderRadius.circular(widget.radius)),
          child: Stack(fit: StackFit.passthrough, children: [
            body,
            if (sheen != null) Positioned.fill(child: IgnorePointer(child: sheen)),
            // stickers and the seal sit where you dragged them (fractions of the card)
            Positioned.fill(
              child: IgnorePointer(
                child: LayoutBuilder(builder: (context, box) {
                  final w = box.maxWidth, h = box.maxHeight;
                  Widget at(String key, Widget child) {
                    final f = placeOf(c, key) ?? defaultPlace(key);
                    return Positioned(left: f.dx * w - 20, top: f.dy * h - 20,
                        child: SizedBox(width: 40, height: 40, child: Center(child: withFx(child, fxOf(c, key), k: decorScale(h)))));
                  }
                  return Stack(children: [
                    for (var i = 0; i < stickers.length; i++)
                      at('s$i', PostageStamp(design: stampOf(stickers[i]), size: 34)),
                    for (var i = 0; i < mine.length; i++)
                      at('m$i', MySticker(data: mine[i], size: 34)),
                    if (widget.decor && seal != 'none')
                      at('seal', WaxSeal(color: sealColor(seal), emblem: c.s('sealEmblem', 'c'), size: 30)),
                  ]);
                }),
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// Foil: the card goes cool blue-silver, and one soft band of light slides
/// across it as you tilt. Three draws a frame, so it stays cheap and cool.
class _FoilRings extends CustomPainter {
  _FoilRings(this.t, this.tilt);
  final double t;
  final Offset tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final w = size.width, h = size.height;
    // Balatro-style foil: the card's colours go steel blue...
    canvas.drawRect(r, Paint()
      ..blendMode = BlendMode.color
      ..color = const Color(0x9A5B8CFF));
    canvas.drawRect(r, Paint()
      ..blendMode = BlendMode.screen
      ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h),
          const [Color(0x332D5BFF), Color(0x1A9CC4FF), Color(0x302D5BFF)]));
    // ...pressed with fine rings, like a record, that swing round as you tilt
    final ring = Offset(w * (0.15 - tilt.dx * 0.9), h * (1.15 - tilt.dy * 0.7));
    canvas.drawRect(r, Paint()
      ..blendMode = BlendMode.screen
      ..shader = ui.Gradient.radial(
        ring,
        11,
        const [Color(0x00BFDCFF), Color(0x38D6E8FF), Color(0x00BFDCFF)],
        const [0, 0.5, 1],
        TileMode.repeated,
      ));
    // fade the rings out away from where the light is
    final x = w * (0.5 - tilt.dx * 0.9 - tilt.dy * 0.3);
    final bw = w * 0.45;
    canvas.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = ui.Gradient.linear(
          Offset(x - bw, 0),
          Offset(x + bw, h * 0.35),
          const [Color(0x00CFE3FF), Color(0x44CFE3FF), Color(0x99F2F8FF), Color(0x44CFE3FF), Color(0x00CFE3FF)],
          const [0, 0.38, 0.5, 0.62, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _FoilRings old) => old.tilt != tilt;
}

/// Holographic: diagonal pink, cyan and violet bands that slide with the
/// tilt, seen through a fine grid like a holo sticker's film.
class _Holo extends CustomPainter {
  _Holo(this.tilt);
  final Offset tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final shift = tilt.dx * 0.9 + tilt.dy * 0.5;
    final band = size.width * 0.55;
    canvas.saveLayer(r, Paint()..blendMode = BlendMode.screen);
    canvas.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(shift * band, 0),
          Offset(shift * band + band, band * 0.6),
          const [Color(0x00FF4F7B), Color(0xA6FF4F7B), Color(0x8C5FE3FF), Color(0xA6A86BFF), Color(0x00FF4F7B)],
          const [0, 0.28, 0.5, 0.72, 1],
          TileMode.mirror,
        ),
    );
    // the film: cut a fine grid out of the colour
    final cut = Paint()
      ..blendMode = BlendMode.dstOut
      ..color = const Color(0x99000000)
      ..strokeWidth = 0.8;
    // the grid never changes: recorded once per card size, then replayed
    canvas.drawPicture(_gridOf(size, cut));
    canvas.restore();
    // one soft streak of light that follows the phone
    final c = Offset(size.width * (0.5 - tilt.dx * 0.6), size.height * (0.4 - tilt.dy * 0.6));
    canvas.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = ui.Gradient.radial(c, size.shortestSide * 0.7,
            const [Color(0x40FFFFFF), Color(0x00FFFFFF)]),
    );
  }

  @override
  bool shouldRepaint(covariant _Holo old) => old.tilt != tilt;
}

/// Polychrome's sheen: saturated rainbow bands over the hue-turned card,
/// and a few sparkles that blink as the light catches them.
class _PolySheen extends CustomPainter {
  _PolySheen(this.tilt);
  final Offset tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final band = size.width * 0.8;
    final shift = tilt.dx * 1.2 - tilt.dy * 0.6;
    canvas.drawRect(
      r,
      Paint()
        ..blendMode = BlendMode.overlay
        ..shader = ui.Gradient.linear(
          Offset(shift * band, band * 0.5),
          Offset(shift * band + band, 0),
          const [
            Color(0x99FF4040), Color(0x99FFD23F), Color(0x9944E07A),
            Color(0x9940C8FF), Color(0x998A5CFF), Color(0x99FF4FD8), Color(0x99FF4040),
          ],
          null,
          TileMode.repeated,
        ),
    );
    // sparkles: fixed spots, each lit at its own angle
    final rnd = math.Random(7);
    final star = Paint()..color = Colors.white;
    for (var i = 0; i < 14; i++) {
      final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      final phase = rnd.nextDouble() * math.pi * 2;
      final k = 1.5 + rnd.nextDouble() * 1.5; // drawn every time so spots never move
      final a = (math.sin(phase + tilt.dx * 6 + tilt.dy * 4) * 0.5 + 0.5);
      if (a < 0.55) continue;
      star.color = Colors.white.withValues(alpha: (a - 0.55) * 2);
      canvas.drawRect(Rect.fromCenter(center: p, width: k, height: k * 4), star);
      canvas.drawRect(Rect.fromCenter(center: p, width: k * 4, height: k), star);
    }
  }

  @override
  bool shouldRepaint(covariant _PolySheen old) => old.tilt != tilt;
}

class _HoloFacets extends CustomPainter {
  _HoloFacets(this.t, this.tilt);
  final double t;
  final Offset tilt;

  static const _cols = [
    Color(0xFFFF9EC4), Color(0xFFFFE39E), Color(0xFFA8FFD0), Color(0xFF9ED8FF), Color(0xFFD1A8FF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 3.2;
    final h = s * 0.866;
    final shift = t * 5 + tilt.dx * 3 + tilt.dy * 2;
    final p = Paint()..blendMode = BlendMode.softLight;
    var row = 0;
    for (var y = -h; y < size.height + h; y += h, row++) {
      var i = 0;
      for (var x = -s + (row.isOdd ? s / 2 : 0); x < size.width + s; x += s / 2, i++) {
        final up = (i + row).isEven;
        final path = Path();
        if (up) {
          path..moveTo(x, y + h)..lineTo(x + s / 2, y)..lineTo(x + s, y + h);
        } else {
          path..moveTo(x, y)..lineTo(x + s, y)..lineTo(x + s / 2, y + h);
        }
        path.close();
        final k = ((x + y) / s * 0.35 + shift + (up ? 0.5 : 0)) % _cols.length;
        final a = _cols[k.floor() % _cols.length], b = _cols[(k.floor() + 1) % _cols.length];
        p.color = Color.lerp(a, b, k - k.floor())!.withValues(alpha: 0.85);
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HoloFacets old) => old.t != t || old.tilt != tilt;
}

class _Glitch extends CustomPainter {
  _Glitch(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(_scanOf(size));
    final r = math.Random((t * 20).floor());
    for (var i = 0; i < 3; i++) {
      final y = r.nextDouble() * size.height;
      final h = 2 + r.nextDouble() * 6;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, h),
          Paint()..color = (i.isEven ? const Color(0x33FF2D55) : const Color(0x332DD4FF)));
    }
  }

  @override
  bool shouldRepaint(covariant _Glitch old) => (old.t * 20).floor() != (t * 20).floor();
}

/// A small pixel wax seal.
class SealBadge extends StatelessWidget {
  const SealBadge({super.key, required this.color, this.size = 26});
  final Color color;
  final double size;

  static const _art = [
    '...######...',
    '..########..',
    '.###aaaa###.',
    '###a####a###',
    '##a##aa##a##',
    '##a#aaaa#a##',
    '##a#aaaa#a##',
    '##a##aa##a##',
    '###a####a###',
    '.###aaaa###.',
    '..########..',
    '...######...',
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Color.lerp(color, Colors.black, 0.45)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: alpha(Colors.black, 0.35), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: PixelArt(_art, size: size, ink: color, accent: dark),
    );
  }
}


// ---------------------------------------------------------------------------
// Pictures recorded once and replayed: cheap to draw on every tilt frame
// ---------------------------------------------------------------------------

final _grids = <Size, ui.Picture>{};
ui.Picture _gridOf(Size size, Paint cut) {
  if (_grids.length > 8) _grids.clear();
  return _grids[size] ??= () {
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    // a fine film: small cells, so it reads as detail, not a chequerboard
    for (var x = 0.0; x < size.width; x += 2.4) {
      cv.drawLine(Offset(x, 0), Offset(x, size.height), cut);
    }
    for (var y = 0.0; y < size.height; y += 2.4) {
      cv.drawLine(Offset(0, y), Offset(size.width, y), cut);
    }
    return rec.endRecording();
  }();
}

final _scans = <Size, ui.Picture>{};
ui.Picture _scanOf(Size size) {
  if (_scans.length > 8) _scans.clear();
  return _scans[size] ??= () {
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    final line = Paint()..color = const Color(0x22000000);
    for (var y = 0.0; y < size.height; y += 3) {
      cv.drawRect(Rect.fromLTWH(0, y, size.width, 1), line);
    }
    return rec.endRecording();
  }();
}

/// Shows [child] live for a frame, takes a picture of it, then paints that picture
/// with a colour [filter]. Redraws the picture when [signature] or the size changes.
class _Baked extends StatefulWidget {
  const _Baked({required this.signature, required this.filter, required this.child});
  final String signature;
  final List<double> filter;
  final Widget child;

  @override
  State<_Baked> createState() => _BakedState();
}

class _BakedState extends State<_Baked> {
  final _key = GlobalKey();
  ui.Image? _img;
  Size? _size;
  String? _sig;
  bool _busy = false;

  @override
  void didUpdateWidget(covariant _Baked old) {
    super.didUpdateWidget(old);
    if (old.signature != widget.signature) _drop();
  }

  // An old picture can still be on screen for a frame after it's replaced, so
  // it's left to be freed on its own; disposing it here made a swatch, and
  // whatever was painted after it (its label), vanish.
  void _drop() => _img = null;

  void _capture(Size size, double dpr) {
    if (_busy) return;
    _busy = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final b = _key.currentContext?.findRenderObject();
        if (b is RenderRepaintBoundary && mounted) {
          final img = await b.toImage(pixelRatio: dpr);
          if (mounted) {
            setState(() {
              _drop();
              _img = img;
              _size = size;
              _sig = widget.signature;
            });
          }
        }
      } catch (_) {
        // keep showing it live if the picture can't be taken
      } finally {
        _busy = false;
      }
    });
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      // small previews (the edition picker, list tiles) are cheap to filter
      // live, and rebuild too often for a picture to be worth taking
      if (!size.isFinite || size.width < 180) {
        return ColorFiltered(colorFilter: ColorFilter.matrix(widget.filter), child: widget.child);
      }
      final ready = _img != null && _size == size && _sig == widget.signature;
      if (ready) {
        return CustomPaint(size: size, painter: _BakedPainter(_img!, widget.filter));
      }
      _capture(size, dpr);
      return ColorFiltered(
        colorFilter: ColorFilter.matrix(widget.filter),
        child: RepaintBoundary(key: _key, child: widget.child),
      );
    });
  }
}

class _BakedPainter extends CustomPainter {
  _BakedPainter(this.img, this.filter);
  final ui.Image img;
  final List<double> filter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.matrix(filter),
    );
  }

  @override
  bool shouldRepaint(covariant _BakedPainter old) => old.img != img || !_same(old.filter, filter);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

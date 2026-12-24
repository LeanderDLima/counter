import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as dui;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'pixel.dart';
import 'store.dart';
import 'editions.dart';
import 'faces.dart' show finishOf, textureOf, shineOf, lightOf, thicknessOf, CardSurface, subInk, nameInk;
import 'material.dart';
import 'perf.dart';
import 'slowloop.dart';
import 'theme.dart';
import 'types.dart';
import 'platform.dart';

// ---------------------------------------------------------------------------
// Barcodes
// ---------------------------------------------------------------------------

const formatNames = <String, String>{
  'code128': 'Code 128',
  'ean13': 'EAN-13',
  'ean8': 'EAN-8',
  'upca': 'UPC-A',
  'upce': 'UPC-E',
  'code39': 'Code 39',
  'code93': 'Code 93',
  'itf': 'ITF',
  'codabar': 'Codabar',
  'qr': 'QR code',
  'pdf417': 'PDF417',
  'aztec': 'Aztec',
  'datamatrix': 'Data Matrix',
};

bool isSquare(String f) => f == 'qr' || f == 'aztec' || f == 'datamatrix';

Barcode barcodeFor(String f) {
  switch (f) {
    case 'ean13':
      return Barcode.ean13();
    case 'ean8':
      return Barcode.ean8();
    case 'upca':
      return Barcode.upcA();
    case 'upce':
      return Barcode.upcE();
    case 'code39':
      return Barcode.code39();
    case 'code93':
      return Barcode.code93();
    case 'itf':
      return Barcode.itf();
    case 'codabar':
      return Barcode.codabar();
    case 'qr':
      return Barcode.qrCode();
    case 'pdf417':
      return Barcode.pdf417();
    case 'aztec':
      return Barcode.aztec();
    case 'datamatrix':
      return Barcode.dataMatrix();
    default:
      return Barcode.code128();
  }
}

/// A long number split into groups of four for reading out. Codes that
/// already have spaces or letters mixed in are left as they are.
String groupedCode(String code) {
  final t = code.trim();
  if (t.length < 8 || t.contains(' ') || !RegExp(r'^[0-9]+$').hasMatch(t)) return t;
  final b = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    if (i > 0 && i % 4 == 0) b.write(' ');
    b.write(t[i]);
  }
  return b.toString();
}

/// Always black on white: scanners need the contrast.
class BarcodeView extends StatefulWidget {
  const BarcodeView({
    super.key,
    required this.code,
    required this.format,
    this.height = 90,
    this.numberSize = 14,
    this.quiet = 16,
    this.hideNumber = false,
    this.rotate = false,
    this.ink = Colors.black,
    this.paper = Colors.white,
    this.onNumberTap,
  });

  /// Tap the number (when it isn't hidden): used for the big cashier number.
  final VoidCallback? onNumberTap;

  final String code;
  final String format;
  final double height;
  final double numberSize;
  final double quiet;
  final bool hideNumber;
  final bool rotate;
  final Color ink;
  final Color paper;

  @override
  State<BarcodeView> createState() => _BarcodeViewState();
}

/// The code drawn small with no number, like the barcode printed on the back
/// of a real loyalty card. Fills the box it's given.
class MiniCode extends StatelessWidget {
  const MiniCode({super.key, required this.code, required this.format, required this.ink, required this.paper});
  final String code;
  final String format;
  final Color ink;
  final Color paper;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(4)),
        child: BarcodeWidget(
          barcode: barcodeFor(format),
          data: code,
          drawText: false,
          color: ink,
          backgroundColor: paper,
          errorBuilder: (context, error) => const SizedBox.shrink(),
        ),
      );
}

class _BarcodeViewState extends State<BarcodeView> {
  bool _reveal = false;

  @override
  Widget build(BuildContext context) {
    if (widget.code.trim().isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Pal.panel,
            borderRadius: BorderRadius.circular(Round.box),
            border: Border.all(color: Pal.line)),
        child: Text('NO BARCODE · SHOW THE DETAILS BELOW',
            textAlign: TextAlign.center, style: pixel(10, color: Pal.muted)),
      );
    }
    final square = isSquare(widget.format);
    final rotate = widget.rotate && !square;
    Widget code = BarcodeWidget(
      barcode: barcodeFor(widget.format),
      data: widget.code,
      drawText: false,
      color: widget.ink,
      backgroundColor: widget.paper,
      errorBuilder: (context, error) => Center(
        child: Text(
          'This number does not fit ${formatNames[widget.format] ?? widget.format}. Edit the card and pick another format.',
          textAlign: TextAlign.center,
          style: ui(13, color: Colors.black),
        ),
      ),
    );
    final drawn = code;
    // a wider white border takes room from the code, never from the screen:
    // a QR shrinks to whatever width is left
    code = LayoutBuilder(builder: (context, box) {
      final room = box.maxWidth.isFinite ? box.maxWidth : 400.0;
      if (rotate) {
        return SizedBox(
          height: widget.height * 2.6,
          child: RotatedBox(quarterTurns: 1, child: drawn),
        );
      }
      final side = math.min(widget.height * 1.9, room);
      return SizedBox(
        height: square ? side : widget.height,
        width: square ? side : double.infinity,
        child: drawn,
      );
    });
    final hidden = widget.hideNumber && !_reveal;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          widget.quiet + 4, widget.quiet, widget.quiet + 4, math.max(12, widget.quiet * 0.6)),
      decoration: BoxDecoration(
          color: widget.paper, borderRadius: BorderRadius.circular(Round.box)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: code),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: widget.hideNumber && !_reveal
                ? () => setState(() => _reveal = true)
                : widget.onNumberTap ?? (widget.hideNumber ? () => setState(() => _reveal = false) : null),
            child: ImageFiltered(
              enabled: hidden,
              imageFilter: dui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              // in a clear typewriter face, in groups of four, so a cashier
              // can read it off and type it in
              child: Text(bigCodeNumber ? groupedCode(widget.code) : widget.code,
                  textAlign: TextAlign.center,
                  style: bigCodeNumber
                      ? mono(widget.numberSize * 1.7, color: widget.ink, spacing: 1.5, height: 1.0)
                      : pixel(widget.numberSize * 0.75, color: widget.ink, spacing: 2)),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small pieces
// ---------------------------------------------------------------------------

/// A colour tile with the card's icon: a picture you pixelated, an icon you
/// drew, or the type's pixel icon.
class CardChip extends StatelessWidget {
  const CardChip(
      {super.key,
      required this.type,
      required this.a,
      required this.b,
      this.size = 48,
      this.rows,
      this.pix,
      this.photo,
      this.photoPx = false});
  final String type;
  final Color a;
  final Color b;
  final double size;
  final List<String>? rows;
  final List<int>? pix;

  /// Your own cropped logo picture; [photoPx] draws it as crisp pixels.
  final Uint8List? photo;
  final bool photoPx;

  factory CardChip.of(CardItem c, {double size = 48}) => CardChip(
        type: c.type,
        a: c.main,
        b: c.second,
        size: size,
        rows: customIconOf(c),
        pix: pictureOf(c),
        photo: chipBytes(c),
        photoPx: c.n('chipPx') > 0,
      );

  @override
  Widget build(BuildContext context) {
    final picture = pix != null && pix!.length == 256;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [a, b]),
        border: Border.all(color: alpha(Colors.white, 0.25)),
      ),
      child: photo != null
          ? Image.memory(photo!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              // a small chip: decode it small (pixel art keeps its pixels)
              cacheWidth: photoPx ? null : (size * MediaQuery.of(context).devicePixelRatio * 1.5).round(),
              filterQuality: photoPx ? FilterQuality.none : FilterQuality.medium)
          : picture
          ? CustomPaint(size: Size.square(size), painter: PixPainter(pix!))
          : PixelArt(rows ?? typeOf(type).icon,
              size: size * 0.62, ink: onColor(a), accent: onColor(a)),
    );
  }
}

List<String>? customIconOf(CardItem c) {
  final v = c.data['icon'];
  if (v is List && v.length == 12 && v.every((e) => e is String && e.length == 12)) {
    return v.cast<String>();
  }
  return null;
}

/// The card's own logo picture (cropped square, smooth or pixelated),
/// decoded once and kept.
final _chipCache = <String, Uint8List>{};
Uint8List? chipBytes(CardItem c) {
  final b = c.s('chip');
  if (b.isEmpty) return null;
  final key = '${c.id}:${b.length}:${b.hashCode}';
  return _chipCache[key] ??= base64Decode(b);
}

/// Whether a card's face shows its logo: the Power user switch for every card,
/// and the per-card "Show the logo on this card" switch. Small icons in lists
/// and search always show, so you can still tell cards apart.
bool showsLogo(CardItem c) => faceLogoOn && c.data['hideLogo'] != true;

/// The card has its own icon: drawn, an old 16x16 picture, or a logo picture.
bool hasOwnIcon(CardItem c) => customIconOf(c) != null || pictureOf(c) != null || c.s('chip').isNotEmpty;

List<int>? pictureOf(CardItem c) {
  final v = c.data['pix'];
  if (v is List && v.length == 256) return v.map((e) => (e as num).toInt()).toList();
  return null;
}

/// Paints a 16x16 grid of colours (a pixelated picture).
class PixPainter extends CustomPainter {
  PixPainter(this.pix);
  final List<int> pix;

  @override
  void paint(Canvas canvas, Size size) {
    final n = math.sqrt(pix.length).round();
    if (n == 0) return;
    final cell = size.width / n;
    final p = Paint();
    for (var i = 0; i < n * n; i++) {
      p.color = Color(pix[i]);
      canvas.drawRect(
          Rect.fromLTWH((i % n) * cell, (i ~/ n) * cell, cell + 0.4, cell + 0.4), p);
    }
  }

  @override
  bool shouldRepaint(covariant PixPainter old) => old.pix != pix;
}

/// Shrinks a picture to 16x16 and snaps every colour to a small palette so
/// it looks like pixel art. All on the phone.
Future<List<int>?> pixelate(Uint8List bytes, {int size = 16, int levels = 5}) async {
  try {
    final codec = await dui.instantiateImageCodec(bytes, targetWidth: size, targetHeight: size);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: dui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final out = <int>[];
    for (var i = 0; i < size * size; i++) {
      int q(int v) => ((v / 255 * levels).round() * (255 / levels)).round().clamp(0, 255);
      final r = q(data.getUint8(i * 4));
      final g = q(data.getUint8(i * 4 + 1));
      final b = q(data.getUint8(i * 4 + 2));
      final a = data.getUint8(i * 4 + 3);
      out.add(a < 40 ? 0x00000000 : (0xFF000000 | (r << 16) | (g << 8) | b));
    }
    return out;
  } catch (_) {
    return null;
  }
}

/// Draw your own 12x12 icon: tap or drag to paint, tap a painted cell to erase.
class PixelEditor extends StatefulWidget {
  const PixelEditor({super.key, required this.rows, required this.onChanged, this.color = Pal.ink, this.size = 12});
  final int size;
  final List<String> rows;
  final ValueChanged<List<String>> onChanged;
  final Color color;

  @override
  State<PixelEditor> createState() => _PixelEditorState();
}

class _PixelEditorState extends State<PixelEditor> {
  late List<List<bool>> _g = _from(widget.rows, widget.size);
  bool _paint = true;

  static List<List<bool>> _from(List<String> rows, int n) => List.generate(
      n, (y) => List.generate(n, (x) => y < rows.length && x < rows[y].length && rows[y][x] != '.'));

  void _emit() => widget.onChanged([
        for (final r in _g) r.map((b) => b ? '#' : '.').join(),
      ]);

  void _at(Offset p, double w, {bool start = false}) {
    final n = widget.size;
    final cell = w / n;
    final x = (p.dx / cell).floor(), y = (p.dy / cell).floor();
    if (x < 0 || y < 0 || x > n - 1 || y > n - 1) return;
    if (start) _paint = !_g[y][x];
    if (_g[y][x] == _paint) return;
    setState(() => _g[y][x] = _paint);
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = math.min(box.maxWidth, 300.0);
      return Center(
        child: GestureDetector(
          onTapDown: (d) => _at(d.localPosition, w, start: true),
          onVerticalDragStart: (d) => _at(d.localPosition, w, start: true),
          onVerticalDragUpdate: (d) => _at(d.localPosition, w),
          onHorizontalDragStart: (d) => _at(d.localPosition, w, start: true),
          onHorizontalDragUpdate: (d) => _at(d.localPosition, w),
          child: CustomPaint(
            size: Size.square(w),
            painter: _EditorPainter(_g, widget.color),
          ),
        ),
      );
    });
  }
}

class _EditorPainter extends CustomPainter {
  _EditorPainter(this.g, this.color);
  final List<List<bool>> g;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = g.length;
    final cell = size.width / n;
    final on = Paint()..color = color;
    final off = Paint()..color = Pal.surface2;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        canvas.drawRect(
            Rect.fromLTWH(x * cell + 1, y * cell + 1, cell - 2, cell - 2), g[y][x] ? on : off);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EditorPainter old) => true;
}

/// A pixel progress track: icon nodes joined by segmented blocks. Nodes up to
/// [reached] are lit; [partial] fills the blocks towards the next node, and
/// the next node pulses.
class TrackNode {
  const TrackNode(this.icon, this.label);
  final List<String> icon;
  final String label;
}

class PixelTrack extends StatelessWidget {
  const PixelTrack(
      {super.key,
      required this.nodes,
      required this.reached,
      this.partial = 0,
      required this.color,
      this.motion = true});
  final List<TrackNode> nodes;
  final int reached;
  final double partial;
  final Color color;
  final bool motion;

  @override
  Widget build(BuildContext context) {
    const blocks = 5;
    final children = <Widget>[];
    for (var i = 0; i < nodes.length; i++) {
      final lit = i <= reached;
      final next = i == reached + 1;
      Widget node = Container(
        width: 42,
        height: 42,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: lit ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(Round.tag),
          border: Border.all(color: lit || next ? color : Pal.line, width: 2),
          boxShadow: lit ? [BoxShadow(color: alpha(color, 0.45), blurRadius: 12)] : null,
        ),
        child: PixelArt(nodes[i].icon,
            size: 26,
            ink: lit ? onColor(color) : (next ? color : Pal.faint),
            accent: lit ? onColor(color) : (next ? color : Pal.faint)),
      );
      if (next && motion) node = Pulse(child: node);
      children.add(Column(mainAxisSize: MainAxisSize.min, children: [
        node,
        const SizedBox(height: 6),
        SizedBox(
          width: 56,
          child: Text(nodes[i].label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: pixel(8, color: lit ? Colors.white : Pal.muted)),
        ),
      ]));
      if (i < nodes.length - 1) {
        final fill = i < reached ? blocks : (i == reached ? (partial.clamp(0.0, 1.0) * blocks).floor() : 0);
        children.add(Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 26),
            child: Row(
              children: List.generate(
                blocks,
                (b) => Expanded(
                  child: AnimatedContainer(
                    duration: Duration(milliseconds: 250 + b * 60),
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    color: b < fill ? color : Pal.line,
                  ),
                ),
              ),
            ),
          ),
        ));
      }
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: children);
  }
}

/// Gentle repeating pulse to say "this one's next".
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});
  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SlowLoopState {
  @override
  late final loop = SlowLoop(const Duration(milliseconds: 900), reverse: true);

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, child) =>
            Transform.scale(scale: 0.94 + 0.12 * Curves.easeInOut.transform(loop.value), child: child),
        child: widget.child,
      ),
    );
  }
}

/// Inverted pixel tag, like N-01 in a HUD.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = Pal.ink, this.fg});
  final String text;
  final Color color;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(Round.tag)),
      child: Text(text, style: pixel(9, color: fg ?? onColor(color))),
    );
  }
}

/// Rounded dark tile with an optional pixel header, from the design.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.border,
    this.color = Pal.surface,
  });
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final Color? border;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(Round.panel),
        border: Border.all(color: border ?? Pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(children: [
              Expanded(
                  child: Text(title!.toUpperCase(), style: pixel(10, color: Pal.muted))),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

/// The top of every tab: the same size, height and place on all five.
class TabTitle extends StatelessWidget {
  const TabTitle(this.title, {super.key, this.sub, this.actions = const []});
  final String title;
  final String? sub;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: ui(34, weight: FontWeight.w800, color: Colors.white, spacing: -1)),
          ),
          ...actions,
        ]),
      ),
      if (sub != null) Text(sub!, style: ui(15, color: Pal.muted)),
    ]);
  }
}

/// A pixel icon button for the top of a tab.
class TabAction extends StatelessWidget {
  const TabAction(this.art, this.tip, this.onTap, {super.key});
  final List<String> art;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      IconButton(tooltip: tip, onPressed: onTap, icon: PixelArt(art, size: 20, ink: Pal.ink));
}

/// Scales down a little while pressed, springs back.
class Pressable extends StatefulWidget {
  const Pressable(
      {super.key, required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              setState(() => _down = false);
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// A gradient that drifts slowly, Cashew style, with dither and pattern.
class LiveGradient extends StatefulWidget {
  const LiveGradient({
    super.key,
    required this.a,
    required this.b,
    this.pattern = 'none',
    this.dither = true,
    this.animate = true,
    this.child,
    this.borderRadius = 24,
  });
  final Color a;
  final Color b;
  final String pattern;
  final bool dither;
  final bool animate;
  final Widget? child;
  final double borderRadius;

  @override
  State<LiveGradient> createState() => _LiveGradientState();
}

class _LiveGradientState extends State<LiveGradient> with SlowLoopState {
  @override
  late final loop = SlowLoop(const Duration(seconds: 11), reverse: true);

  @override
  bool get loopWanted => widget.animate;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AnimatedBuilder(
        animation: loop,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(loop.value);
          return Stack(fit: StackFit.passthrough, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                    color: const Color(0xFF120F16),
                    gradient: cardGradient(widget.a, widget.b, t: t)),
              ),
            ),
            if (widget.pattern != 'none')
              Positioned.fill(child: PatternLayer(widget.pattern, shift: t)),
            if (widget.dither)
              const Positioned.fill(child: RepaintBoundary(child: Dither())),
            if (child != null) child,
          ]);
        },
        child: widget.child,
      ),
    );
  }
}

/// Big primary button: tall, rounded, one per screen.
class BigButton extends StatelessWidget {
  const BigButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.color = Colors.white,
      this.height = 60,
      this.arrow = false});
  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final double height;
  final bool arrow;

  @override
  Widget build(BuildContext context) {
    final fg = onColor(color);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: fg,
          disabledBackgroundColor: Pal.line,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.box)),
          padding: const EdgeInsets.symmetric(horizontal: 22),
        ),
        child: Row(
          mainAxisAlignment:
              arrow ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: ui(17, weight: FontWeight.w800, color: fg)),
              ),
            ),
            if (arrow) Icon(Icons.arrow_forward_rounded, color: fg),
          ],
        ),
      ),
    );
  }
}

/// Quiet secondary button.
class SoftButton extends StatelessWidget {
  const SoftButton(
      {super.key, required this.label, required this.onPressed, this.height = 50});
  final String label;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Pal.surface,
          foregroundColor: Pal.ink,
          side: const BorderSide(color: Pal.line),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.box)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(label, style: ui(14, weight: FontWeight.w600)),
      ),
    );
  }
}

void haptic(bool on) {
  if (on) buzz('tick');
}

// ---------------------------------------------------------------------------
// Colour wheel: drag for hue and saturation, slider for brightness, hex box
// ---------------------------------------------------------------------------

class ColorWheel extends StatefulWidget {
  const ColorWheel(
      {super.key,
      required this.value,
      required this.onChanged,
      this.size = 220,
      this.compact = false,
      this.retro = false});

  final Color value;
  final ValueChanged<Color> onChanged;
  final double size;
  final bool compact;

  /// Retro: VT323 labels for the onboarding.
  final bool retro;

  @override
  State<ColorWheel> createState() => _ColorWheelState();
}

class _ColorWheelState extends State<ColorWheel> {
  late HSLColor _hsl;
  final _hex = TextEditingController();
  final _focus = FocusNode();
  bool _badHex = false;

  @override
  void initState() {
    super.initState();
    _hsl = HSLColor.fromColor(widget.value);
    _hex.text = hexOf(widget.value);
  }

  @override
  void didUpdateWidget(covariant ColorWheel old) {
    super.didUpdateWidget(old);
    if (widget.value.toARGB32() != _hsl.toColor().toARGB32()) {
      _hsl = HSLColor.fromColor(widget.value);
      if (!_focus.hasFocus) _hex.text = hexOf(widget.value);
    }
  }

  @override
  void dispose() {
    _hex.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _emit(HSLColor h, {bool fromHex = false}) {
    setState(() {
      _hsl = h;
      _badHex = false;
      if (!fromHex) _hex.text = hexOf(h.toColor());
    });
    widget.onChanged(h.toColor());
  }

  void _pick(Offset p) {
    final r = widget.size / 2;
    final dx = p.dx - r, dy = p.dy - r;
    final deg = math.atan2(dy, dx) * 180 / math.pi;
    final hue = (deg + 90 + 360) % 360;
    final sat = (math.sqrt(dx * dx + dy * dy) / r).clamp(0.0, 1.0);
    _emit(_hsl.withHue(hue).withSaturation(sat));
  }

  TextStyle _label() =>
      widget.retro ? mono(20, color: Pal.muted) : pixel(10, color: Pal.muted);

  @override
  Widget build(BuildContext context) {
    final wheel = GestureDetector(
      onTapDown: (d) => _pick(d.localPosition),
      onVerticalDragStart: (d) => _pick(d.localPosition),
      onVerticalDragUpdate: (d) => _pick(d.localPosition),
      onHorizontalDragStart: (d) => _pick(d.localPosition),
      onHorizontalDragUpdate: (d) => _pick(d.localPosition),
      child: Semantics(
        label: 'Colour wheel',
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _WheelPainter(_hsl),
        ),
      ),
    );

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('BRIGHTNESS', style: _label()),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: _hsl.toColor(),
            inactiveTrackColor: Pal.line,
            thumbColor: Colors.white,
            overlayColor: alpha(Colors.white, 0.1),
            trackHeight: 8,
          ),
          child: Slider(
            value: _hsl.lightness.clamp(0.18, 0.82).toDouble(),
            min: 0.18,
            max: 0.82,
            onChanged: (v) => _emit(_hsl.withLightness(v)),
          ),
        ),
        const SizedBox(height: 4),
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: _hsl.toColor(),
                borderRadius: BorderRadius.circular(widget.retro ? 2 : 12),
                border: Border.all(color: alpha(Colors.white, 0.3))),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _hex,
              focusNode: _focus,
              maxLength: 7,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              style: widget.retro
                  ? mono(24, color: Colors.white)
                  : pixel(14, color: Colors.white, spacing: 1),
              decoration: InputDecoration(
                counterText: '',
                labelText: 'HEX',
                labelStyle: widget.retro ? mono(22, color: Pal.muted) : null,
                floatingLabelStyle: widget.retro ? mono(22, color: Pal.ink) : null,
                errorText: _badHex ? 'Use 6 digits, like #E5484D' : null,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              onChanged: (v) {
                final c = parseHex(v);
                if (c == null) {
                  setState(() => _badHex = v.replaceAll('#', '').length >= 6);
                  return;
                }
                _emit(HSLColor.fromColor(c), fromHex: true);
              },
            ),
          ),
        ]),
      ],
    );

    if (widget.compact) {
      return Row(
        children: [
          wheel,
          const SizedBox(width: 16),
          Expanded(child: controls),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Center(child: wheel), const SizedBox(height: 18), controls],
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.hsl);
  final HSLColor hsl;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final hues = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(rect);
    canvas.drawCircle(c, r, hues);
    final white = Paint()
      ..shader = const RadialGradient(
              colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)])
          .createShader(rect);
    canvas.drawCircle(c, r, white);
    final l = hsl.lightness;
    if (l < 0.5) {
      canvas.drawCircle(c, r,
          Paint()..color = alpha(Colors.black, ((0.5 - l) / 0.55).clamp(0.0, 1.0)));
    } else if (l > 0.5) {
      canvas.drawCircle(c, r,
          Paint()..color = alpha(Colors.white, ((l - 0.5) / 0.55).clamp(0.0, 1.0)));
    }
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = alpha(Colors.white, 0.85));
    final a = hsl.hue * math.pi / 180;
    final p = c + Offset(math.sin(a), -math.cos(a)) * (hsl.saturation * r);
    canvas.drawCircle(p, 16, Paint()..color = Colors.black);
    canvas.drawCircle(p, 14, Paint()..color = Colors.white);
    canvas.drawCircle(p, 11, Paint()..color = hsl.toColor());
  }

  @override
  bool shouldRepaint(covariant _WheelPainter old) => old.hsl != hsl;
}

// ---------------------------------------------------------------------------
// Pixel signature
// ---------------------------------------------------------------------------

const sigCols = 32;
const sigRows = 12;

class SignaturePainter extends CustomPainter {
  SignaturePainter(this.cells,
      {this.color = const Color(0xFF141218), this.style = 'pixel'});
  final Set<int> cells;
  final Color color;

  /// pixel | dots | neon
  final String style;

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / sigCols, ch = size.height / sigRows;
    final p = Paint()..color = color;
    if (style == 'neon') {
      final glow = Paint()
        ..color = alpha(color, 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      for (final i in cells) {
        final x = i % sigCols, y = i ~/ sigCols;
        canvas.drawRect(Rect.fromLTWH(x * cw - 1, y * ch - 1, cw + 2, ch + 2), glow);
      }
    }
    for (final i in cells) {
      final x = i % sigCols, y = i ~/ sigCols;
      if (style == 'dots') {
        canvas.drawCircle(Offset(x * cw + cw / 2, y * ch + ch / 2), math.min(cw, ch) * 0.38, p);
      } else {
        canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.5, ch + 0.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SignaturePainter old) => true;
}

class SignaturePad extends StatefulWidget {
  const SignaturePad(
      {super.key,
      required this.cells,
      required this.onChanged,
      this.ink = const Color(0xFF141218),
      this.paper = Pal.ink,
      this.hint = 'SIGN HERE',
      this.brush = 1,
      this.style = 'pixel',
      this.onStrokeStart});
  final Set<int> cells;
  final ValueChanged<Set<int>> onChanged;
  final Color ink;
  final Color paper;
  final String hint;

  /// 1, 2 or 3 cells wide
  final int brush;
  final String style;

  /// Called before each new stroke, for undo.
  final VoidCallback? onStrokeStart;

  @override
  State<SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<SignaturePad> {
  Offset? _last;

  void _paintAt(Offset p, Size size) {
    final cw = size.width / sigCols, ch = size.height / sigRows;
    final cur = Offset(p.dx / cw, p.dy / ch);
    final from = _last ?? cur;
    final cells = Set<int>.of(widget.cells);
    final steps = math.max(1, (cur - from).distance.ceil() * 2);
    for (var i = 0; i <= steps; i++) {
      final q = Offset.lerp(from, cur, i / steps)!;
      final x0 = q.dx.floor(), y0 = q.dy.floor();
      final r = widget.brush - 1;
      for (var dy = 0; dy <= r; dy++) {
        for (var dx = 0; dx <= r; dx++) {
          if (widget.brush == 3 && dx != 1 && dy != 1) continue; // plus shape
          final x = x0 + dx - (r ~/ 2), y = y0 + dy - (r ~/ 2);
          if (x >= 0 && x < sigCols && y >= 0 && y < sigRows) {
            cells.add(y * sigCols + x);
          }
        }
      }
    }
    _last = cur;
    widget.onChanged(cells);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final size = Size(w, w * sigRows / sigCols);
      return GestureDetector(
        onTapDown: (d) {
          widget.onStrokeStart?.call();
          _last = null;
          _paintAt(d.localPosition, size);
          _last = null;
        },
        onVerticalDragStart: (d) {
          _last = null;
          _paintAt(d.localPosition, size);
        },
        onVerticalDragUpdate: (d) => _paintAt(d.localPosition, size),
        onVerticalDragEnd: (_) => _last = null,
        onHorizontalDragStart: (d) {
          _last = null;
          _paintAt(d.localPosition, size);
        },
        onHorizontalDragUpdate: (d) => _paintAt(d.localPosition, size),
        onHorizontalDragEnd: (_) => _last = null,
        child: Container(
          width: size.width,
          height: size.height,
          decoration: BoxDecoration(
              color: widget.paper, borderRadius: BorderRadius.circular(4)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            if (widget.cells.isEmpty)
              Center(child: Text(widget.hint, style: mono(24, color: Pal.muted))),
            CustomPaint(
                size: size,
                painter: SignaturePainter(widget.cells,
                    color: widget.ink, style: widget.style)),
          ]),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// The member card: retro (onboarding) and modern (the rest of the app)
// ---------------------------------------------------------------------------

class MemberProfile {
  const MemberProfile({
    required this.color,
    required this.name,
    required this.signature,
    required this.since,
    this.dob,
    this.city = '',
    this.avatar = 0,
    this.pattern = 'dots',
    this.sigColor = 0,
    this.sigStyle = 'pixel',
    this.edition = 'foil',
    this.cards = 0,
    this.shows = 0,
    this.glow = true,
    this.look,
    this.store,
    this.holder = 'classic',
    this.numberStyle = 'classic',
    this.tag = '',
    this.stats = const ['cards', 'shown', 'milestones', 'since'],
    this.milestones = 0,
    this.milestonesTotal = 0,
  });

  /// The card's own looks (finish, texture, picture…); null keeps the classic face.
  final CardItem? look;
  final Store? store;

  /// How your name is set: classic, embossed capitals, or your signature.
  final String holder;

  /// classic "No. 000 001", or your own [tag].
  final String numberStyle;
  final String tag;

  /// What the stats strip shows: cards, shown, milestones, since.
  final List<String> stats;
  final int milestones;
  final int milestonesTotal;
  final String edition;
  final int cards;
  final int shows;
  final bool glow;
  final int sigColor;
  final String sigStyle;
  final Color color;
  final String name;
  final Set<int> signature;
  final DateTime since;
  final DateTime? dob;
  final String city;
  final int avatar;
  final String pattern;
}

class MemberCard extends StatefulWidget {
  const MemberCard(
      {super.key, required this.p, this.retro = false, this.animate = true, this.held = false});
  final MemberProfile p;
  final bool retro;
  final bool animate;

  /// Inside a TiltCard, which does the turning, the light and the shadow, so
  /// the card doesn't carry a second highlight or lag behind it.
  final bool held;

  @override
  State<MemberCard> createState() => _MemberCardState();
}

class _MemberCardState extends State<MemberCard> {
  Offset _tilt = Offset.zero;
  Offset _shine = const Offset(0.3, 0.2);

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final h = w / 1.586;
      void move(Offset o) => setState(() {
            final x = (o.dx / w).clamp(0.0, 1.0), y = (o.dy / h).clamp(0.0, 1.0);
            _tilt = Offset((0.5 - y) * 0.25, (x - 0.5) * 0.32);
            _shine = Offset(x, y);
          });
      void reset() => setState(() {
            _tilt = Offset.zero;
            _shine = const Offset(0.3, 0.2);
          });
      if (widget.held) {
        return SizedBox(width: w, height: h, child: widget.retro ? _retro(p, w, h) : _modern(p, w, h));
      }
      return GestureDetector(
        onPanUpdate: (d) => move(d.localPosition),
        onPanEnd: (_) => reset(),
        onPanCancel: reset,
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _tilt),
          duration: const Duration(milliseconds: 220),
          builder: (context, t, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(t.dx)
              ..rotateY(t.dy),
            child: child,
          ),
          child: SizedBox(
            width: w,
            height: h,
            child: widget.retro ? _retro(p, w, h) : _modern(p, w, h),
          ),
        ),
      );
    });
  }

  String _born(DateTime? d) =>
      d == null ? '' : 'BORN ${two(d.day)} ${monthsShort[d.month - 1]}';

  Widget _retro(MemberProfile p, double w, double h) {
    final c = p.color;
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(color: c, width: 2),
      ),
      padding: const EdgeInsets.all(12),
      child: Stack(children: [
        const Positioned.fill(child: Scanlines(opacity: 0.35)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                  color: c,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  child: Text('M-01', style: mono(20, color: Colors.black))),
              const SizedBox(width: 8),
              Text('MEMBER CARD', style: mono(22, color: c)),
              const Spacer(),
              Text('0 BYTES UP', style: mono(18, color: c)),
            ]),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                width: w * 0.2,
                height: w * 0.2,
                decoration: BoxDecoration(border: Border.all(color: c)),
                padding: const EdgeInsets.all(4),
                child: PixelArt(avatars[p.avatar % avatars.length],
                    size: w * 0.2, ink: c, accent: c),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        (p.name.trim().isEmpty ? 'YOUR NAME' : p.name.trim())
                            .toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(32, color: c)),
                    Text(
                        [
                          if (p.dob != null) _born(p.dob),
                          if (p.city.trim().isNotEmpty) p.city.trim().toUpperCase(),
                        ].join(' · '),
                        style: mono(20, color: c)),
                    Text(
                        'NO.000001 · SINCE ${monthsShort[p.since.month - 1]} ${p.since.year}',
                        style: mono(18, color: alpha(c, 0.8))),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 6),
            Container(
              height: h * 0.2,
              width: double.infinity,
              decoration: BoxDecoration(border: Border.all(color: alpha(c, 0.6))),
              // same shape as the pad you signed on, so it isn't stretched or squashed
              child: Center(
                child: AspectRatio(
                  aspectRatio: sigCols / sigRows,
                  child: CustomPaint(
                      painter: SignaturePainter(p.signature, color: p.sigColor != 0 ? Color(p.sigColor) : c, style: p.sigStyle)),
                ),
              ),
            ),
          ],
        ),
      ]),
    );
  }

  Widget _modern(MemberProfile p, double w, double h) {
    final look = p.look;
    final b = partnerOf(p.color);
    final fg = look != null ? subInk(look) : onColor(p.color);
    final nameFg = look != null ? nameInk(look) : fg;
    final name = p.name.trim().isEmpty ? 'Your name' : p.name.trim();
    final sigInk = p.sigColor != 0 ? Color(p.sigColor) : fg;
    final sigOnly = p.holder == 'signature' && p.signature.isNotEmpty;

    Widget signature(double width) {
      final size = Size(width, width * sigRows / sigCols);
      return Stack(children: [
        if (p.glow)
          ImageFiltered(
            imageFilter: dui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
            child: CustomPaint(size: size, painter: SignaturePainter(p.signature, color: alpha(sigInk, 0.9), style: p.sigStyle)),
          ),
        CustomPaint(size: size, painter: SignaturePainter(p.signature, color: sigInk, style: p.sigStyle)),
      ]);
    }

    Widget holder() {
      if (sigOnly) return signature(w * 0.46);
      if (p.holder == 'emboss') {
        // raised capitals, like a pressed plastic card
        final t = name.toUpperCase();
        return Stack(children: [
          Transform.translate(
              offset: const Offset(1, 1),
              child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(30, color: alpha(Colors.black, 0.45), height: 1))),
          Transform.translate(
              offset: const Offset(-0.8, -0.8),
              child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(30, color: alpha(Colors.white, 0.55), height: 1))),
          Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(30, color: nameFg, height: 1)),
        ]);
      }
      return Text(name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ui(24, weight: FontWeight.w800, color: nameFg, spacing: -0.6));
    }

    final stats = <Widget>[
      for (final k in p.stats)
        if (k == 'cards')
          _stat('${p.cards}', 'CARDS', fg)
        else if (k == 'shown')
          _stat('${p.shows}', 'SHOWN', fg)
        else if (k == 'milestones' && p.milestonesTotal > 0)
          _stat('${p.milestones}/${p.milestonesTotal}', 'MILESTONES', fg),
    ];
    final number = p.numberStyle == 'tag' && p.tag.trim().isNotEmpty ? p.tag.trim().toUpperCase() : 'NO. 000 001';

    final content = Stack(children: [
      if (!widget.held && look == null)
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(_shine.dx * 2 - 1, _shine.dy * 2 - 1),
                radius: 0.8,
                colors: [alpha(Colors.white, 0.35), alpha(Colors.white, 0)],
              ),
            ),
          ),
        ),
      Padding(
        padding: w < 330 ? const EdgeInsets.fromLTRB(16, 12, 16, 10) : const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text('COUNTER', style: pixel(15, color: fg)),
              const Spacer(),
              Tag('MEMBER', color: alpha(Colors.black, 0.35), fg: Colors.white),
            ]),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                width: w * 0.17,
                height: w * 0.17,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: alpha(Colors.white, 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: alpha(Colors.white, 0.3)),
                ),
                child: PixelArt(avatars[p.avatar % avatars.length], size: w * 0.17, ink: fg, accent: fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    holder(),
                    const SizedBox(height: 2),
                    Text(
                        [
                          if (sigOnly) name.toUpperCase(),
                          if (p.dob != null) _born(p.dob),
                          if (p.city.trim().isNotEmpty) p.city.trim().toUpperCase(),
                          if (p.stats.contains('since')) 'SINCE ${monthsShort[p.since.month - 1]} ${p.since.year}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pixel(8, color: fg)),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (!sigOnly) signature(w * 0.4),
              const SizedBox(width: 8),
              // shrinks to fit a narrow card instead of running off it
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomRight,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (stats.isNotEmpty)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      stats[i],
                    ],
                  ]),
                const SizedBox(height: 4),
                Text('$number · 0 BYTES UPLOADED', style: pixel(6, color: alpha(fg, 0.8))),
                  ]),
                ),
              ),
            ]),
          ],
        ),
      ),
    ]);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: alpha(Colors.white, 0.35)),
        boxShadow: widget.held
            ? null
            : [BoxShadow(color: alpha(p.color, 0.35), blurRadius: 50, offset: const Offset(0, 24))],
      ),
      child: look != null && p.store != null
          // your own looks: the same surface every card uses
          ? CardSurface(card: look, store: p.store!, radius: 21, animate: widget.animate, child: content)
          : EditionLayer(
              radius: 21,
              card: CardItem(
                id: 'me',
                type: 'member',
                name: p.name,
                code: '',
                format: 'qr',
                color: p.color.toARGB32(),
                note: '',
                data: {'edition': p.edition},
                created: 0,
              ),
              child: LiveGradient(
                a: p.color,
                b: b,
                pattern: p.pattern,
                animate: widget.animate,
                borderRadius: 21,
                child: content,
              ),
            ),
    );
  }

  Widget _stat(String v, String l, Color fg) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(v, style: mono(26, color: fg, height: 0.9)),
        Text(l, style: pixel(6, color: alpha(fg, 0.8))),
      ]);
}


// ---------------------------------------------------------------------------
// Barcode colours that scanners can still read
// ---------------------------------------------------------------------------

double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Moves [ink] away from [paper] (darker on light paper, lighter on dark
/// paper) until it reaches at least 7:1, or as close as it can get.
Color safeInk(Color ink, Color paper, {double target = 7}) {
  var h = HSLColor.fromColor(ink);
  final darken = paper.computeLuminance() > 0.18;
  var guard = 0;
  while (contrastRatio(h.toColor(), paper) < target && guard < 40) {
    final l = darken ? h.lightness - 0.03 : h.lightness + 0.03;
    h = h.withLightness(l.clamp(0.0, 1.0));
    guard++;
  }
  return h.toColor();
}

/// Contrast between code and background, as a pixel meter from 1:1 to 21:1
/// with the scanner thresholds marked.
class ContrastMeter extends StatelessWidget {
  const ContrastMeter({super.key, required this.ink, required this.paper});
  final Color ink;
  final Color paper;

  @override
  Widget build(BuildContext context) {
    final r = contrastRatio(ink, paper);
    final inverted = ink.computeLuminance() > paper.computeLuminance();
    final Color col;
    final String verdict;
    if (r < 3) {
      col = Pal.warn;
      verdict = "WON'T SCAN";
    } else if (r < 7) {
      col = const Color(0xFFF2A33A);
      verdict = 'RISKY ON OLD SCANNERS';
    } else {
      col = Pal.good;
      verdict = 'SCANNER SAFE';
    }
    const segs = 21;
    final lit = r.round().clamp(1, segs);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(r.toStringAsFixed(1), style: mono(48, color: col)),
        Text(' : 1', style: mono(28, color: Pal.muted)),
        const Spacer(),
        Text(verdict, style: pixel(9, color: col)),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 1; i <= segs; i++)
          Expanded(
            child: Container(
              height: 14,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: i <= lit ? col : Pal.line,
                border: (i == 3 || i == 7)
                    ? const Border(left: BorderSide(color: Colors.white, width: 2))
                    : null,
              ),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        Text('1', style: pixel(8, color: Pal.faint)),
        const Spacer(),
        Text('3 MIN · 7 SAFE', style: pixel(8, color: Pal.faint)),
        const Spacer(),
        Text('21', style: pixel(8, color: Pal.faint)),
      ]),
      if (inverted) ...[
        const SizedBox(height: 6),
        Text('LIGHT CODE ON DARK: SOME SCANNERS CAN\'T READ INVERTED CODES',
            style: pixel(8, color: const Color(0xFFF2A33A))),
      ],
    ]);
  }
}

const codePapers = <int>[0xFFFFFFFF, 0xFFFBF3E4];

Color codeInkOf(CardItem c) {
  final paper = codePaperOf(c);
  final v = c.data['codeInk'];
  final guard = c.data['codeGuard'] != false;
  if (v is int) return guard ? safeInk(Color(v), paper) : Color(v);
  return guard ? safeInk(Colors.black, paper) : Colors.black;
}

Color codePaperOf(CardItem c) {
  final v = c.data['codePaper'];
  return v is int ? Color(v) : Colors.white;
}

// ---------------------------------------------------------------------------
// Tilt with the phone (accelerometer), with a moving shine
// ---------------------------------------------------------------------------

class TiltCard extends StatefulWidget {
  const TiltCard(
      {super.key,
      required this.child,
      this.enabled = true,
      this.radius = 24,
      this.edge,
      this.depth = 8,
      this.clipper,
      this.card,
      this.finish,
      this.texture,
      this.shine,
      this.drag = false});

  /// The card being held: its finish, texture and shine decide how light
  /// moves over it. Or give them directly.
  final CardItem? card;
  final String? finish;
  final String? texture;
  final double? shine;

  /// Also follow your finger (the member card in Settings).
  final bool drag;

  /// The card's real outline when it isn't a plain rounded rectangle (a
  /// ticket with punched holes), so the thick edge and shine follow it.
  final CustomClipper<Path>? clipper;
  final Widget child;
  final bool enabled;
  final double radius;

  /// Colour of the card's side, so it reads as a thick card when tilted.
  final Color? edge;
  final double depth;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // where the sensor says the card should be; a ticker glides _x/_y there
  // every frame while it moves, then stops so a still phone costs nothing
  double _tx = 0, _ty = 0;
  double _fx = 0, _fy = 0; // the sensor, smoothed
  Duration _last = Duration.zero;
  late final Ticker _glide = createTicker(_frame);

  void _frame(Duration t) {
    final dt = _last == Duration.zero ? 0.016 : (t - _last).inMicroseconds / 1e6;
    _last = t;
    final k = 1 - math.exp(-dt * 16); // quick but soft: most of the way in ~0.1s
    final nx = _x + (_tx - _x) * k, ny = _y + (_ty - _y) * k;
    final settled = (_tx - nx).abs() < 0.002 && (_ty - ny).abs() < 0.002;
    if (mounted) {
      setState(() {
        _x = settled ? _tx : nx;
        _y = settled ? _ty : ny;
      });
    }
    if (settled) {
      _glide.stop();
      _last = Duration.zero;
    }
  }

  StreamSubscription<AccelerometerEvent>? _sub;
  bool _dragging = false;
  double _x = 0, _y = 0; // smoothed

  // your finger turns it through the same glide as the sensor, so it's one motion
  void _dragTo(Offset local) {
    final size = context.size;
    if (size == null || size.isEmpty) return;
    _dragging = true;
    _tx = ((local.dx / size.width - 0.5) * 1.5).clamp(-1.0, 1.0);
    _ty = ((0.5 - local.dy / size.height) * 1.5).clamp(-1.0, 1.0);
    Perf.touch();
    if (!_glide.isActive) _glide.start();
  }

  void _dragEnd() {
    _dragging = false;
    _tx = _ty = 0;
    _bx = _by = null; // the sensor picks up from however you hold it now
    if (!_glide.isActive) _glide.start();
  }
  double? _bx, _by; // baseline, how you were holding it when it opened

  bool _onTop = true; // this card's screen is the one you're looking at
  AppLifecycleState _life = AppLifecycleState.resumed;
  ValueListenable<bool>? _tabOn; // false while this card sits in a tab you're not on
  void _tabChanged() => _restart();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // full screen, Edit or a sheet on top of the card: stop the sensor
    final top = ModalRoute.of(context)?.isCurrent ?? true;
    if (top != _onTop) {
      _onTop = top;
      _restart();
    }
    // e.g. the member card in Settings while you're on Cards: no sensor
    final n = TickerMode.getNotifier(context);
    if (!identical(n, _tabOn)) {
      _tabOn?.removeListener(_tabChanged);
      _tabOn = n..addListener(_tabChanged);
      _restart();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // screen off or another app: stop the sensor
    _life = state;
    _restart();
  }

  @override
  void didUpdateWidget(covariant TiltCard old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) _restart();
    final a = old.card, b = widget.card;
    if (a != null && b != null && thicknessOf(a) != thicknessOf(b)) _showSide();
  }

  /// You picked another thickness: tip the card for a moment so its side
  /// shows, then hand it back to the sensor.
  Timer? _peek;
  void _showSide() {
    if (!widget.enabled) return;
    _peek?.cancel();
    _dragging = true;
    _tx = 0.35;
    _ty = 0.8;
    Perf.touch();
    if (!_glide.isActive) _glide.start();
    _peek = Timer(const Duration(milliseconds: 900), () {
      if (mounted) _dragEnd();
    });
  }

  void _restart() {
    _sub?.cancel();
    _sub = null;
    _bx = _by = null; // re-centre on however you're holding it now
    _listen();
  }

  void _listen() {
    if (!widget.enabled || !_onTop || _life != AppLifecycleState.resumed || _sub != null) return;
    if (!(_tabOn?.value ?? true)) return;
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen((e) {
        _bx ??= e.x;
        _by ??= e.y;
        // a little more gain, so small turns of the wrist show
        final rx = ((e.x - _bx!) / 9.8 * 1.35).clamp(-1.0, 1.0);
        final ry = ((e.y - _by!) / 9.8 * 1.35).clamp(-1.0, 1.0);
        if ((rx - _x).abs() > 0.08 || (ry - _y).abs() > 0.08) Perf.touch();
        if (Perf.saverStill || _dragging) return;
        // 1. a light low-pass: sensor noise averages out
        _fx += (rx - _fx) * 0.25;
        _fy += (ry - _fy) * 0.25;
        // 2. a soft threshold of about 1 degree: the card follows the gap
        // between where the phone is and where the card is, but a tiny gap
        // moves it only a tiny fraction, rising smoothly to full speed by a
        // couple of degrees. Nothing is thrown away: a slow drift keeps
        // widening the gap until it carries the card, so there's no wall to
        // feel, just hand shake that never shows.
        final soft = Perf.idle.value ? 0.045 : 0.024; // ~1 deg (2 when idle)
        double follow(double d) => d * (d * d) / (d * d + soft * soft);
        final sx = follow(_fx - _tx), sy = follow(_fy - _ty);
        if (sx.abs() > 0.0004 || sy.abs() > 0.0004) {
          _tx += sx;
          _ty += sy;
          // under about a third of a pixel nobody can see it move: let it add
          // up first, or a hand's tiny shake keeps the whole screen redrawing
          if (!_glide.isActive && ((_tx - _x).abs() > 0.004 || (_ty - _y).abs() > 0.004)) _glide.start();
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  @override
  void dispose() {
    _peek?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _tabOn?.removeListener(_tabChanged);
    _sub?.cancel();
    _glide.dispose();
    super.dispose();
  }

  /// Cut to the card's outline: punched holes stay holes.
  Widget _shape(Widget child) => widget.clipper != null
      ? ClipPath(clipper: widget.clipper, child: child)
      : ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: child);

  @override
  Widget build(BuildContext context) {
    final edge = widget.edge;
    final c = widget.card;
    // the card's own thickness (thin, standard, thick) scales its edge
    final d = widget.depth * (c == null ? 1.0 : thicknessOf(c));
    final finish = widget.finish ?? (c == null ? 'gradient' : finishOf(c));
    final texture = widget.texture ?? (c == null ? 'none' : textureOf(c));
    final shine = widget.shine ?? (c == null ? 1.0 : shineOf(c));
    final light = c == null ? 'studio' : lightOf(c);
    final tint = c == null ? (widget.edge ?? const Color(0xFF7AA2F7)) : c.second;
    // the side of the card: one smooth solid edge, drawn in one go
    Widget side() => Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: EdgePainter(
                  x: widget.enabled ? _x : 0,
                  y: widget.enabled ? _y : 0,
                  depth: d,
                  color: edge!,
                  radius: widget.radius,
                  clipper: widget.clipper),
            ),
          ),
        );
    if (!widget.enabled) {
      if (edge == null) return widget.child;
      return Stack(clipBehavior: Clip.none, children: [side(), widget.child]);
    }
    Widget card = Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateX(_y * 0.5)
        ..rotateY(_x * 0.45),
      child: Stack(clipBehavior: Clip.none, children: [
        if (edge != null) side(),
        // the card itself is drawn once and reused while it tilts; only the
        // light and effects that follow the tilt (foil, holo) redraw, in the
        // same frame, so it moves as one object
        TiltScope(x: _x, y: _y, child: RepaintBoundary(child: widget.child)),
        Positioned.fill(
          child: IgnorePointer(
            child: _shape(CustomPaint(
              painter: SpecPainter(
                  x: _x, y: _y, finish: finish, shine: shine, texture: texture, light: light, tint: tint),
            )),
          ),
        ),
      ]),
    );
    if (widget.drag) {
      card = GestureDetector(
        onPanStart: (e) => _dragTo(e.localPosition),
        onPanUpdate: (e) => _dragTo(e.localPosition),
        onPanEnd: (_) => _dragEnd(),
        onPanCancel: _dragEnd,
        child: card,
      );
    }
    return card;
  }
}

/// A ticket outline with real punched holes: two half-circle notches cut out
/// of the sides at [notchY], so the background shows through.
class TicketClipper extends CustomClipper<Path> {
  const TicketClipper({required this.notchY, this.radius = 26, this.notch = 11});
  final double notchY;
  final double radius;
  final double notch;

  @override
  Path getClip(Size size) {
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, notchY), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(size.width, notchY), radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  bool shouldReclip(covariant TicketClipper old) =>
      old.notchY != notchY || old.radius != radius || old.notch != notch;
}


/// A card (in the wallet, or a ticket stub) drawn once into a picture and then just moved around, so
/// scrolling costs almost nothing however detailed the cards are. Opening a
/// card shows the live one. The picture is taken again shortly after it
/// appears (so pictures and logos that load a moment later are in it) and
/// whenever the card changes (its key changes).
class StillPicture extends StatefulWidget {
  const StillPicture({super.key, required this.child});
  final Widget child;

  @override
  State<StillPicture> createState() => _StillPictureState();
}

class _StillPictureState extends State<StillPicture> {
  final _snap = SnapshotController(allowSnapshotting: true);
  final _timers = <Timer>[];

  @override
  void initState() {
    super.initState();
    for (final ms in const [400, 1500]) {
      _timers.add(Timer(Duration(milliseconds: ms), () {
        if (mounted) _snap.clear();
      }));
    }
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _snap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
        controller: _snap,
        mode: SnapshotMode.permissive,
        autoresize: true,
        child: widget.child,
      );
}

/// Changes whenever anything about the card changes, for keying a [StillPicture].
int cardSig(CardItem c) => jsonEncode(c.toJson()).hashCode;

/// Which ticket of its year this is, counting every ticket you've had that
/// year in date order: "No. 2 OF 2026".
(int, int)? ticketNumberOf(Store store, CardItem c) {
  final w = c.date('when');
  if (w == null) return null;
  final year = [
    for (final t in store.all)
      if (t.type == 'ticket' && t.date('when') != null && t.date('when')!.year == w.year) t
  ]..sort((a, b) => a.date('when')!.compareTo(b.date('when')!));
  final i = year.indexWhere((t) => t.id == c.id);
  return i < 0 ? null : (i + 1, w.year);
}

/// The fine print on a ticket: its number of the year, how many it admits,
/// where in the building, how many times you looked at it.
String ticketFinePrint(Store store, CardItem c, {bool opened = true}) {
  final no = ticketNumberOf(store, c);
  final admit = c.n('admit').toInt();
  return [
    if (no != null) 'Nº ${no.$1} OF ${no.$2}',
    if (admit > 0) 'ADMIT $admit',
    if (c.s('screen').isNotEmpty) c.s('screen').toUpperCase(),
    if (opened && c.uses > 0) 'OPENED ${c.uses}×',
  ].join(' · ');
}

/// A line written once "in pen" on a ticket: drawn on the pixel pad or typed.
/// Drawn cells are kept in 'memoryDraw', typed words in 'memory'.
Set<int> memoryDrawOf(CardItem c) {
  final l = c.data['memoryDraw'];
  return l is List ? l.whereType<num>().map((e) => e.toInt()).toSet() : <int>{};
}

bool hasMemory(CardItem c) => c.s('memory').isNotEmpty || memoryDrawOf(c).isNotEmpty;


// ---------------------------------------------------------------------------
// COUNTER's terminal voice: short lines that start with > in the VT323 font,
// for things that went wrong, things that worked, and work in progress.
// ---------------------------------------------------------------------------

/// A one-off message in the terminal voice ("> COPIED. PASTE AWAY."), with an
/// Undo when there's something to take back. The only way COUNTER says things.
void say(BuildContext context, String line,
    {VoidCallback? undo, Duration length = const Duration(seconds: 4)}) {
  if (!context.mounted) return;
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    duration: length,
    persist: false, // goes away by itself, even with Undo on it
    content: Text(line),
    action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo),
  ));
}

/// "> READING BARCODE…" with a blinking cursor while [work] runs.
Future<T> working<T>(BuildContext context, String line, Future<T> Function() work) async {
  ScaffoldMessengerState? m;
  if (context.mounted) {
    m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      duration: const Duration(minutes: 2),
      content: TermLine(line),
    ));
  }
  try {
    return await work();
  } finally {
    m?.hideCurrentSnackBar();
  }
}

/// A terminal line with a blinking block cursor after it.
class TermLine extends StatefulWidget {
  const TermLine(this.line, {super.key, this.size = 21});
  final String line;
  final double size;

  @override
  State<TermLine> createState() => _TermLineState();
}

class _TermLineState extends State<TermLine> {
  Timer? _t;
  bool _on = true;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (mounted) setState(() => _on = !_on);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text('${widget.line}${_on ? ' \u2588' : '  '}',
      style: mono(widget.size, color: Pal.ink, height: 1.05));
}


/// A card seen from its side, as thick as it really is: thin, standard, thick.
class EdgeSample extends StatelessWidget {
  const EdgeSample(this.thick, {super.key, required this.color});
  final String thick;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final h = switch (thick) { 'thin' => 2.0, 'thick' => 9.0, _ => 5.0 };
    return SizedBox(
      width: 22,
      height: 14,
      child: Center(
        child: Container(
          width: 22,
          height: h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(h / 3),
            border: Border.all(color: alpha(Colors.white, 0.45), width: 0.8),
          ),
        ),
      ),
    );
  }
}

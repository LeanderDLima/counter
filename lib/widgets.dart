import 'dart:math' as math;
import 'dart:ui' as dui;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'theme.dart';
import 'types.dart';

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
  });

  final String code;
  final String format;
  final double height;
  final double numberSize;
  final double quiet;
  final bool hideNumber;
  final bool rotate;

  @override
  State<BarcodeView> createState() => _BarcodeViewState();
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
            borderRadius: BorderRadius.circular(18),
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
      color: Colors.black,
      backgroundColor: Colors.white,
      errorBuilder: (context, error) => Center(
        child: Text(
          'This number does not fit ${formatNames[widget.format] ?? widget.format}. Edit the card and pick another format.',
          textAlign: TextAlign.center,
          style: ui(13, color: Colors.black),
        ),
      ),
    );
    if (rotate) {
      code = SizedBox(
        height: widget.height * 2.6,
        child: RotatedBox(quarterTurns: 1, child: code),
      );
    } else {
      code = SizedBox(
        height: square ? widget.height * 1.9 : widget.height,
        width: square ? widget.height * 1.9 : double.infinity,
        child: code,
      );
    }
    final hidden = widget.hideNumber && !_reveal;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          widget.quiet + 4, widget.quiet, widget.quiet + 4, 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: code),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: widget.hideNumber
                ? () => setState(() => _reveal = !_reveal)
                : null,
            child: ImageFiltered(
              enabled: hidden,
              imageFilter: dui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Text(widget.code,
                  textAlign: TextAlign.center,
                  style: pixel(widget.numberSize,
                      color: Colors.black, spacing: 2)),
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

/// A colour tile with the card type's pixel icon.
class CardChip extends StatelessWidget {
  const CardChip(
      {super.key,
      required this.type,
      required this.a,
      required this.b,
      this.size = 48});
  final String type;
  final Color a;
  final Color b;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [a, b]),
        border: Border.all(color: alpha(Colors.white, 0.25)),
      ),
      child: PixelArt(typeOf(type).icon,
          size: size * 0.62, ink: onColor(a), accent: onColor(a)),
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
          color: color, borderRadius: BorderRadius.circular(3)),
      child: Text(text, style: pixel(9, color: fg ?? onColor(color))),
    );
  }
}

/// Rounded dark tile with an optional pixel header, from the design.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.tag,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.border,
    this.color = Pal.surface,
  });
  final String? tag;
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
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: border ?? Pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tag != null || title != null) ...[
            Row(children: [
              if (tag != null) ...[
                Tag(tag!, color: Pal.ink),
                const SizedBox(width: 8)
              ],
              if (title != null)
                Expanded(
                    child: Text(title!.toUpperCase(),
                        style: pixel(10, color: Pal.muted))),
              if (title == null) const Spacer(),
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
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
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

class _LiveGradientState extends State<LiveGradient>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 11));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant LiveGradient old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.animate && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_c.value);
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
            if (widget.dither) const Positioned.fill(child: Dither()),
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
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          padding: const EdgeInsets.symmetric(horizontal: 22),
        ),
        child: Row(
          mainAxisAlignment:
              arrow ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
          children: [
            Text(label, style: ui(17, weight: FontWeight.w800, color: fg)),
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
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Text(label, style: ui(14, weight: FontWeight.w600)),
      ),
    );
  }
}

void haptic(bool on) {
  if (on) HapticFeedback.selectionClick();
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
  SignaturePainter(this.cells, {this.color = const Color(0xFF141218)});
  final Set<int> cells;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / sigCols, ch = size.height / sigRows;
    final p = Paint()..color = color;
    for (final i in cells) {
      final x = i % sigCols, y = i ~/ sigCols;
      canvas.drawRect(Rect.fromLTWH(x * cw, y * ch, cw + 0.5, ch + 0.5), p);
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
      this.hint = 'SIGN HERE'});
  final Set<int> cells;
  final ValueChanged<Set<int>> onChanged;
  final Color ink;
  final Color paper;
  final String hint;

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
      final x = q.dx.floor(), y = q.dy.floor();
      if (x >= 0 && x < sigCols && y >= 0 && y < sigRows) {
        cells.add(y * sigCols + x);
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
                painter: SignaturePainter(widget.cells, color: widget.ink)),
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
  });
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
      {super.key, required this.p, this.retro = false, this.animate = true});
  final MemberProfile p;
  final bool retro;
  final bool animate;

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
              height: h * 0.16,
              width: double.infinity,
              decoration: BoxDecoration(border: Border.all(color: alpha(c, 0.6))),
              child: CustomPaint(painter: SignaturePainter(p.signature, color: c)),
            ),
          ],
        ),
      ]),
    );
  }

  Widget _modern(MemberProfile p, double w, double h) {
    final b = partnerOf(p.color);
    final fg = onColor(p.color);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: alpha(Colors.white, 0.35)),
        boxShadow: [
          BoxShadow(
              color: alpha(p.color, 0.35),
              blurRadius: 50,
              offset: const Offset(0, 24))
        ],
      ),
      child: LiveGradient(
        a: p.color,
        b: b,
        pattern: p.pattern,
        animate: widget.animate,
        borderRadius: 21,
        child: Stack(children: [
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
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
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
                    child: PixelArt(avatars[p.avatar % avatars.length],
                        size: w * 0.17, ink: fg, accent: fg),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            p.name.trim().isEmpty ? 'Your name' : p.name.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui(24,
                                weight: FontWeight.w800, color: fg, spacing: -0.6)),
                        const SizedBox(height: 2),
                        Text(
                            [
                              if (p.dob != null) _born(p.dob),
                              if (p.city.trim().isNotEmpty)
                                p.city.trim().toUpperCase(),
                              'SINCE ${monthsShort[p.since.month - 1]} ${p.since.year}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pixel(8, color: fg)),
                      ],
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                        color: Pal.ink, borderRadius: BorderRadius.circular(4)),
                    child: CustomPaint(
                        size: Size(w * 0.36, w * 0.36 * sigRows / sigCols),
                        painter: SignaturePainter(p.signature)),
                  ),
                  const Spacer(),
                  Text('NO. 000 001\n0 BYTES UPLOADED',
                      textAlign: TextAlign.right,
                      style: pixel(8, color: fg, height: 1.5)),
                ]),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

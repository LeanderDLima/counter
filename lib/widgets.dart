import 'dart:math' as math;

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';

import 'theme.dart';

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
class BarcodeView extends StatelessWidget {
  const BarcodeView(
      {super.key,
      required this.code,
      required this.format,
      this.height = 90,
      this.numberSize = 14});

  final String code;
  final String format;
  final double height;
  final double numberSize;

  @override
  Widget build(BuildContext context) {
    final square = isSquare(format);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: square ? height * 1.9 : height,
            width: square ? height * 1.9 : double.infinity,
            child: BarcodeWidget(
              barcode: barcodeFor(format),
              data: code,
              drawText: false,
              color: Colors.black,
              backgroundColor: Colors.white,
              errorBuilder: (context, error) => Center(
                child: Text(
                  'This number does not fit ${formatNames[format] ?? format}. Edit the card and pick another format.',
                  textAlign: TextAlign.center,
                  style: ui(13, color: Colors.black),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(code,
              textAlign: TextAlign.center,
              style: pixel(numberSize, color: Colors.black, spacing: 2)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The little colour tile with the card's initial, in pixel type
// ---------------------------------------------------------------------------

class CardChip extends StatelessWidget {
  const CardChip(
      {super.key,
      required this.name,
      required this.a,
      required this.b,
      this.size = 48});
  final String name;
  final Color a;
  final Color b;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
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
      ),
      child: Text(letter, style: pixel(size * 0.46, color: onColor(a))),
    );
  }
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
      this.compact = false});

  final Color value;
  final ValueChanged<Color> onChanged;
  final double size;

  /// Compact puts the hex box and slider beside the wheel.
  final bool compact;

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
        Text('Brightness', style: ui(13, color: Pal.muted)),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: _hsl.toColor(),
            inactiveTrackColor: Pal.line,
            thumbColor: Colors.white,
            overlayColor: alpha(Colors.white, 0.1),
            trackHeight: 8,
          ),
          child: Slider(
            value: _hsl.lightness.clamp(0.18, 0.82),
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
                borderRadius: BorderRadius.circular(14),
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
              style: pixel(15, color: Colors.white, spacing: 1),
              decoration: InputDecoration(
                counterText: '',
                labelText: 'Hex code',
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
        crossAxisAlignment: CrossAxisAlignment.center,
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
      canvas.drawCircle(
          c, r, Paint()..color = alpha(Colors.black, ((0.5 - l) / 0.55).clamp(0.0, 1.0)));
    } else if (l > 0.5) {
      canvas.drawCircle(
          c, r, Paint()..color = alpha(Colors.white, ((l - 0.5) / 0.55).clamp(0.0, 1.0)));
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
  const SignaturePad({super.key, required this.cells, required this.onChanged});
  final Set<int> cells;
  final ValueChanged<Set<int>> onChanged;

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
              color: Pal.ink, borderRadius: BorderRadius.circular(14)),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            if (widget.cells.isEmpty)
              Center(
                  child: Text('SIGN HERE',
                      style: pixel(13, color: Pal.muted))),
            CustomPaint(size: size, painter: SignaturePainter(widget.cells)),
          ]),
        ),
      );
    });
  }
}

// ---------------------------------------------------------------------------
// The member card from onboarding
// ---------------------------------------------------------------------------

class MemberCard extends StatefulWidget {
  const MemberCard(
      {super.key,
      required this.color,
      required this.name,
      required this.signature,
      required this.since});
  final Color color;
  final String name;
  final Set<int> signature;
  final DateTime since;

  @override
  State<MemberCard> createState() => _MemberCardState();
}

class _MemberCardState extends State<MemberCard> {
  Offset _tilt = Offset.zero;
  Offset _shine = const Offset(0.3, 0.2);

  static const _months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
  ];

  @override
  Widget build(BuildContext context) {
    final b = partnerOf(widget.color);
    final fg = onColor(widget.color);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final h = w / 1.586;
      void move(Offset p) => setState(() {
            final x = (p.dx / w).clamp(0.0, 1.0), y = (p.dy / h).clamp(0.0, 1.0);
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
          child: Container(
            width: w,
            height: h,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: cardGradient(widget.color, b),
              border: Border.all(color: alpha(Colors.white, 0.35)),
              boxShadow: [
                BoxShadow(
                    color: alpha(widget.color, 0.35),
                    blurRadius: 50,
                    offset: const Offset(0, 24))
              ],
            ),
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
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text('COUNTER', style: pixel(16, color: fg)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: BoxDecoration(
                            color: alpha(Colors.black, 0.3),
                            borderRadius: BorderRadius.circular(6)),
                        child: Text('MEMBER', style: pixel(10)),
                      ),
                    ]),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                          color: Pal.ink,
                          borderRadius: BorderRadius.circular(6)),
                      child: CustomPaint(
                          size: Size(w * 0.4, w * 0.4 * sigRows / sigCols),
                          painter: SignaturePainter(widget.signature)),
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  (widget.name.trim().isEmpty
                                          ? 'YOUR NAME'
                                          : widget.name.trim())
                                      .toUpperCase(),
                                  overflow: TextOverflow.ellipsis,
                                  style: pixel(15, color: fg)),
                              const SizedBox(height: 4),
                              Text(
                                  'NO. 000 001 · SINCE ${_months[widget.since.month - 1]} ${widget.since.year}',
                                  style: pixel(9, color: fg)),
                            ],
                          ),
                        ),
                        Text('0 BYTES\nUPLOADED',
                            textAlign: TextAlign.right,
                            style: pixel(9, color: fg)),
                      ],
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}

/// Big primary button in the Arc style: tall, rounded, one per screen.
class BigButton extends StatelessWidget {
  const BigButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.color = Colors.white,
      this.height = 64,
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
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          padding: const EdgeInsets.symmetric(horizontal: 24),
        ),
        child: Row(
          mainAxisAlignment:
              arrow ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
          children: [
            Text(label, style: ui(18, weight: FontWeight.w800, color: fg)),
            if (arrow) Icon(Icons.arrow_forward_rounded, color: fg),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'theme.dart';
import 'platform.dart';

// ---------------------------------------------------------------------------
// Your own picture on the front of a card. Pick a photo, move and pinch it
// into the card's shape, and optionally turn it into chunky pixels.
// Everything happens on the phone; the picture is kept inside the card.
// ---------------------------------------------------------------------------

const cardAspect = 1.586;

/// Picks a photo and lets you fit it to the card. Returns the cropped picture
/// as base64 JPEG (856 × 540), or null if you backed out.
Future<String?> pickCardBackground(BuildContext context) => pickCropped(context);

/// Picks a photo and lets you fit it into a frame of [aspect] (width over
/// height), cut to [outWidth] pixels across. The card's front and its logo
/// both use this, so they crop the same way.
Future<String?> pickCropped(BuildContext context,
    {double aspect = cardAspect, int outWidth = 856, String title = 'FIT YOUR PICTURE', String? hint}) async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2200, maxHeight: 2200);
  if (x == null || !context.mounted) return null;
  final bytes = await x.readAsBytes();
  if (!context.mounted) return null;
  final cropped = await Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
        builder: (_) => _CropPage(bytes: bytes, aspect: aspect, outWidth: outWidth, title: title, hint: hint),
        fullscreenDialog: true),
  );
  return cropped == null ? null : base64Encode(cropped);
}

/// The same picture as chunky pixels, [width] pixels across (64, 32, 16…).
/// Stored small and drawn without smoothing, so it stays crisp.
String pixelateBackground(String srcB64, int width, {double aspect = cardAspect}) {
  final src = img.decodeImage(base64Decode(srcB64));
  if (src == null) return srcB64;
  final small = img.copyResize(src,
      width: width, height: (width / aspect).round(), interpolation: img.Interpolation.average);
  return base64Encode(img.encodePng(small));
}

class _CropPage extends StatefulWidget {
  const _CropPage(
      {required this.bytes, this.aspect = cardAspect, this.outWidth = 856, this.title = 'FIT YOUR PICTURE', this.hint});
  final Uint8List bytes;
  final double aspect;
  final int outWidth;
  final String title;
  final String? hint;

  @override
  State<_CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<_CropPage> {
  final _ctl = TransformationController();
  img.Image? _src;
  Size? _frame; // the card-shaped window, in screen points
  double _s0 = 1; // screen points per image pixel at zoom 1
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // decode once, after the page is up, so the screen opens straight away
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final d = img.decodeImage(widget.bytes);
      if (!mounted) return;
      setState(() => _src = d == null ? null : img.bakeOrientation(d));
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _centre(Size frame, img.Image src) {
    _s0 = [frame.width / src.width, frame.height / src.height].reduce((a, b) => a > b ? a : b);
    final cw = src.width * _s0, ch = src.height * _s0;
    // start centred; set after this frame, not in the middle of building it
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ctl.value = Matrix4.translationValues(-(cw - frame.width) / 2, -(ch - frame.height) / 2, 0);
    });
  }

  Future<void> _use() async {
    final src = _src, frame = _frame;
    if (src == null || frame == null || _busy) return;
    setState(() => _busy = true);
    buzz('click');
    // what's inside the window, back in the picture's own pixels
    final inv = Matrix4.inverted(_ctl.value);
    final a = MatrixUtils.transformPoint(inv, Offset.zero) / _s0;
    final b = MatrixUtils.transformPoint(inv, Offset(frame.width, frame.height)) / _s0;
    final x = a.dx.clamp(0, src.width - 1).round(), y = a.dy.clamp(0, src.height - 1).round();
    final w = (b.dx - a.dx).clamp(1, src.width - x).round(), h = (b.dy - a.dy).clamp(1, src.height - y).round();
    final out = img.copyResize(img.copyCrop(src, x: x, y: y, width: w, height: h),
        width: widget.outWidth,
        height: (widget.outWidth / widget.aspect).round(),
        interpolation: img.Interpolation.average);
    final jpg = Uint8List.fromList(img.encodeJpg(out, quality: 82));
    if (mounted) Navigator.of(context).pop(jpg);
  }

  @override
  Widget build(BuildContext context) {
    final src = _src;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(widget.title.toUpperCase()),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Drag to move, pinch to zoom. What\'s inside the card is what you get.',
                style: ui(14, color: Pal.muted, height: 1.35)),
            const SizedBox(height: 18),
            LayoutBuilder(builder: (context, box) {
              // a square frame shouldn't fill the whole screen width
              final fw = widget.aspect < 1.2 ? box.maxWidth * 0.75 : box.maxWidth;
              final frame = Size(fw, fw / widget.aspect);
              if (src != null && _frame != frame) {
                _frame = frame;
                _centre(frame, src);
              }
              return Center(
                child: SizedBox(
                width: frame.width,
                height: frame.height,
                child: src == null
                    ? const Center(child: CircularProgressIndicator())
                    : Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(Round.box),
                          child: InteractiveViewer(
                            transformationController: _ctl,
                            constrained: false,
                            minScale: 1,
                            maxScale: 6,
                            boundaryMargin: EdgeInsets.zero,
                            child: SizedBox(
                              width: src.width * _s0,
                              height: src.height * _s0,
                              child: Image.memory(widget.bytes, fit: BoxFit.fill),
                            ),
                          ),
                        ),
                        // the card's edge and a rule-of-thirds guide
                        IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(Round.box),
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: CustomPaint(painter: _Thirds(), size: Size.infinite),
                          ),
                        ),
                      ]),
              ),
              );
            }),
            const SizedBox(height: 10),
            Text(widget.hint ?? 'THE NAME SITS BOTTOM LEFT, THE ICON TOP RIGHT', style: pixel(8, color: Pal.faint)),
            const Spacer(),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: src == null || _busy ? null : _use,
                  child: Text(_busy ? 'Cutting…' : 'Use this'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Thirds extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = alpha(Colors.white, 0.25)
      ..strokeWidth = 1;
    for (final f in const [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * f, 0), Offset(size.width * f, size.height), p);
      canvas.drawLine(Offset(0, size.height * f), Offset(size.width, size.height * f), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Thirds old) => false;
}

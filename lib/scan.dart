import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/scanner.dart' as zx;
import 'package:image/image.dart' as img;

import 'theme.dart';

/// Barcode reading for COUNTER, on open-source zxing-cpp (no Google code,
/// no network). Screenshots are the main way people add cards, so reading
/// from an image gets the most care: several passes with clean-ups.

class ScanResult {
  const ScanResult(this.code, this.format);
  final String code;
  final String format;
}

String formatOf(zx.BarcodeFormat f) {
  switch (f) {
    case zx.BarcodeFormat.ean13:
      return 'ean13';
    case zx.BarcodeFormat.ean8:
      return 'ean8';
    case zx.BarcodeFormat.upcA:
      return 'upca';
    case zx.BarcodeFormat.upcE:
      return 'upce';
    case zx.BarcodeFormat.code39:
    case zx.BarcodeFormat.code39Standard:
    case zx.BarcodeFormat.code39Extended:
      return 'code39';
    case zx.BarcodeFormat.code93:
      return 'code93';
    case zx.BarcodeFormat.itf:
    case zx.BarcodeFormat.itf14:
      return 'itf';
    case zx.BarcodeFormat.codabar:
      return 'codabar';
    case zx.BarcodeFormat.qrCode:
    case zx.BarcodeFormat.qrCodeModel1:
    case zx.BarcodeFormat.qrCodeModel2:
    case zx.BarcodeFormat.microQrCode:
    case zx.BarcodeFormat.rmqrCode:
      return 'qr';
    case zx.BarcodeFormat.pdf417:
    case zx.BarcodeFormat.compactPdf417:
    case zx.BarcodeFormat.microPdf417:
      return 'pdf417';
    case zx.BarcodeFormat.aztec:
    case zx.BarcodeFormat.aztecCode:
    case zx.BarcodeFormat.aztecRune:
      return 'aztec';
    case zx.BarcodeFormat.dataMatrix:
      return 'datamatrix';
    default:
      return 'code128';
  }
}

ScanResult? _result(zx.Barcode? b) {
  if (b == null) return null;
  final v = b.text.trim();
  if (v.isEmpty) return null;
  return ScanResult(v, formatOf(b.format));
}

const _reader = zx.BarcodeReader(
  options: zx.ReaderOptions(tryHarder: true, tryRotate: true, tryInvert: true, tryDownscale: true),
);

/// Clean-ups to try when a screenshot doesn't read first time: bigger,
/// grey with strong contrast, and sharpened black and white.
List<Uint8List> _variants(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) return const [];
  var base = src;
  // tiny or very wide crops read better a bit larger
  if (base.width < 900) {
    base = img.copyResize(base, width: base.width * 2, interpolation: img.Interpolation.nearest);
  }
  final grey = img.grayscale(img.Image.from(base));
  final contrast = img.adjustColor(img.Image.from(grey), contrast: 1.8);
  final bw = img.Image.from(grey);
  for (final p in bw) {
    final v = p.r > 140 ? 255 : 0;
    p
      ..r = v
      ..g = v
      ..b = v;
  }
  return [
    img.encodePng(base),
    img.encodePng(contrast),
    img.encodePng(bw),
  ];
}

/// Reads a barcode from a picture (a screenshot of a card, say).
Future<ScanResult?> scanImageBytes(Uint8List bytes) async {
  try {
    final first = _result(await _reader.read(bytes));
    if (first != null) return first;
    for (final v in await compute(_variants, bytes)) {
      final r = _result(await _reader.read(v));
      if (r != null) return r;
    }
  } catch (_) {}
  return null;
}

Future<ScanResult?> scanImageFile(String path) async {
  try {
    return await scanImageBytes(await File(path).readAsBytes());
  } catch (_) {
    return null;
  }
}

/// The live camera scanner.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;

  void _onDetect(zx.BarcodeCapture cap) {
    if (_done) return;
    final r = _result(cap.barcode);
    if (r == null) return;
    _done = true;
    Navigator.of(context).pop(r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: zx.BarcodeScanner(
            template: const zx.ScannerTemplate.minimal(),
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'The camera could not start. Check that COUNTER is allowed to use the camera in your phone settings. You can also add a card from a screenshot.',
                  textAlign: TextAlign.center,
                  style: ui(16),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconButton.filledTonal(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ]),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: alpha(Colors.black, 0.6), borderRadius: BorderRadius.circular(18)),
                child: Text(
                  'Point at the barcode on your card. It reads on the phone; nothing is uploaded.',
                  textAlign: TextAlign.center,
                  style: ui(15, color: Colors.white),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

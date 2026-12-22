import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_zxing/scanner.dart' as zx;
import 'package:image/image.dart' as img;

import 'platform.dart';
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

/// True for a PDF file (it starts with %PDF).
bool isPdf(Uint8List b) =>
    b.length > 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46;

/// Looks for a barcode on a PDF's first pages (a ticket or a card someone
/// emailed). Returns the page it was on, as a picture, and what it read.
Future<({Uint8List page, ScanResult result})?> scanPdfBytes(Uint8List bytes) async {
  for (final page in await Launch.i.pdfPages(bytes)) {
    final r = await scanImageBytes(page);
    if (r != null) return (page: page, result: r);
  }
  return null;
}

/// Every different code on a PDF's first pages: tickets for a group often
/// come as one PDF with a page each.
Future<List<ScanResult>> scanPdfAll(Uint8List bytes) async {
  final out = <ScanResult>[];
  for (final page in await Launch.i.pdfPages(bytes)) {
    final r = await scanImageBytes(page);
    if (r != null && !out.any((x) => x.code == r.code)) out.add(r);
  }
  return out;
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
            // the library's controls (close, torch, zoom, photo, flip),
            // dressed as COUNTER: pixel type, terminal digits, squarer
            // buttons and window in your colour, and no live blur behind the
            // camera, which costs a lot every frame
            template: zx.ScannerTemplate.minimal(
              hint: 'POINT AT A CODE',
              showResult: false,
              theme: zx.ScannerTheme(
                accent: Theme.of(context).colorScheme.primary,
                brightness: Brightness.dark,
                fontFamily: 'Silkscreen',
                monoFontFamily: 'VT323',
                buttonShape: zx.ScannerButtonShape.roundedSquare,
                windowRadius: 10,
                bracketWidth: 3,
                blur: false,
                scrimBlur: false,
              ),
            ),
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
        // the scanner draws its own close, torch, zoom, gallery and flip
        // buttons; COUNTER only adds one quiet line at the top, between them
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 30),
            child: Align(
              alignment: Alignment.topCenter,
              child: IgnorePointer(
                child: Text('READ ON THIS PHONE\nNOTHING UPLOADED',
                    textAlign: TextAlign.center,
                    style: pixel(8, color: alpha(Colors.white, 0.7), height: 1.6)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

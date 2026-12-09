import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart' as ms;

import 'theme.dart';

class ScanResult {
  const ScanResult(this.code, this.format);
  final String code;
  final String format;
}

String formatOf(ms.BarcodeFormat f) {
  switch (f) {
    case ms.BarcodeFormat.ean13:
      return 'ean13';
    case ms.BarcodeFormat.ean8:
      return 'ean8';
    case ms.BarcodeFormat.upcA:
      return 'upca';
    case ms.BarcodeFormat.upcE:
      return 'upce';
    case ms.BarcodeFormat.code39:
      return 'code39';
    case ms.BarcodeFormat.code93:
      return 'code93';
    case ms.BarcodeFormat.itf:
      return 'itf';
    case ms.BarcodeFormat.codabar:
      return 'codabar';
    case ms.BarcodeFormat.qrCode:
      return 'qr';
    case ms.BarcodeFormat.pdf417:
      return 'pdf417';
    case ms.BarcodeFormat.aztec:
      return 'aztec';
    case ms.BarcodeFormat.dataMatrix:
      return 'datamatrix';
    default:
      return 'code128';
  }
}

ScanResult? _first(ms.BarcodeCapture? cap) {
  if (cap == null) return null;
  for (final b in cap.barcodes) {
    final v = b.rawValue;
    if (v != null && v.trim().isNotEmpty) return ScanResult(v.trim(), formatOf(b.format));
  }
  return null;
}

/// Reads a barcode from a picture (a screenshot of a card, say).
/// Runs on the phone with ML Kit's bundled model. Nothing is uploaded.
Future<ScanResult?> scanImageFile(String path) async {
  final controller = ms.MobileScannerController(autoStart: false);
  try {
    return _first(await controller.analyzeImage(path));
  } catch (_) {
    return null;
  } finally {
    await controller.dispose();
  }
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _controller =
      ms.MobileScannerController(detectionSpeed: ms.DetectionSpeed.noDuplicates);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(ms.BarcodeCapture cap) {
    if (_done) return;
    final r = _first(cap);
    if (r == null) return;
    _done = true;
    Navigator.of(context).pop(r);
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: ms.MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'The camera could not start. Check that COUNTER is allowed to use the camera in your phone settings.',
                  textAlign: TextAlign.center,
                  style: ui(16),
                ),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: w * 0.78,
            height: w * 0.5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  IconButton.filledTonal(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Torch',
                    onPressed: () => _controller.toggleTorch(),
                    icon: const Icon(Icons.flashlight_on_rounded),
                  ),
                ]),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: alpha(Colors.black, 0.6),
                      borderRadius: BorderRadius.circular(18)),
                  child: Text(
                    'Point at the barcode on your card. It reads on the phone; nothing is uploaded.',
                    textAlign: TextAlign.center,
                    style: ui(15, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

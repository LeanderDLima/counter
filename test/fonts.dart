// COUNTER's own fonts for tests. Without them text comes out much wider than
// on a phone, and pages look like they don't fit when they do.
import 'dart:io';

import 'package:flutter/services.dart';

Future<void> loadFonts() async {
  for (final (family, file) in [
    ('InterTight', 'InterTight-Variable.ttf'),
    ('Silkscreen', 'Silkscreen-Regular.ttf'),
    ('VT323', 'VT323-Regular.ttf'),
    ('CounterDirham', 'CounterDirham.ttf'),
    ('CounterDirhamPixel', 'CounterDirhamPixel.ttf'),
    ('CounterDirhamVT', 'CounterDirhamVT.ttf'),
  ]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
  // icons, when the SDK's copy is around (only matters for the pictures)
  final icons = File('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

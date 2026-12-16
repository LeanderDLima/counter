import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'summary.dart';
import 'widgets.dart';
import 'theme.dart';

/// Links into the app: counter://search, counter://scan, counter://add,
/// counter://card/<id>. They come from app-icon shortcuts, the quick settings
/// tile, the home screen widget, NFC tags and notifications. All local.
class Launch {
  Launch._() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launch' && call.arguments is String) {
        _ctl.add(call.arguments as String);
      }
      // tapping phones: the other phone has read the whole card
      if (call.method == 'nfcSent') nfcSent.value++;
      return null;
    });
  }
  static final Launch i = Launch._();

  /// Goes up by one each time a card shared by tapping phones arrives.
  final nfcSent = ValueNotifier<int>(0);

  /// Opens a web page in the phone's browser. COUNTER itself never goes online.
  Future<bool> openUrl(String url) async {
    try {
      return await _ch.invokeMethod<bool>('open', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static const _ch = MethodChannel('counter/launch');
  final _ctl = StreamController<String>.broadcast();

  Stream<String> get links => _ctl.stream;

  void push(String link) => _ctl.add(link);

  /// The link the app was opened with, once.
  Future<String?> initial() async {
    try {
      return await _ch.invokeMethod<String>('initial');
    } catch (_) {
      return null;
    }
  }

  /// The bytes of a file opened with COUNTER (a .counter file), once.
  Future<Uint8List?> takeFile() async {
    try {
      return await _ch.invokeMethod<Uint8List>('takeFile');
    } catch (_) {
      return null;
    }
  }

  /// Long-press shortcuts on the app icon: search, scan and your top cards.
  Future<void> setShortcuts(List<CardItem> top) async {
    try {
      await _ch.invokeMethod<void>('shortcuts', [
        for (final c in top.take(3)) {'id': c.id, 'name': c.name},
      ]);
    } catch (_) {}
  }

  /// Asks the launcher to pin a shortcut to one card on the home screen.
  Future<bool> pinShortcut(CardItem c) async {
    try {
      return await _ch.invokeMethod<bool>('pin', {'id': c.id, 'name': c.name}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// NFC on this phone: 'on', 'off' (switched off in settings) or 'none'.
  Future<String> nfcState() async {
    try {
      return await _ch.invokeMethod<String>('nfcCan') ?? 'none';
    } catch (_) {
      return 'none';
    }
  }

  /// Is the phone in airplane mode? (Just for a joke in the status strip.)
  Future<bool> airplaneMode() async {
    try {
      return await _ch.invokeMethod<bool>('airplane') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Block tap-to-pay: while on, the phone won't act as a bank card.
  Future<void> payBlock(bool on) async {
    try {
      await _ch.invokeMethod<void>('payBlock', on);
    } catch (_) {}
  }

  /// A PDF's first pages as pictures (PNG), for reading barcodes off them.
  Future<List<Uint8List>> pdfPages(Uint8List bytes) async {
    try {
      final r = await _ch.invokeMethod<List<Object?>>('pdfPages', bytes);
      return [for (final x in r ?? const <Object?>[]) if (x is Uint8List) x];
    } catch (_) {
      return const [];
    }
  }

  /// While sharing, this phone answers NFC like a tag holding [link].
  Future<void> nfcShare(String? link) async {
    try {
      await _ch.invokeMethod<void>(link == null ? 'nfcStop' : 'nfcShare', {'link': link});
    } catch (_) {}
  }

  /// Shows (or with null, ends) a ticket's night as a live notification.
  /// [steps] are the timeline's steps; Android picks the next one itself.
  Future<void> live(CardItem? c, List<({String label, DateTime at, String sub})> steps,
      {List<String> show = liveParts}) async {
    try {
      if (c == null) {
        await _ch.invokeMethod<void>('liveStop');
        return;
      }
      await _ch.invokeMethod<void>('live', {
        'id': c.id,
        'name': c.name,
        'color': c.color,
        'where': [c.s('venue'), c.s('screen')].where((x) => x.isNotEmpty).join(' · '),
        'labels': [for (final s in steps) s.label],
        'times': [for (final s in steps) s.at.millisecondsSinceEpoch],
        'seats': c.s('seats'),
        'show': show.join(','),
      });
    } catch (_) {}
  }

  /// 'yes' when Android lets COUNTER show Live Updates, 'no' when it's
  /// switched off for COUNTER, 'old' on phones before Android 16.
  Future<String> liveAllowed() async {
    try {
      return await _ch.invokeMethod<String>('liveAllowed') ?? 'old';
    } catch (_) {
      return 'old';
    }
  }

  /// Opens the phone's page for COUNTER's live notifications.
  Future<void> liveSettings() async {
    try {
      await _ch.invokeMethod<void>('liveSettings');
    } catch (_) {}
  }

  /// Refreshes the home screen widget with the next ticket or top card.
  Future<void> updateWidget(Store s) async {
    try {
      final p = await SharedPreferences.getInstance();
      final next = s.upcomingTickets.isNotEmpty ? s.upcomingTickets.first : null;
      final top = s.sortedByUse(s.activeCards);
      // a card you put on the widget yourself wins; then a ticket; then your top card
      final pinned = s.opt('widgetCard').isEmpty ? null : s.byId(s.opt('widgetCard'));
      final c = pinned ?? next ?? (top.isNotEmpty ? top.first : null);
      await p.setString('widget_title', c == null ? 'COUNTER' : c.name);
      await p.setString(
          'widget_line',
          c == null
              ? 'ADD YOUR FIRST CARD'
              : plainMoney('${next != null ? 'UP NEXT · ' : ''}${summaryOf(c)}'));
      await p.setString('widget_id', c?.id ?? '');
      await p.setInt('widget_color', c?.color ?? s.tint.toARGB32());
      // the barcode itself, drawn here and saved as a picture the widget shows
      final png = c == null || c.code.trim().isEmpty ? null : await barcodePng(c.code, c.format);
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/widget_code.png');
      if (png != null) {
        await f.writeAsBytes(png, flush: true);
        await p.setString('widget_code', f.path);
      } else {
        await p.setString('widget_code', '');
      }
      await _ch.invokeMethod<void>('widget');
    } catch (_) {}
  }
}

/// Keeps shortcuts and the widget in step with your cards, without hammering.
class PlatformSync {
  PlatformSync(this.store) {
    store.addListener(_changed);
    _changed();
  }
  final Store store;
  Timer? _t;

  void _changed() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 2), () {
      Launch.i.setShortcuts(store.sortedByUse(store.activeCards));
      Launch.i.updateWidget(store);
    });
  }
}


/// A barcode as a PNG: black on white with a quiet border, for the widget.
Future<Uint8List?> barcodePng(String code, String format) async {
  try {
    final square = isSquare(format);
    final w = square ? 300.0 : 560.0, h = square ? 300.0 : 170.0;
    const pad = 24.0;
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.drawRect(const Rect.fromLTWH(0, 0, 10000, 10000), Paint()..color = Colors.white);
    final ink = Paint()..color = Colors.black;
    for (final e in barcodeFor(format).make(code, width: w, height: h, drawText: false)) {
      if (e is BarcodeBar && e.black) {
        cv.drawRect(Rect.fromLTWH(e.left + pad, e.top + pad, e.width, e.height), ink);
      }
    }
    final img = await rec.endRecording().toImage((w + pad * 2).toInt(), (h + pad * 2).toInt());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    return bd?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}


/// What a live ticket notification can show; all on unless you turn some off.
const liveParts = ['countdown', 'bar', 'venue', 'seats', 'lock', 'chip'];
const liveLabels = {
  'countdown': 'Countdown',
  'bar': 'Progress bar',
  'venue': 'Venue',
  'seats': 'Seats',
  'lock': 'On lock screen',
  'chip': 'Time in status bar',
};


/// Taps you can feel. Uses the phone's own vibration effects (tick, click,
/// heavy click), which are much clearer on Samsung than the system touch
/// feedback. Respects Settings > Haptics everywhere.
void buzz([String kind = 'tick']) {
  if (!hapticsOn) return;
  Launch._ch.invokeMethod('buzz', kind).catchError((_) {});
}

/// Block tap-to-pay while a card's code is on screen (Settings > At the
/// counter, off by default). Pages hold it while they're open; it lifts when
/// the last one closes. Sharing a card by NFC pauses it by itself.
class PayBlock {
  PayBlock._();
  static int _holds = 0;

  /// Returns whether this page holds the block (so it releases it later).
  static bool hold(Store store) {
    if (!store.flag('blockTapPay')) return false;
    if (_holds++ == 0) Launch.i.payBlock(true);
    return true;
  }

  static void release() {
    if (_holds == 0) return;
    if (--_holds == 0) Launch.i.payBlock(false);
  }
}

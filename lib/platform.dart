import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'summary.dart';

/// Links into the app: counter://search, counter://scan, counter://add,
/// counter://card/<id>. They come from app-icon shortcuts, the quick settings
/// tile, the home screen widget, NFC tags and notifications. All local.
class Launch {
  Launch._() {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launch' && call.arguments is String) {
        _ctl.add(call.arguments as String);
      }
      return null;
    });
  }
  static final Launch i = Launch._();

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

  /// Refreshes the home screen widget with the next ticket or top card.
  Future<void> updateWidget(Store s) async {
    try {
      final p = await SharedPreferences.getInstance();
      final next = s.upcomingTickets.isNotEmpty ? s.upcomingTickets.first : null;
      final top = s.sortedByUse(s.activeCards);
      final c = next ?? (top.isNotEmpty ? top.first : null);
      await p.setString('widget_title', c == null ? 'COUNTER' : c.name);
      await p.setString(
          'widget_line',
          c == null
              ? 'ADD YOUR FIRST CARD'
              : '${next != null ? 'UP NEXT · ' : ''}${summaryOf(c)}');
      await p.setString('widget_id', c?.id ?? '');
      await p.setInt('widget_color', c?.color ?? s.accent.toARGB32());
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

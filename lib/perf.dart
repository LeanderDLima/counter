import 'package:flutter/widgets.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps COUNTER cool: animations pause when nobody is touching the screen,
/// and everything calms down in battery saver.
class Perf {
  Perf._();

  /// False while this widget sits in a tab you're not looking at. Timers check
  /// it so hidden tabs don't keep counting down and rebuilding in the background.
  static bool visible(BuildContext c) {
    // COUNTER in the background or the screen off: nothing to update
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return false;
    var shown = true;
    c.visitAncestorElements((e) {
      final w = e.widget;
      if (w is Offstage) {
        shown = !w.offstage;
        return false;
      }
      return true;
    });
    return shown;
  }

  /// True after 10 seconds with no touch or tilt.
  static final idle = ValueNotifier<bool>(false);

  /// True when battery saver is on (ours, or the phone's in auto).
  static final saver = ValueNotifier<bool>(false);

  /// Changes when either of the above changes.
  /// Calm mode from Settings: no drifting, blinking or blooming, ever.
  static final ValueNotifier<bool> user = ValueNotifier(false);

  static final Listenable calmChanges = Listenable.merge([idle, saver, user]);

  static bool get calm => idle.value || saver.value || user.value;

  static Timer? _t;

  /// Call on any touch or real movement.
  static void touch() {
    if (idle.value) idle.value = false;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 10), () => idle.value = true);
  }

  static const _ch = MethodChannel('counter/screen');

  /// Is the phone's own power saving on?
  static Future<bool> systemSaver() async {
    try {
      return await _ch.invokeMethod<bool>('powerSave') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// mode: auto | on | off
  static Future<void> refreshSaver(String mode) async {
    if (mode == 'on') {
      saver.value = true;
    } else if (mode == 'off') {
      saver.value = false;
    } else {
      saver.value = await systemSaver();
    }
  }

  /// Ask for the fastest refresh rate (true) or let the phone decide (false).
  static Future<void> highRefresh(bool on) async {
    try {
      await _ch.invokeMethod<void>('hiRefresh', {'on': on});
    } catch (_) {}
  }

  /// Seconds-level countdowns only when something starts within the hour;
  /// otherwise twice a minute is plenty.
  static bool shouldTick(int secondsTick, Iterable<DateTime?> upcoming) {
    final now = DateTime.now();
    for (final w in upcoming) {
      if (w == null) continue;
      final d = w.difference(now).inMinutes.abs();
      if (d <= 60) return true;
    }
    return secondsTick % 30 == 0;
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'store.dart';

/// Shake and face-down detection. The sensor only runs when one of them is
/// switched on in settings.
class MotionGestures {
  MotionGestures({required this.store, required this.onPanic, required this.onShake});
  final Store store;
  final void Function() onPanic;
  final void Function(String action) onShake;

  StreamSubscription<AccelerometerEvent>? _sub;
  final _peaks = <int>[];
  int? _downSince;
  int _cooldown = 0;

  bool get _wanted => store.opt('panic') == 'facedown' || store.opt('shake') != 'off';

  void sync() {
    if (_wanted && _sub == null) {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen(_on, onError: (_) {});
    } else if (!_wanted && _sub != null) {
      _sub!.cancel();
      _sub = null;
    }
  }

  void pause() {
    _sub?.cancel();
    _sub = null;
  }

  void dispose() => pause();

  void _on(AccelerometerEvent e) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now < _cooldown) return;
    // face down: gravity pointing out of the screen for half a second
    if (store.opt('panic') == 'facedown') {
      if (e.z < -8.5) {
        _downSince ??= now;
        if (now - _downSince! > 500) {
          _downSince = null;
          _cooldown = now + 3000;
          HapticFeedback.heavyImpact();
          onPanic();
          return;
        }
      } else {
        _downSince = null;
      }
    }
    // shake: three separate hard jolts within a second. One jolt spans several
    // sensor readings, so readings closer than 150 ms count as the same jolt;
    // a bump, a pocket or walking no longer sets it off
    final action = store.opt('shake');
    if (action == 'off') return;
    final g = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (g > 30) {
      if (_peaks.isNotEmpty && now - _peaks.last < 150) return;
      _peaks.add(now);
      _peaks.removeWhere((t) => now - t > 1000);
      if (_peaks.length >= 3) {
        _peaks.clear();
        _cooldown = now + 1500;
        HapticFeedback.mediumImpact();
        onShake(action);
      }
    }
  }
}

/// Counts quick taps for panic hide (3 taps within 700 ms).
class TapCounter {
  final _taps = <int>[];

  /// Returns true on the third quick tap.
  bool tap() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _taps.add(now);
    _taps.removeWhere((t) => now - t > 700);
    if (_taps.length >= 3) {
      _taps.clear();
      return true;
    }
    return false;
  }
}

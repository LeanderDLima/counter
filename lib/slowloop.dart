import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'perf.dart';

// ---------------------------------------------------------------------------
// Slow background motion without the heat. An AnimationController asks for a
// new frame every time the screen can show one, so a single glow that takes
// 11 seconds to cross a card makes the phone redraw everything 120 times a
// second. These loops share one clock that ticks 30 times a second (60 for the
// few quick ones), which looks the same and costs a fraction of the work.
// ---------------------------------------------------------------------------

/// A value that loops from 0 to 1, or there and back.
class SlowLoop extends ChangeNotifier implements ValueListenable<double> {
  SlowLoop(this.period, {this.reverse = false, this.fps = 30, this.movesUntil = 1, this.restAt});
  final Duration period;
  final bool reverse;
  final int fps;

  /// Some loops only move for the first part and then hold still: nothing is
  /// redrawn while they do.
  final double movesUntil;

  /// Where it sits while resting, if not wherever it stopped (a blinking dot
  /// shouldn't rest switched off).
  final double? restAt;

  double _at = 0; // how many times round
  Duration _last = Duration.zero;

  @override
  double get value {
    if (restAt != null && !running) return restAt!;
    final f = _at % 1.0;
    if (!reverse) return f;
    return _at.floor().isEven ? f : 1 - f;
  }

  bool get running => _LoopClock.loops.contains(this);

  void run(bool on) {
    if (on == running) return;
    if (on) {
      _last = _LoopClock.now;
      _LoopClock.add(this);
    } else {
      _LoopClock.remove(this);
      if (restAt != null) notifyListeners();
    }
  }

  void _tick(Duration now) {
    final gone = now - _last;
    // a hair early is on time: timers aren't exact
    if (gone.inMicroseconds < 1e6 / fps - 3000) return;
    _last = now;
    final before = value;
    _at += gone.inMicroseconds / period.inMicroseconds;
    if (before < movesUntil || value < movesUntil) notifyListeners();
  }

  @override
  void dispose() {
    _LoopClock.remove(this);
    super.dispose();
  }
}

/// One timer for every loop on the screen, so they all redraw in the same
/// frame. It stops when there's nothing to move or COUNTER isn't on screen.
class _LoopClock with WidgetsBindingObserver {
  static final loops = <SlowLoop>{};
  static final _watch = _LoopClock();
  static Timer? _t;
  static int _fps = 0;
  static Duration now = Duration.zero;

  static void add(SlowLoop l) {
    if (loops.isEmpty) WidgetsBinding.instance.addObserver(_watch);
    loops.add(l);
    _set();
  }

  static void remove(SlowLoop l) {
    if (!loops.remove(l)) return;
    if (loops.isEmpty) WidgetsBinding.instance.removeObserver(_watch);
    _set();
  }

  static void _set() {
    final life = WidgetsBinding.instance.lifecycleState;
    final shown = life == null || life == AppLifecycleState.resumed || life == AppLifecycleState.inactive;
    final fps = !shown ? 0 : loops.fold<int>(0, (a, l) => l.fps > a ? l.fps : a);
    if (fps == _fps) return;
    _fps = fps;
    _t?.cancel();
    _t = null;
    if (fps == 0) return;
    final step = Duration(microseconds: 1000000 ~/ fps);
    _t = Timer.periodic(step, (_) {
      now += step;
      for (final l in loops.toList()) {
        l._tick(now);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _set();
}

/// For a widget with one background loop. It rests like everything else in
/// COUNTER: after 10 seconds without a touch, in battery saver, and while its
/// page is covered or its tab isn't showing.
mixin SlowLoopState<T extends StatefulWidget> on State<T> {
  SlowLoop get loop;

  /// Whether this one should be moving at all.
  bool get loopWanted => true;

  /// When it should rest.
  bool get loopCalm => Perf.calm;

  ValueListenable<bool>? _shown;

  void syncLoop() {
    if (!mounted) return;
    loop.run(loopWanted && !loopCalm && (_shown?.value ?? true));
  }

  @override
  void initState() {
    super.initState();
    Perf.calmChanges.addListener(syncLoop);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = TickerMode.getNotifier(context);
    if (!identical(n, _shown)) {
      _shown?.removeListener(syncLoop);
      _shown = n..addListener(syncLoop);
    }
    syncLoop();
  }

  @override
  void didUpdateWidget(covariant T old) {
    super.didUpdateWidget(old);
    syncLoop();
  }

  @override
  void dispose() {
    Perf.calmChanges.removeListener(syncLoop);
    _shown?.removeListener(syncLoop);
    loop.dispose();
    super.dispose();
  }
}

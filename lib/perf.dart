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

  static bool get calm => idle.value || saverQuiet || user.value;

  /// Settings > Power user > When battery saver is on: drifting and blinking,
  /// and the gyro tilt. Both on by default, which is how battery saver
  /// has always behaved.
  static bool quietInSaver = true;
  static bool stillInSaver = true;

  /// Battery saver is on and drifting and blinking should rest.
  static bool get saverQuiet => saver.value && quietInSaver;

  /// Battery saver is on and cards should stop following the gyro.
  static bool get saverStill => saver.value && stillInSaver;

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

/// A ListenableBuilder that doesn't redraw while it's hidden (a tab you're not
/// on, or a page covered by another). It catches up the moment it's shown,
/// before that frame is drawn, so what you see is exactly the same.
class ShownBuilder extends StatefulWidget {
  const ShownBuilder({super.key, required this.listenable, required this.builder, this.child});
  final Listenable listenable;
  final TransitionBuilder builder;
  final Widget? child;

  @override
  State<ShownBuilder> createState() => _ShownBuilderState();
}

class _ShownBuilderState extends State<ShownBuilder> {
  ValueListenable<bool>? _shown;
  bool _stale = false;

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(ShownBuilder old) {
    super.didUpdateWidget(old);
    if (old.listenable != widget.listenable) {
      old.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = TickerMode.getNotifier(context);
    if (!identical(n, _shown)) {
      _shown?.removeListener(_shownChanged);
      _shown = n..addListener(_shownChanged);
    }
  }

  void _changed() {
    if (_shown?.value ?? true) {
      setState(() {});
    } else {
      _stale = true;
    }
  }

  void _shownChanged() {
    if ((_shown?.value ?? true) && _stale && mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    _shown?.removeListener(_shownChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _stale = false;
    return widget.builder(context, widget.child);
  }
}

/// Keeps a hidden tab's last picture: while it's hidden, its parent can
/// rebuild as often as it likes without the tab redrawing. Shown again, it
/// takes the newest version straight away.
class HoldWhileHidden extends StatefulWidget {
  const HoldWhileHidden({super.key, required this.child});
  final Widget child;

  @override
  State<HoldWhileHidden> createState() => _HoldWhileHiddenState();
}

class _HoldWhileHiddenState extends State<HoldWhileHidden> {
  ValueListenable<bool>? _shown;
  Widget? _kept;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = TickerMode.getNotifier(context);
    if (!identical(n, _shown)) {
      _shown?.removeListener(_shownChanged);
      _shown = n..addListener(_shownChanged);
    }
  }

  void _shownChanged() {
    if ((_shown?.value ?? true) && mounted && !identical(_kept, widget.child)) setState(() {});
  }

  @override
  void dispose() {
    _shown?.removeListener(_shownChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_kept == null || (_shown?.value ?? true)) _kept = widget.child;
    return _kept!;
  }
}

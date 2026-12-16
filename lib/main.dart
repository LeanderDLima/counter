import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'demo.dart';
import 'home.dart';
import 'perf.dart';
import 'platform.dart';
import 'reminders.dart';
import 'ultra.dart';
import 'onboarding.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: Color(0xFF0E0D11),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final store = await Store.load();
  await Sfx.i.init();
  if (kDev && !store.onboarded) await seedDemo(store);
  PlatformSync(store);
  await Perf.refreshSaver(store.opt('saver'));
  if (store.flag('hz120')) Perf.highRefresh(true); // flag() already applies battery saver
  Perf.touch();
  Reminders.i.init(store);
  runApp(CounterApp(store: store));
}

class CounterApp extends StatefulWidget {
  const CounterApp({super.key, required this.store});
  final Store store;

  @override
  State<CounterApp> createState() => _CounterAppState();
}

/// The app shell only depends on the accent colour, big text and language, so it
/// rebuilds when one of those changes, not on every tap that saves something.
/// Everything inside still listens to the store itself and updates as before.
class _CounterAppState extends State<CounterApp> {
  Store get store => widget.store;
  late (int, bool, bool) _look = _now();
  late ThemeData _theme = buildTheme(store.tint);

  (int, bool, bool) _now() =>
      (store.tint.toARGB32(), store.flag('bigText'), store.opt('lang') == 'ar');

  @override
  void initState() {
    super.initState();
    store.addListener(_changed);
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final n = _now();
    if (n == _look) return;
    setState(() {
      if (n.$1 != _look.$1) _theme = buildTheme(store.tint);
      _look = n;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'COUNTER',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: _look.$2 ? const TextScaler.linear(1.18) : mq.textScaler),
          child: Directionality(
            textDirection: _look.$3 ? TextDirection.rtl : TextDirection.ltr,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => Perf.touch(),
              onPointerMove: (_) => Perf.touch(),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
      home: Root(store: store),
    );
  }
}

/// Shows onboarding until it's done, then the app. When onboarding finishes
/// it stays on top for a moment and dissolves (blur, zoom, fade) into the
/// home screen underneath: the retro terminal morphs into the modern app.
class Root extends StatefulWidget {
  const Root({super.key, required this.store});
  final Store store;

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with SingleTickerProviderStateMixin {
  late final AnimationController _out = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300));
  bool _leaving = false;

  Store get store => widget.store;

  @override
  void dispose() {
    _out.dispose();
    super.dispose();
  }

  Future<void> _done(bool addFirst) async {
    store.pendingAdd = addFirst;
    setState(() => _leaving = true);
    await store.completeOnboarding();
    await _out.forward(from: 0);
    if (mounted) setState(() => _leaving = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final showHome = store.onboarded;
        final showOnboarding = !store.onboarded || _leaving;
        return Stack(children: [
          if (showHome)
            KeyedSubtree(
              key: const ValueKey('home'),
              child: Positioned.fill(
                  child: store.flag('ultra') ? UltraShell(store: store) : HomeShell(store: store)),
            ),
          if (showOnboarding)
            KeyedSubtree(
              key: const ValueKey('onboarding'),
              child: Positioned.fill(
                child: AnimatedBuilder(
                  animation: _out,
                  builder: (context, child) {
                    // a slow, even dissolve into the app: no sudden blur or jump
                    final v = Curves.easeInOutCubic.transform(_out.value);
                    return IgnorePointer(
                      ignoring: _leaving,
                      child: Opacity(
                        opacity: (1 - v).clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: 1 + 0.05 * v,
                          child: ImageFiltered(
                            enabled: v > 0.01,
                            imageFilter: dui.ImageFilter.blur(
                                sigmaX: 12 * v, sigmaY: 12 * v),
                            child: child,
                          ),
                        ),
                      ),
                    );
                  },
                  child: Onboarding(store: store, onDone: _done),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

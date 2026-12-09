import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'home.dart';
import 'onboarding.dart';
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
  runApp(CounterApp(store: store));
}

class CounterApp extends StatelessWidget {
  const CounterApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'COUNTER',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(store.accent),
        home: _Root(store: store),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        child: store.onboarded
            ? HomeShell(key: const ValueKey('home'), store: store)
            : Onboarding(key: const ValueKey('onboarding'), store: store),
      ),
    );
  }
}

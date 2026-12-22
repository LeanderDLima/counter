// How often a screen redraws while nobody touches it. One small animation
// running at full speed makes the phone redraw the whole screen 120 times a
// second, which is what makes it warm.
import 'dart:async';
import 'dart:math' as math;

import 'package:counter/add_card.dart';
import 'package:counter/card_view.dart';
import 'package:counter/demo.dart';
import 'package:counter/fullscreen.dart';
import 'package:counter/home.dart';
import 'package:counter/perf.dart';
import 'package:counter/search.dart';
import 'package:counter/seats.dart';
import 'package:counter/settings.dart';
import 'package:counter/sharepic.dart';
import 'package:counter/stats.dart';
import 'package:counter/store.dart';
import 'package:counter/theme.dart';
import 'package:counter/tickets.dart';
import 'package:counter/today.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _act = SearchActions(
    openCard: (_) {}, goTab: (_) {}, addCard: ({type, scan = false}) {}, copyCsv: () {}, command: (_) {});

/// Redraws in a second, watching a 120 Hz screen for [seconds].
Future<double> _perSecond(WidgetTester t, int seconds) async {
  var n = 0;
  for (var i = 0; i < seconds * 120; i++) {
    // let timers run first: they may be what asks for the frame
    await (t.binding as AutomatedTestWidgetsFlutterBinding).delayed(const Duration(microseconds: 8333));
    if (t.binding.hasScheduledFrame) n++;
    await t.pump();
  }
  return n / seconds;
}

/// A phone held in a hand: sensor noise, a small quick shake and a slow sway.
void _hand(WidgetTester t) {
  final m = t.binding.defaultBinaryMessenger;
  m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/sensors/method'), (_) async => null);
  final r = math.Random(4);
  Timer? timer;
  addTearDown(() => timer?.cancel());
  m.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/sensors/accelerometer'),
      MockStreamHandler.inline(
        onListen: (_, events) {
          var s = 0.0;
          timer?.cancel();
          timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
            s += 0.02;
            double jitter() => (r.nextDouble() - 0.5) * 0.06;
            events.success(<double>[
              0.3 + jitter() + 0.05 * math.sin(s * 50) + 0.08 * math.sin(s * 1.2),
              6 + jitter() + 0.05 * math.sin(s * 47) + 0.08 * math.sin(s * 0.9),
              7.5,
              s * 1e6,
            ]);
          });
        },
        onCancel: (_) => timer?.cancel(),
      ));
}

void main() {
  Widget go(void Function(BuildContext) f) =>
      Builder(builder: (c) => TextButton(onPressed: () => f(c), child: const Text('go')));
  final pages = <String, Widget Function(Store)>{
    'home': (s) => HomeShell(store: s),
    'today': (s) => Scaffold(body: TodayPage(store: s, onSearch: () {}, onAdd: () {})),
    'tickets': (s) => Scaffold(body: TicketsPage(store: s)),
    'stats': (s) => Scaffold(body: StatsPage(store: s)),
    'settings': (s) => Scaffold(body: SettingsPage(store: s, act: _act)),
    'member': (s) => ProfilePage(store: s),
    'add': (s) => AddCardPage(store: s),
    'search': (s) => SearchPage(store: s, act: _act, route: kAlwaysCompleteAnimation),
    'full screen code': (s) => go((c) => openFullCode(c, s, s.all.firstWhere((x) => codesOf(x).length > 1))),
    'ticket picture': (s) => ticketPicture(s, s.all.firstWhere((x) => x.type == 'ticket')),
    for (final type in ['points', 'stamps', 'member', 'gift', 'id', 'ticket'])
      'card $type': (s) => CardView(store: s, cardId: s.all.firstWhere((x) => x.type == type).id),
  };
  // held: the same card page in a hand that never quite holds still
  pages['held card'] = pages['card gift']!;
  for (final p in pages.entries) {
    testWidgets('${p.key} stays cool', (t) async {
      final held = p.key.startsWith('held');
      if (held) _hand(t);
      // text runs wide without the real fonts; pages_test checks the layout
      final old = FlutterError.onError;
      FlutterError.onError = (d) => '${d.exception}'.contains('overflowed') ? null : old?.call(d);
      addTearDown(() => FlutterError.onError = old);
      final s = (await t.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final s = await Store.load();
        await seedDemo(s);
        s.settings
          ..['tilt'] = held
          ..['sounds'] = false;
        return s;
      }))!;
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(822, 1828);
      addTearDown(t.view.reset);
      Perf.touch();
      await t.pumpWidget(MaterialApp(theme: buildTheme(s.tint), home: p.value(s)));
      if (find.text('go').evaluate().isNotEmpty) await t.tap(find.text('go'));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final watching = await _perSecond(t, 3);
      for (var i = 0; i < 200; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final resting = await _perSecond(t, 3);
      // ignore: avoid_print
      print('HEAT ${p.key.padRight(18)} watching ${watching.toStringAsFixed(0)}/s, resting ${resting.toStringAsFixed(0)}/s');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 21));
      FlutterError.onError = old;
      if (held) return;
      // the few quick loops tick 60 times, everything else 30
      expect(watching, lessThan(70));
      expect(resting, lessThan(3));
    });
  }
}

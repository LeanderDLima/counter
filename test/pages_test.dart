// Every main page has to open cleanly: no crash and nothing running off the
// edge, on a small phone, a normal one, and with Bigger text on.
//
// SHOTS=/some/folder flutter test test/pages_test.dart also saves pictures.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:counter/add_card.dart';
import 'package:counter/card_menu.dart';
import 'package:counter/card_view.dart';
import 'package:counter/demo.dart';
import 'package:counter/home.dart';
import 'package:counter/onboarding.dart';
import 'package:counter/search.dart' show SearchActions;
import 'package:counter/settings.dart';
import 'package:counter/seats.dart';
import 'package:counter/sharepic.dart';
import 'package:counter/statement.dart';
import 'package:counter/fullscreen.dart';
import 'package:counter/stats.dart';
import 'package:counter/store.dart';
import 'package:counter/theme.dart';
import 'package:counter/tickets.dart';
import 'package:counter/today.dart';
import 'package:counter/widgets.dart' show say;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fonts.dart';

final _shots = Platform.environment['SHOTS'];

Future<Store> _wallet({bool big = false, bool empty = false}) async {
  SharedPreferences.setMockInitialValues({});
  final s = await Store.load();
  if (!empty) await seedDemo(s);
  s.settings['motion'] = false;
  s.settings['tilt'] = false;
  s.settings['sounds'] = false;
  s.settings['bigText'] = big;
  return s;
}

final _act = SearchActions(
    openCard: (_) {}, goTab: (_) {}, addCard: ({type, scan = false}) {}, copyCsv: () {}, command: (_) {});

/// A page with one button that opens something on top of the Cards tab.
Widget _over(Store s, void Function(BuildContext) open) => Scaffold(
    floatingActionButton: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('go'))),
    body: CardsPage(store: s, act: _act, onSearch: ({type}) {}, onVault: () {}));

void main() {
  setUpAll(loadFonts);

  const sizes = {
    'small': (Size(320, 640), 1.0),
    'normal': (Size(411, 914), 1.0),
    'big text': (Size(360, 780), 1.18),
  };

  final pages = <String, Widget Function(Store)>{
    'home': (s) => HomeShell(store: s),
    for (final l in ['data', 'minimal', 'grid', 'stack'])
      'cards $l': (s) {
        s.settings['layout'] = l;
        return Scaffold(body: CardsPage(store: s, act: _act, onSearch: ({type}) {}, onVault: () {}));
      },
    'message': (s) => _over(s, (c) => say(c, '> NESTO DELETED.', undo: () {})),
    'delete dialog': (s) => _over(s, (c) => confirmDelete(c, 'Dubai Public Library')),
    'text dialog': (s) => _over(s, (c) => textDialog(c, 'THEIR TICKET NUMBER', 'e.g. VX-48214')),
    'card menu': (s) => _over(s, (c) => showCardMenu(c, s, s.cards.first)),
    'today': (s) => Scaffold(body: TodayPage(store: s, onSearch: () {}, onAdd: () {})),
    'tickets': (s) => Scaffold(body: TicketsPage(store: s)),
    'stats': (s) => Scaffold(body: StatsPage(store: s)),
    'settings': (s) => Scaffold(body: SettingsPage(store: s, act: _act)),
    'power user': (s) => SettingsPage(store: s, act: _act, power: true),
    'member': (s) => ProfilePage(store: s),
    'member looks': (s) => ProfilePage(store: s),
    'archived': (s) => ArchivedPage(store: s),
    'usage': (s) => UsageLogPage(store: s),
    'arrange': (s) => ArrangeCardsPage(store: s),
    'add': (s) => AddCardPage(store: s),
    'year': (s) => Builder(
        builder: (c) => TextButton(onPressed: () => openYear(c, s), child: const Text('go'))),
    'group code': (s) => Builder(
        builder: (c) => TextButton(
            onPressed: () => openFullCode(c, s, s.all.firstWhere((x) => codesOf(x).length > 1), person: 1),
            child: const Text('go'))),
    'edit group ticket': (s) => AddCardPage(store: s, editing: s.all.firstWhere((x) => codesOf(x).length > 1)),
    'onboarding': (s) => Onboarding(store: s, onDone: (_) {}),
  };

  Future<void> open(WidgetTester t, String label, Size size, double text, Widget page, Store s, {List<String> then = const []}) async {
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = size * 2;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    final problems = <String>{};
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      // which line of ours it came from
      final where = RegExp(r'lib/\w+\.dart:\d+').firstMatch(d.toString())?.group(0) ??
          RegExp(r'\(package:counter/(\w+\.dart:\d+)').firstMatch('${d.stack}')?.group(1);
      problems.add('$where: ${d.exceptionAsString().split('\n').first}');
    };
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(s.tint),
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)), child: child!),
        home: page,
      ),
    ));
    if (label.startsWith('member looks')) {
      final list = t.stateList<ScrollableState>(find.byType(Scrollable)).firstWhere(
          (x) => x.position.axis == Axis.vertical && x.position.maxScrollExtent > 0);
      list.position.jumpTo(list.position.maxScrollExtent);
      await t.pump();
      await t.tap(find.text('MORE LOOKS'), warnIfMissed: false);
      await t.pump();
      list.position.jumpTo(0);
    }
    if (label.startsWith('edit group')) {
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('DETAILS'));
      await t.pump(const Duration(seconds: 1));
    }
    Future<void> shot(String n) async {
      if (_shots == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$_shots/${label.replaceAll(' ', '_')}_$n.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    if (find.text('go').evaluate().isNotEmpty) await t.tap(find.text('go'));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
    await shot('0');
    // all the way down, a screen at a time
    final lists = find.byType(Scrollable);
    for (var i = 1; i <= 14 && lists.evaluate().isNotEmpty; i++) {
      final st = t
          .stateList<ScrollableState>(lists)
          .where((x) => x.position.axis == Axis.vertical && x.position.maxScrollExtent > 0)
          .firstOrNull;
      if (st == null || st.position.pixels >= st.position.maxScrollExtent) break;
      st.position.jumpTo(
          (st.position.pixels + size.height * 0.7).clamp(0, st.position.maxScrollExtent).toDouble());
      await t.pump(const Duration(milliseconds: 400));
      await shot('$i');
    }
    for (final (i, tap) in then.indexed) {
      await t.tap(find.text(tap).first);
      for (var k = 0; k < 4; k++) {
        await t.pump(const Duration(milliseconds: 250));
      }
      await shot('tap$i');
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    FlutterError.onError = old;
    expect(problems, isEmpty, reason: label);
  }

  for (final size in sizes.entries) {
    for (final p in pages.entries) {
      testWidgets('${p.key}, ${size.key}', (t) async {
        final s = (await t.runAsync(() => _wallet(big: size.value.$2 > 1)))!;
        await open(t, '${p.key} ${size.key}', size.value.$1, size.value.$2, p.value(s), s);
      });
    }
    testWidgets('every kind of card, ${size.key}', (t) async {
      final s = (await t.runAsync(() => _wallet(big: size.value.$2 > 1)))!;
      final kinds = <String>{};
      for (final c in [...s.all]) {
        if (!kinds.add(c.type)) continue;
        await open(t, 'card ${c.type} ${size.key}', size.value.$1, size.value.$2,
            CardView(store: s, cardId: c.id), s);
      }
    });
    testWidgets('ticket pictures, ${size.key}', (t) async {
      final s = (await t.runAsync(() => _wallet(big: size.value.$2 > 1)))!;
      for (final (n, c) in s.all.where((c) => c.type == 'ticket').indexed) {
        await open(t, 'picture $n ${size.key}', size.value.$1, size.value.$2, ticketPicture(s, c), s, then: ['POSTER', 'RECEIPT', 'SQUARE', 'TICKET', 'POSTER']);
        if (n == 3) break;
      }
      await open(t, 'year picture ${size.key}', size.value.$1, size.value.$2, pages['year']!(s), s, then: ['Share as a picture', 'NUMBERS', 'NAMES']);
    });
    testWidgets('an empty wallet, ${size.key}', (t) async {
      final s = (await t.runAsync(() => _wallet(empty: true, big: size.value.$2 > 1)))!;
      for (final k in ['home', 'today', 'tickets', 'stats']) {
        await open(t, 'empty $k ${size.key}', size.value.$1, size.value.$2, pages[k]!(s), s);
      }
    });
  }
}

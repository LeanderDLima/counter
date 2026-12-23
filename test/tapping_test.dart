// Small things that broke quietly before: a button that did nothing, a
// setting the grid ignored, and a filter that left you on an empty page.
import 'package:counter/add_card.dart';
import 'package:counter/card_face.dart';
import 'package:counter/home.dart';
import 'package:counter/search.dart' show SearchActions;
import 'package:counter/store.dart';
import 'package:counter/theme.dart';
import 'package:counter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fonts.dart';

CardItem _card(String id, String type, String name) => CardItem(
    id: id, type: type, name: name, code: '10002000$id', format: 'code128', color: 0xFFE5484D, created: 1);

/// Two made-up cards: a points card and a gift card.
Future<Store> _store(WidgetTester t, {String layout = 'data'}) async => (await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final s = await Store.load();
      s.settings['motion'] = false;
      s.settings['tilt'] = false;
      s.settings['sounds'] = false;
      s.settings['layout'] = layout;
      await s.upsert(_card('1', 'points', 'Test Points'));
      await s.upsert(_card('2', 'gift', 'Test Gift'));
      return s;
    }))!;

Future<void> _show(WidgetTester t, Store s, Widget page) async {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = const Size(411, 914) * 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(s.tint), home: page));
  await _settle(t);
}

// some things on these pages never stop moving, so pumpAndSettle can't be used
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _close(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 6));
}

Widget _cards(Store s) => Scaffold(
    body: CardsPage(
        store: s,
        act: SearchActions(
            openCard: (_) {}, goTab: (_) {}, addCard: ({type, scan = false}) {}, copyCsv: () {}, command: (_) {}),
        onSearch: ({type}) {},
        onVault: () {}));

void main() {
  setUpAll(loadFonts);

  testWidgets('TYPE IT brings up the keyboard', (t) async {
    final s = await _store(t);
    await _show(t, s, AddCardPage(store: s, type: 'points'));
    expect(t.testTextInput.isVisible, isFalse);
    await t.tap(find.text('TYPE IT'));
    await _settle(t);
    expect(t.testTextInput.isVisible, isTrue);
    await _close(t);
  });

  for (final on in [true, false]) {
    testWidgets('grid: opening a card counts only if you want it to ($on)', (t) async {
      final s = await _store(t, layout: 'grid');
      s.settings['countOnOpen'] = on;
      await _show(t, s, _cards(s));
      await t.tap(find.byType(CardFace).first);
      await _settle(t);
      expect(s.all.any((c) => c.lastUsed != null), on);
      await _close(t);
    });
  }

  testWidgets('deleting the last card in a filter goes back to all cards', (t) async {
    final s = await _store(t);
    await _show(t, s, _cards(s));
    await t.tap(find.text('GIFT CARDS').first);
    await _settle(t);
    expect(find.text('Test Points'), findsNothing);
    await t.runAsync(() => s.delete('2', keepFiles: true));
    await _settle(t);
    expect(find.text('Test Points'), findsOneWidget);
    await _close(t);
  });

  testWidgets('tapping the code in the list opens it full screen', (t) async {
    final s = await _store(t);
    await _show(t, s, _cards(s));
    await t.tap(find.text('Test Gift'));
    await _settle(t);
    await t.tap(find.byType(BarcodeView).first);
    await _settle(t);
    expect(find.textContaining('TAP ANYWHERE ELSE TO CLOSE'), findsOneWidget);
    await _close(t);
  });
}

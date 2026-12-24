// The things that make COUNTER feel like one app, checked so they don't drift
// apart again.
import 'dart:io';

import 'package:counter/fullscreen.dart';
import 'package:counter/store.dart';
import 'package:counter/theme.dart';
import 'package:counter/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fonts.dart';

Future<Store> _store(WidgetTester t, {required bool motion}) async => (await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      final s = await Store.load();
      await s.put('motion', motion);
      await s.put('sounds', false);
      return s;
    }))!;

void main() {
  setUpAll(loadFonts);
  tearDown(() => motionOn = true);

  test('messages only go through say()', () {
    for (final f in Directory('lib').listSync().whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('widgets.dart')) continue;
      expect(f.readAsStringSync().contains('showSnackBar'), isFalse, reason: f.path);
    }
  });

  for (final motion in [true, false]) {
    testWidgets('pages and full-screen codes ${motion ? 'move' : 'just open'} with Animations ${motion ? 'on' : 'off'}',
        (t) async {
      final s = await _store(t, motion: motion);
      final c = CardItem(
          id: '1', type: 'points', name: 'Test', code: '10002000', format: 'code128', color: 0xFFE5484D, created: 1);
      final ways = <void Function(BuildContext)>[
        (x) => Navigator.of(x).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('page')))),
        (x) => openFullCode(x, s, c),
      ];
      for (final open in ways) {
        await t.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: buildTheme(s.tint),
          home: Builder(builder: (x) => TextButton(onPressed: () => open(x), child: const Text('go'))),
        ));
        await t.tap(find.text('go'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 20));
        final route = ModalRoute.of(t.element(find.byType(Scaffold).last))!;
        expect(route.animation!.isCompleted, !motion);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 6));
      }
    });
  }

  testWidgets('a message can be undone, and goes away by itself', (t) async {
    var undone = false;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(Colors.red),
      home: Scaffold(
        body: Builder(
            builder: (x) => TextButton(
                onPressed: () => say(x, '> TEST DELETED.', undo: () => undone = true), child: const Text('go'))),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(undone, isTrue);
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('> TEST DELETED.'), findsNothing);
  });
}

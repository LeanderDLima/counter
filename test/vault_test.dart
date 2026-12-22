// Pictures live in their own files; saving and loading must give back exactly
// what went in, and a missing picture must never break a card.
import 'dart:convert';
import 'dart:io';

import 'package:counter/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('counter_vault_');
    Vault.useFolderForTests(dir);
  });

  tearDown(() {
    Vault.useFolderForTests(null);
    dir.deleteSync(recursive: true);
  });

  final picture = 'data:image/png;base64,${'A' * 5000}';

  test('big pictures go to files and come back exactly', () {
    final data = {'photo': picture, 'name': 'Nesto', 'list': [picture, 'small']};
    final saved = Vault.out(data) as Map;
    expect(saved['photo'], startsWith('@pic:'));
    expect(saved['name'], 'Nesto');
    expect(dir.listSync().length, 1); // the same picture is stored once
    expect(Vault.back(saved), data);
  });

  test('small strings stay in the save', () {
    expect(Vault.out('just text'), 'just text');
  });

  test('a missing picture file is dropped, the rest of the card survives', () {
    final saved = Vault.out({'photo': picture, 'name': 'Nesto'}) as Map;
    for (final f in dir.listSync()) {
      f.deleteSync();
    }
    final back = Vault.back(saved) as Map;
    expect(back['name'], 'Nesto');
    expect(back.containsKey('photo'), isFalse);
  });

  test('without a folder, pictures stay inside the save', () {
    Vault.useFolderForTests(null);
    expect(Vault.out(picture), picture);
  });

  // The bug that made card pictures vanish after a few days: about half of all
  // names start with a minus, and the clean-up didn't recognise those.
  test('the clean-up never touches a picture a card still uses', () async {
    final data = {for (var i = 0; i < 40; i++) 'p$i': 'picture $i ${'x' * 3000}'};
    final saved = Vault.out(data);
    final old = DateTime.now().subtract(const Duration(days: 5));
    for (final f in dir.listSync().whereType<File>()) {
      f.setLastModifiedSync(old);
    }
    await Vault.sweep(jsonEncode(saved));
    Vault.useFolderForTests(dir); // a fresh start of the app
    expect(Vault.back(saved), data);
  });

  test('an unused picture waits in the bin, and comes back if it is needed', () async {
    final saved = Vault.out({'photo': picture});
    final name = (saved as Map)['photo'].toString().substring(5);
    File('${dir.path}/$name').setLastModifiedSync(DateTime.now().subtract(const Duration(days: 5)));
    Vault.useFolderForTests(dir);
    await Vault.sweep('[]'); // nothing seems to use it
    expect(File('${dir.path}/$name').existsSync(), isFalse);
    expect(File('${dir.path}/bin/$name').existsSync(), isTrue);
    expect(Vault.back(saved), {'photo': picture});
  });

  test('the bin is emptied after a month', () async {
    final old = File('${dir.path}/bin/ab-3000')..createSync(recursive: true);
    old.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 40)));
    await Vault.sweep('[]');
    expect(old.existsSync(), isFalse);
  });

  test('a picture that could not be read returns once the file does', () {
    final saved = Vault.out({'photo': picture, 'name': 'Nesto'});
    Vault.useFolderForTests(null); // the folder is out of reach this time
    final without = Vault.back(saved);
    Vault.useFolderForTests(dir);
    final again = Vault.back(jsonDecode(jsonEncode(Vault.out(without))));
    expect(again, {'photo': picture, 'name': 'Nesto'});
  });

  test('a backup fills in lost pictures and changes nothing else', () {
    final now = {'note': 'new', 'bg': 'B' * 3000, 'mine': [{'k': 'img'}]};
    final old = {'note': 'old', 'bg': 'C' * 3000, 'chip': picture, 'mine': [{'k': 'img', 'b': picture}]};
    expect(fillPictures(now, old), 2);
    expect(now, {'note': 'new', 'bg': 'B' * 3000, 'chip': picture, 'mine': [{'k': 'img', 'b': picture}]});
  });
}

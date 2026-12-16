// Pictures live in their own files; saving and loading must give back exactly
// what went in, and a missing picture must never break a card.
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
    expect(Vault.back(saved), {'name': 'Nesto'});
  });

  test('without a folder, pictures stay inside the save', () {
    Vault.useFolderForTests(null);
    expect(Vault.out(picture), picture);
  });
}

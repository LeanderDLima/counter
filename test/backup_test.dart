// Backups and imports: a wallet must survive leaving the phone and coming back.
import 'dart:convert';
import 'dart:typed_data';

import 'package:counter/backup.dart';
import 'package:counter/scan.dart';
import 'package:counter/store.dart';
import 'package:flutter_test/flutter_test.dart';

CardItem sample() => CardItem(
      id: 'c1',
      type: 'points',
      name: 'Nesto',
      code: '1234 5678',
      format: 'code128',
      color: 0xFFE31E24,
      note: 'my note',
      data: {'points': 120, 'reminders': [{'id': 'r1', 'at': 1, 'repeat': 'month', 'note': 'x'}]},
      log: [1, 2, 3],
      uses: 3,
      created: 1700000000000,
    );

void main() {
  test('a card survives a round trip through JSON unchanged', () {
    final c = sample();
    final back = CardItem.fromJson(
        jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
    expect(back.toJson(), c.toJson());
  });

  test('an encrypted backup opens with the right password', () async {
    final json = jsonEncode({'cards': [sample().toJson()]});
    final file = await encryptBackup(json, 'correct horse');
    expect(isCounterFile(file), isTrue);
    expect(isEncryptedCounter(file), isTrue);
    expect(await decryptBackup(file, 'correct horse'), json);
  });

  test('an encrypted backup refuses the wrong password', () async {
    final file = await encryptBackup('{"cards":[]}', 'right');
    await expectLater(decryptBackup(file, 'wrong'), throwsA(anything));
  });

  test('a plain backup reads back exactly', () {
    final json = jsonEncode({'cards': [sample().toJson()]});
    final file = plainCounter(json);
    expect(isCounterFile(file), isTrue);
    expect(isEncryptedCounter(file), isFalse);
    expect(readPlainCounter(file), json);
  });

  test('random files are not mistaken for backups or PDFs', () {
    final junk = Uint8List.fromList(utf8.encode('hello world, not a backup'));
    expect(isCounterFile(junk), isFalse);
    expect(isPdf(junk), isFalse);
    expect(isPdf(Uint8List.fromList(utf8.encode('%PDF-1.7 ...'))), isTrue);
  });

  test('a Catima export becomes cards', () {
    const csv = '2.0\n\n_id,name\n1,Group\n\n'
        '_id,store,note,validfrom,expiry,balance,balancetype,cardid,barcodeid,barcodetype,headercolor,starstatus,lastused,archive\n'
        '1,Carrefour,hello,,,0,,9876543210,,CODE_128,-16776961,0,,0\n'
        '2,Gift shop,,,,25.5,,111,222,QR_CODE,,0,,0\n';
    var n = 0;
    final cards = importCatimaCsv(csv, () => 'id${n++}');
    expect(cards.length, 2);
    expect(cards[0].name, 'Carrefour');
    expect(cards[0].code, '9876543210');
    expect(cards[0].type, 'points');
    expect(cards[1].type, 'gift');
    expect(cards[1].code, '222');
    expect(cards[1].data['balance'], 25.5);
  });
}

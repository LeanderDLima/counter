import 'dart:convert';
import 'dart:isolate';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'files.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Encrypted backup: one file, locked with a password only you know.
// AES-256-GCM, key from PBKDF2-SHA256. Nothing leaves the phone unless you
// save the file somewhere yourself.
// ---------------------------------------------------------------------------

const _magic = 'CNTR1'; // encrypted
const _plain = 'CNTR0'; // not encrypted (gzip JSON)

bool isCounterFile(Uint8List b) {
  if (b.length < 6) return false;
  final h = ascii.decode(b.sublist(0, 5), allowInvalid: true);
  return h == _magic || h == _plain;
}

bool isEncryptedCounter(Uint8List b) =>
    b.length > 5 && ascii.decode(b.sublist(0, 5), allowInvalid: true) == _magic;

Uint8List plainCounter(String json) =>
    Uint8List.fromList([...ascii.encode(_plain), ...GZipEncoder().encodeBytes(utf8.encode(json))]);

String readPlainCounter(Uint8List b) => utf8.decode(GZipDecoder().decodeBytes(b.sublist(5)));

/// Everything, packed, for the automatic backups.
Future<Map<String, dynamic>> packEverything(Store store) => _pack(store, store.all);

/// The backup map plus attached files, for one card or all of them.
Future<Map<String, dynamic>> _pack(Store store, List<CardItem> cards, {bool everything = true}) async {
  final b = everything
      ? store.toBackup()
      : <String, dynamic>{'app': 'COUNTER', 'v': 1, 'cards': cards.map((c) => c.toJson()).toList()};
  final blobs = <String, String>{};
  for (final c in cards) {
    final paths = <String>[
      for (final f in filesOf(c)) f['path'] as String,
      if (c.s('logo').isNotEmpty) c.s('logo'),
    ];
    for (final p in paths) {
      final f = File(p);
      if (await f.exists()) blobs[p] = base64Encode(await f.readAsBytes());
    }
  }
  b['blobs'] = blobs;
  return b;
}
const _iterations = 60000;

Uint8List _random(int n) {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
}

// The key stretching below is deliberately slow (60,000 rounds). It runs on a
// separate thread so the screen keeps moving, which matters on older phones.
Future<Uint8List> encryptBackup(String json, String password) =>
    Isolate.run(() => _encrypt(json, password));

Future<String> decryptBackup(Uint8List bytes, String password) =>
    Isolate.run(() => _decrypt(bytes, password));

Future<Uint8List> _encrypt(String json, String password) async {
  final salt = _random(16);
  final key = await Pbkdf2.hmacSha256(iterations: _iterations, bits: 256)
      .deriveKeyFromPassword(password: password, nonce: salt);
  final box = await AesGcm.with256bits().encrypt(utf8.encode(json), secretKey: key);
  return Uint8List.fromList([...ascii.encode(_magic), ...salt, ...box.concatenation()]);
}

/// Returns the JSON, or throws if the password is wrong or the file isn't ours.
Future<String> _decrypt(Uint8List bytes, String password) async {
  if (bytes.length < 5 + 16 + 12 + 16 || ascii.decode(bytes.sublist(0, 5), allowInvalid: true) != _magic) {
    throw const FormatException('Not a COUNTER backup');
  }
  final salt = bytes.sublist(5, 21);
  final key = await Pbkdf2.hmacSha256(iterations: _iterations, bits: 256)
      .deriveKeyFromPassword(password: password, nonce: salt);
  final box = SecretBox.fromConcatenation(bytes.sublist(21), nonceLength: 12, macLength: 16);
  final clear = await AesGcm.with256bits().decrypt(box, secretKey: key);
  return utf8.decode(clear);
}

Future<String?> _password(BuildContext context, {required bool confirm}) {
  final a = TextEditingController(), b = TextEditingController();
  String? err;
  return showDialog<String>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: Text(confirm ? 'LOCK YOUR BACKUP' : 'UNLOCK BACKUP', style: pixel(13)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
              confirm
                  ? 'Pick a password. Without it the backup can\'t be opened, by anyone, including you.'
                  : 'The password you chose when you made the backup.',
              style: ui(14, color: Pal.muted, height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            controller: a,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(labelText: 'PASSWORD', errorText: err),
          ),
          if (confirm)
            TextField(
              controller: b,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'AGAIN'),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (confirm && a.text.length < 6) {
                set(() => err = 'At least 6 characters');
                return;
              }
              if (confirm && a.text != b.text) {
                set(() => err = "They don't match");
                return;
              }
              Navigator.pop(d, a.text);
            },
            child: Text(confirm ? 'Lock it' : 'Unlock'),
          ),
        ],
      ),
    ),
  );
}

Future<T> _busy<T>(BuildContext context, String label, Future<T> Function() work) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (d) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: TermLine(label, size: 24),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

void _say(BuildContext context, String m) {
  if (!context.mounted) return;
  if (m.startsWith('>')) {
    say(context, m);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }
}

Future<Uint8List?> _pickBytes() async {
  final l = await FilePicker.pickFiles();
  if (l.isEmpty) return null;
  return l.first.xFile.readAsBytes();
}

/// Asks for an optional password. Returns null if cancelled, '' for none.
Future<String?> _exportPassword(BuildContext context) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('EXPORT .COUNTER', style: pixel(13)),
      content: Text(
          'Lock it with a password? Locked files can only be opened with it. '
          'Unlocked files are fine for moving to a new phone you control.',
          style: ui(14, color: Pal.muted, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, 'none'), child: const Text('No password')),
        FilledButton(onPressed: () => Navigator.pop(d, 'lock'), child: const Text('Lock it')),
      ],
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (choice == 'none') return '';
  return _password(context, confirm: true);
}

/// What goes into an export. Everything starts switched on.
Future<Set<String>?> _exportWhat(BuildContext context, Store store) {
  final pick = {'cards', 'tickets', 'settings'};
  final nCards = store.all.where((c) => c.type != 'ticket').length;
  final nTickets = store.all.where((c) => c.type == 'ticket').length;
  return showDialog<Set<String>>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        Widget row(String key, String title, String sub) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: pick.contains(key),
              onChanged: (v) => set(() => v ? pick.add(key) : pick.remove(key)),
              title: Text(title, style: ui(15, weight: FontWeight.w700)),
              subtitle: Text(sub, style: pixel(8, color: Pal.muted)),
            );
        return AlertDialog(
          title: Text('WHAT TO EXPORT', style: pixel(13)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            row('cards', 'Cards', '$nCards CARDS, WITH THEIR FILES'),
            row('tickets', 'Tickets', '$nTickets TICKETS, KEPT ONES INCLUDED'),
            row('settings', 'Settings', 'YOUR SETTINGS AND MEMBER CARD'),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(
              onPressed: pick.isEmpty ? null : () => Navigator.pop(d, {...pick}),
              child: const Text('Next'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> runBackup(BuildContext context, Store store) async {
  final what = await _exportWhat(context, store);
  if (what == null || !context.mounted) return;
  final pw = await _exportPassword(context);
  if (pw == null || !context.mounted) return;
  try {
    final nCards = store.all.where((c) => c.type != 'ticket' && what.contains('cards')).length;
    final nTickets = store.all.where((c) => c.type == 'ticket' && what.contains('tickets')).length;
    final bytes = await _busy(context, pw.isEmpty ? '> PACKING…' : '> SEALING…', () async {
      final chosen = store.all
          .where((c) => c.type == 'ticket' ? what.contains('tickets') : what.contains('cards'))
          .toList();
      final packed = await _pack(store, chosen);
      packed['cards'] = chosen.map((c) => c.toJson()).toList();
      if (!what.contains('settings')) {
        packed.remove('settings');
        packed.remove('profile');
      }
      final json = jsonEncode(packed);
      return pw.isEmpty ? plainCounter(json) : await encryptBackup(json, pw);
    });
    final now = DateTime.now();
    final uri = await FilePicker.saveFile(
      fileName: 'COUNTER-${now.year}-${two(now.month)}-${two(now.day)}.counter',
      bytes: bytes,
    );
    if (uri != null) store.put('lastBackupAt', DateTime.now().millisecondsSinceEpoch);
    if (uri != null && context.mounted) {
      _say(context,
          '> SAVED · $nCards CARDS · $nTickets TICKETS${pw.isEmpty ? '' : '\n> SEALED. KEEP THE PASSWORD SAFE.'}');
    }
  } catch (e) {
    if (context.mounted) _say(context, '> COULDN\'T SAVE THE BACKUP. YOUR CARDS ARE FINE. TRY AGAIN.');
  }
}

/// One card as a .counter file, sent with any app (WhatsApp, email…).
Future<void> shareCardFile(BuildContext context, Store store, CardItem c) async {
  try {
    final json = jsonEncode(await _pack(store, [c], everything: false));
    final dir = await getTemporaryDirectory();
    final safe = c.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
    final f = File('${dir.path}/${safe.isEmpty ? 'card' : safe}.counter');
    await f.writeAsBytes(plainCounter(json));
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'application/octet-stream')],
      text: 'A ${c.name} card for COUNTER. Open it with COUNTER to add it.',
    ));
  } catch (_) {
    if (context.mounted) _say(context, 'COULD NOT SHARE THAT CARD');
  }
}

Future<void> runRestore(BuildContext context, Store store) async {
  final bytes = await _pickBytes();
  if (bytes == null || !context.mounted) return;
  await importCounterBytes(context, store, bytes);
}

/// Pictures only, from an older .counter backup: fills in the ones a card has
/// lost and leaves everything else exactly as it is now.
Future<void> runPictureRescue(BuildContext context, Store store) async {
  final bytes = await _pickBytes();
  if (bytes == null || !context.mounted) return;
  if (!isCounterFile(bytes)) {
    _say(context, '> THAT ISN\'T A .COUNTER FILE.');
    return;
  }
  String? pw;
  if (isEncryptedCounter(bytes)) {
    pw = await _password(context, confirm: false);
    if (pw == null || !context.mounted) return;
  }
  try {
    final n = await _busy(context, '> LOOKING FOR PICTURES…', () async {
      final json = pw == null ? readPlainCounter(bytes) : await decryptBackup(bytes, pw);
      return store.fillPicturesFrom(jsonDecode(json) as Map<String, dynamic>);
    });
    if (context.mounted) {
      _say(context, n == 0 ? '> NOTHING MISSING THAT THIS BACKUP HAS.' : '> $n ${n == 1 ? 'PICTURE' : 'PICTURES'} BACK.');
    }
  } on SecretBoxAuthenticationError {
    if (context.mounted) _say(context, '> WRONG PASSWORD.');
  } catch (_) {
    if (context.mounted) _say(context, '> COULDN\'T OPEN THAT FILE. NOTHING CHANGED.');
  }
}

/// Puts the files inside a backup onto the phone and points its cards at them.
Future<void> _unpackFiles(Map<String, dynamic> b, bool Function(CardItem) wanted) async {
  final blobs = b['blobs'] is Map ? Map<String, dynamic>.from(b['blobs'] as Map) : <String, dynamic>{};
  final list = b['cards'];
  if (list is! List) return;
  for (final e in list) {
    if (e is! Map) continue;
    final data = e['data'];
    if (data is! Map || !wanted(CardItem.fromJson(Map<String, dynamic>.from(e)))) continue;
    final id = e['id'].toString();
    final files = data['files'];
    if (files is List) {
      final out = <Map<String, dynamic>>[];
      for (final f in files.whereType<Map>()) {
        final blob = blobs[f['path']];
        if (blob is String) {
          out.add(await saveCardFile(id, (f['name'] ?? 'file').toString(), base64Decode(blob)));
        }
      }
      data['files'] = out;
    }
    final logo = data['logo'];
    if (logo is String && blobs[logo] is String) {
      final r = await saveCardFile(id, 'logo.png', base64Decode(blobs[logo] as String));
      data['logo'] = r['path'];
    } else {
      data.remove('logo');
    }
  }
}

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// Add to the wallet, or make the wallet match the file? Null if they back out.
Future<String?> _addOrReplace(BuildContext context, Store store, Map<String, dynamic> b) {
  final cards = Store.cardsIn(b);
  final tickets = cards.where((c) => c.type == 'ticket').length;
  final fresh = cards.where((c) => !store.hasCard(c)).length;
  // what replacing would take off this phone
  final gone = store.all.where((c) => !cards.any((x) => x.id == c.id)).toList();
  final has = [_count(cards.length - tickets, 'card'), _count(tickets, 'ticket')].join(' and ');
  Widget choice(BuildContext s, IconData i, String t, String sub, VoidCallback onTap) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        leading: Icon(i, color: store.tint),
        title: Text(t, style: ui(17, weight: FontWeight.w700)),
        subtitle: Text(sub, style: ui(14, color: Pal.muted, height: 1.35)),
        onTap: onTap,
      );
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('OPENING A BACKUP', style: pixel(12, color: store.tint)),
              const SizedBox(height: 6),
              Text('It has $has.', style: ui(15, color: Pal.muted)),
            ]),
          ),
          choice(
              s,
              Icons.library_add_outlined,
              'Add to my wallet',
              fresh == 0
                  ? 'You already have everything in it, so nothing would change'
                  : 'Adds ${fresh == cards.length ? 'all of them' : 'the $fresh you don\'t have'}. Your cards and settings stay as they are',
              () => Navigator.pop(s, 'add')),
          choice(
              s,
              Icons.restore_page_outlined,
              'Replace my wallet',
              'This phone goes back to exactly what\'s in the backup',
              () async {
                final yes = await showDialog<bool>(
                  context: s,
                  builder: (d) => AlertDialog(
                    title: Text('REPLACE YOUR WALLET?', style: pixel(13)),
                    content: Text(
                        [
                          if (gone.isNotEmpty)
                            '${_count(gone.length, 'card')} or tickets on this phone '
                                '${gone.length == 1 ? 'isn\'t' : 'aren\'t'} in the backup and will go: '
                                '${gone.take(3).map((c) => c.data['vault'] == true ? 'a hidden card' : c.name).join(', ')}'
                                '${gone.length > 3 ? ' and ${gone.length - 3} more' : ''}.',
                          'Changes you made since the backup are lost'
                              '${b['settings'] is Map ? ', and your settings go back too' : ''}.',
                        ].join('\n\n'),
                        style: ui(15, color: Pal.muted, height: 1.4)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                      TextButton(
                          onPressed: () => Navigator.pop(d, true),
                          child: Text('Replace', style: ui(15, color: Pal.warn))),
                    ],
                  ),
                );
                if (yes == true && s.mounted) Navigator.pop(s, 'replace');
              }),
          const SizedBox(height: 10),
        ]),
      ),
    ),
  );
}

/// Opens a .counter file: everything, or a single shared card.
Future<void> importCounterBytes(BuildContext context, Store store, Uint8List bytes) async {
  if (!isCounterFile(bytes)) {
    _say(context, '> THAT ISN\'T A .COUNTER FILE.');
    return;
  }
  String? pw;
  if (isEncryptedCounter(bytes)) {
    pw = await _password(context, confirm: false);
    if (pw == null || !context.mounted) return;
  }
  try {
    final b = await _busy(context, pw == null ? '> OPENING…' : '> UNSEALING…', () async {
      final json = pw == null ? readPlainCounter(bytes) : await decryptBackup(bytes, pw);
      return jsonDecode(json) as Map<String, dynamic>;
    });
    if (!context.mounted) return;
    final cards = Store.cardsIn(b);
    // one card someone sent: just add it. An empty wallet has nothing to lose.
    final single = b['settings'] is! Map && b['profile'] is! Map && cards.length == 1;
    final how = single
        ? 'add'
        : store.all.isEmpty
            ? 'replace'
            : await _addOrReplace(context, store, b);
    if (how == null || !context.mounted) return;
    if (how == 'add') {
      final n = await _busy(context, '> ADDING…', () async {
        await _unpackFiles(b, (c) => !store.hasCard(c));
        return store.addMissing(b);
      });
      if (context.mounted) {
        _say(context,
            n == 0 ? '> ALREADY IN YOUR WALLET. NOTHING CHANGED.' : '> ADDED ${_count(n, 'card').toUpperCase()}.');
      }
      return;
    }
    // the wallet as it is now, in case this was the wrong file
    final before = store.all.isEmpty ? null : jsonEncode(store.toBackup());
    final had = {for (final c in store.all) c.id};
    final n = await _busy(context, '> RESTORING…', () async {
      await _unpackFiles(b, (_) => true);
      return store.restore(b);
    });
    // files of cards that are gone wait until the undo is over
    Future<void>.delayed(const Duration(seconds: 20), () {
      for (final id in had) {
        if (store.byId(id) == null) deleteCardFiles(id);
      }
    });
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 10),
      persist: false,
      content: Text('> RESTORED ${_count(n, 'card').toUpperCase()}.', style: mono(18, color: Pal.ink)),
      action: before == null
          ? null
          : SnackBarAction(
              label: 'UNDO',
              textColor: store.tint,
              onPressed: () => store.restore(jsonDecode(before) as Map<String, dynamic>)),
    ));
  } on SecretBoxAuthenticationError {
    if (context.mounted) _say(context, '> WRONG PASSWORD.');
  } catch (_) {
    if (context.mounted) _say(context, '> COULDN\'T OPEN THAT FILE. NOTHING CHANGED.');
  }
}

// ---------------------------------------------------------------------------
// Import from Catima (export zip or catima.csv) and wallet passes (.pkpass)
// ---------------------------------------------------------------------------

/// Minimal CSV reader: quotes, escaped quotes, newlines inside quotes.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (q) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

String _formatFromCatima(String t) {
  switch (t.toUpperCase()) {
    case 'QR_CODE':
      return 'qr';
    case 'EAN_13':
      return 'ean13';
    case 'EAN_8':
      return 'ean8';
    case 'UPC_A':
      return 'upca';
    case 'UPC_E':
      return 'upce';
    case 'CODE_39':
      return 'code39';
    case 'CODE_93':
      return 'code93';
    case 'ITF':
      return 'itf';
    case 'CODABAR':
      return 'codabar';
    case 'PDF_417':
      return 'pdf417';
    case 'AZTEC':
      return 'aztec';
    case 'DATA_MATRIX':
      return 'datamatrix';
    default:
      return 'code128';
  }
}

List<CardItem> importCatimaCsv(String text, String Function() newId) {
  final rows = parseCsv(text);
  final out = <CardItem>[];
  List<String>? head;
  for (final r in rows) {
    if (r.isEmpty || (r.length == 1 && r[0].trim().isEmpty)) {
      if (head != null && out.isNotEmpty) break;
      head = null;
      continue;
    }
    if (r.first == '_id' && r.contains('store')) {
      head = r;
      continue;
    }
    if (head == null) continue;
    String v(String k) {
      final i = head!.indexOf(k);
      return i >= 0 && i < r.length ? r[i] : '';
    }

    final code = v('cardid');
    if (code.isEmpty) continue;
    final colour = int.tryParse(v('headercolor'));
    final balance = double.tryParse(v('balance')) ?? 0;
    final expiry = int.tryParse(v('expiry'));
    final now = DateTime.now().millisecondsSinceEpoch;
    out.add(CardItem(
      id: newId(),
      type: balance > 0 ? 'gift' : 'points',
      name: v('store').isEmpty ? 'Imported card' : v('store'),
      code: v('barcodeid').isNotEmpty ? v('barcodeid') : code,
      format: _formatFromCatima(v('barcodetype')),
      color: colour == null ? 0xFFE5484D : (colour & 0xFFFFFFFF) | 0xFF000000,
      note: v('note'),
      data: {
        if (balance > 0) 'balance': balance,
        if (balance > 0) 'start': balance,
        if (expiry != null && expiry > 0) 'expiry': expiry,
        if (balance <= 0) 'points': 0,
        'pattern': 'dots',
        'imported': 'catima',
      },
      created: now,
    ));
  }
  return out;
}

int _cssColour(Object? v, int fallback) {
  final m = RegExp(r'rgb\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)').firstMatch(v?.toString() ?? '');
  if (m == null) return fallback;
  return 0xFF000000 |
      (int.parse(m.group(1)!) << 16) |
      (int.parse(m.group(2)!) << 8) |
      int.parse(m.group(3)!);
}

Future<CardItem?> importPkpass(Archive zip, String id) async {
  final pj = zip.find('pass.json');
  if (pj == null) return null;
  final j = jsonDecode(utf8.decode(pj.content, allowMalformed: true)) as Map<String, dynamic>;
  Map<String, dynamic>? bc;
  final list = j['barcodes'];
  if (list is List && list.isNotEmpty && list.first is Map) {
    bc = Map<String, dynamic>.from(list.first as Map);
  } else if (j['barcode'] is Map) {
    bc = Map<String, dynamic>.from(j['barcode'] as Map);
  }
  final fmt = (bc?['format'] ?? '').toString();
  final format = fmt.contains('QR')
      ? 'qr'
      : fmt.contains('PDF417')
          ? 'pdf417'
          : fmt.contains('Aztec')
              ? 'aztec'
              : 'code128';
  final isTicket = j['eventTicket'] != null;
  final style = (j['eventTicket'] ?? j['storeCard'] ?? j['coupon'] ?? j['generic']) as Map?;
  final fields = <String, String>{};
  if (style != null) {
    for (final group in ['headerFields', 'primaryFields', 'secondaryFields', 'auxiliaryFields']) {
      final g = style[group];
      if (g is List) {
        for (final f in g.whereType<Map>()) {
          final label = (f['label'] ?? f['key'] ?? '').toString().toLowerCase();
          fields[label] = (f['value'] ?? '').toString();
        }
      }
    }
  }
  String pick(List<String> keys) {
    for (final e in fields.entries) {
      if (keys.any((k) => e.key.contains(k))) return e.value;
    }
    return '';
  }

  final when = DateTime.tryParse((j['relevantDate'] ?? '').toString());
  final data = <String, dynamic>{'pattern': 'dots', 'imported': 'pkpass'};
  if (isTicket) {
    data['kind'] = 'event';
    if (when != null) data['when'] = when.millisecondsSinceEpoch;
    final venue = pick(['venue', 'location', 'place']);
    if (venue.isNotEmpty) data['venue'] = venue;
    final seat = pick(['seat']);
    final row = pick(['row']);
    if (seat.isNotEmpty) {
      final s = row.isNotEmpty ? '$row-$seat' : seat;
      data['seatList'] = [s];
      data['seats'] = s;
    }
    final gate = pick(['gate', 'entrance']);
    if (gate.isNotEmpty) data['gate'] = gate;
    final logo = zip.find('logo@2x.png') ?? zip.find('logo.png');
    if (logo != null) {
      final r = await saveCardFile(id, 'logo.png', logo.content);
      data['logo'] = r['path'];
    }
  } else {
    final pts = num.tryParse(pick(['points', 'balance', 'stars']).replaceAll(RegExp(r'[^0-9.]'), ''));
    if (pts != null) data['points'] = pts;
  }
  final name = (j['organizationName'] ?? j['description'] ?? 'Wallet pass').toString();
  return CardItem(
    id: id,
    type: isTicket ? 'ticket' : (j['storeCard'] != null ? 'points' : 'id'),
    name: isTicket ? (pick(['event', 'show', 'title']).isNotEmpty ? pick(['event', 'show', 'title']) : name) : name,
    code: (bc?['message'] ?? j['serialNumber'] ?? '').toString(),
    format: format,
    color: _cssColour(j['backgroundColor'], 0xFFE5484D),
    note: (j['description'] ?? '').toString(),
    data: data,
    created: DateTime.now().millisecondsSinceEpoch,
  );
}

Future<void> runImport(BuildContext context, Store store) async {
  final bytes = await _pickBytes();
  if (bytes == null || !context.mounted) return;
  try {
    final cards = <CardItem>[];
    if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      final zip = ZipDecoder().decodeBytes(bytes);
      if (zip.find('pass.json') != null) {
        final c = await importPkpass(zip, store.newId());
        if (c != null) cards.add(c);
      } else {
        for (final f in zip.files) {
          if (f.isFile && f.name.toLowerCase().endsWith('.csv')) {
            cards.addAll(importCatimaCsv(utf8.decode(f.content, allowMalformed: true), store.newId));
          }
        }
      }
    } else {
      cards.addAll(importCatimaCsv(utf8.decode(bytes, allowMalformed: true), store.newId));
    }
    if (cards.isEmpty) {
      if (context.mounted) {
        _say(context, 'NOTHING TO IMPORT. TRY A CATIMA EXPORT (NO PASSWORD) OR A .PKPASS');
      }
      return;
    }
    await store.addAll(cards);
    if (context.mounted) _say(context, 'IMPORTED ${cards.length} CARD${cards.length == 1 ? '' : 'S'}');
  } catch (_) {
    if (context.mounted) _say(context, 'COULD NOT READ THAT FILE');
  }
}

// ---------------------------------------------------------------------------
// Phone to phone: the whole card in one QR code. No network, no account.
// ---------------------------------------------------------------------------

const sharePrefix = 'COUNTER:1:';

String encodeShared(CardItem c) {
  final data = Map<String, dynamic>.from(c.data)
    ..removeWhere((k, v) => const {
          'files', 'logo', 'pix', 'spends', 'stampLog', 'done', 'dimAsked',
          'vault', 'pinned', 'folder', 'seats', 'bg', 'bgSrc', 'bgPx', 'chip', 'chipSrc', 'chipPx', 'memory', 'memoryDraw', 'reminders', 'remind', 'remindNote',
        }.contains(k));
  final j = jsonEncode({
    't': c.type,
    'n': c.name,
    'c': c.code,
    'f': c.format,
    'k': c.color,
    if (c.color2 != null) 'k2': c.color2,
    if (c.note.isNotEmpty) 'o': c.note,
    'd': data,
  });
  final z = GZipEncoder().encodeBytes(utf8.encode(j));
  return sharePrefix + base64Url.encode(z);
}

CardItem? decodeShared(String code, String id) {
  if (!code.startsWith(sharePrefix)) return null;
  try {
    final z = base64Url.decode(code.substring(sharePrefix.length));
    final j = jsonDecode(utf8.decode(GZipDecoder().decodeBytes(z))) as Map<String, dynamic>;
    final data = j['d'] is Map ? Map<String, dynamic>.from(j['d'] as Map) : <String, dynamic>{};
    final sl = data['seatList'];
    if (sl is List && sl.isNotEmpty) data['seats'] = sl.join(' · ');
    return CardItem(
      id: id,
      type: (j['t'] ?? 'id').toString(),
      name: (j['n'] ?? 'Shared card').toString(),
      code: (j['c'] ?? '').toString(),
      format: (j['f'] ?? 'code128').toString(),
      color: (j['k'] as num?)?.toInt() ?? 0xFFE5484D,
      color2: (j['k2'] as num?)?.toInt(),
      note: (j['o'] ?? '').toString(),
      data: data,
      created: DateTime.now().millisecondsSinceEpoch,
    );
  } catch (_) {
    return null;
  }
}

void showShareQr(BuildContext context, CardItem c) {
  final code = encodeShared(c);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('SHARE ${c.name.toUpperCase()}', style: pixel(12)),
          const SizedBox(height: 6),
          Text('On the other phone: COUNTER → Scan. The whole card appears, colours and all. Nothing goes online.',
              style: ui(14, color: Pal.muted, height: 1.4)),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 280,
              child: BarcodeView(code: code, format: 'qr', height: 280, hideNumber: true, quiet: 16),
            ),
          ),
          const SizedBox(height: 10),
          Text('FILES, PHOTOS AND HISTORY STAY ON THIS PHONE', textAlign: TextAlign.center,
              style: pixel(8, color: Pal.faint)),
        ]),
      ),
    ),
  );
}



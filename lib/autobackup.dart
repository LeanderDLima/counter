import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'backup.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Automatic backups: once a week, a .counter file into a folder you picked
// (Documents or Download work best). Kept on the phone; the newest five stay.
// And a gentle nudge if you've gone a month without any backup.
// ---------------------------------------------------------------------------

const _day = 86400000;
const _keep = 5;

int get _now => DateTime.now().millisecondsSinceEpoch;

/// Run on open: writes this week's backup if one is due.
Future<void> maybeAutoBackup(Store store) async {
  if (!store.flag('autoBackup') || store.opt('autoBackupDir').isEmpty || store.all.isEmpty) return;
  if (_now - store.number('autoBackupAt') < 7 * _day) return;
  await writeAutoBackup(store);
}

/// Writes one automatic backup now. False if the folder can't be written.
Future<bool> writeAutoBackup(Store store) async {
  final dir = Directory(store.opt('autoBackupDir'));
  try {
    final json = jsonEncode(await packEverything(store));
    await dir.create(recursive: true);
    final t = DateTime.now();
    final f = File('${dir.path}/COUNTER-auto-${t.year}-${two(t.month)}-${two(t.day)}.counter');
    await f.writeAsBytes(plainCounter(json), flush: true);
    final old = dir
        .listSync()
        .whereType<File>()
        .where((x) => x.uri.pathSegments.last.startsWith('COUNTER-auto-'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final x in old.skip(_keep)) {
      try {
        x.deleteSync();
      } catch (_) {}
    }
    await store.put('autoBackupAt', _now);
    await store.put('lastBackupAt', _now);
    return true;
  } catch (_) {
    return false;
  }
}

/// Pick the folder, check it can be written, and switch automatic backups on.
Future<void> setUpAutoBackup(BuildContext context, Store store) async {
  final path = await FilePicker.getDirectoryPath(dialogTitle: 'Where should backups go?');
  if (path == null || !context.mounted) return;
  final old = store.opt('autoBackupDir');
  await store.put('autoBackupDir', path);
  final ok = await writeAutoBackup(store);
  if (!context.mounted) return;
  if (ok) {
    await store.put('autoBackup', true);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('> BACKED UP. A NEW ONE EVERY WEEK, NEWEST 5 KEPT.', style: mono(21, color: Pal.ink, height: 1.05))));
    }
  } else {
    await store.put('autoBackupDir', old);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('CAN\'T WRITE THERE · TRY A FOLDER IN DOCUMENTS OR DOWNLOAD')));
    }
  }
}

/// Once you have three cards: offer weekly backups straight away (Android
/// needs you to pick the folder, so it can't just be on). After that, a month
/// without a backup asks again, at most once a month.
Future<void> maybeNudgeBackup(BuildContext context, Store store) async {
  if (!store.flag('backupNudge') || store.flag('autoBackup') || store.all.length < 3) return;
  final last = store.number('lastBackupAt');
  final first = store.number('backupNudgedAt') == 0 && last == 0;
  final since = last == 0 ? _now - (store.all.map((c) => c.created).reduce((a, b) => a < b ? a : b)) : _now - last;
  if (!first && (since < 30 * _day || _now - store.number('backupNudgedAt') < 30 * _day)) return;
  await store.put('backupNudgedAt', _now);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Pal.surface,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(first ? 'KEEP A WEEKLY BACKUP?' : 'A MONTH WITHOUT A BACKUP', style: pixel(12, color: Colors.white)),
          const SizedBox(height: 8),
          Text(
              first
                  ? 'Your ${store.all.length} cards only live on this phone. Pick a folder once and COUNTER '
                      'saves a backup there every week, newest five kept.'
                  : 'Your ${store.all.length} cards only live on this phone. If it gets lost, so do they. '
                      'A backup is one file you keep somewhere safe.',
              style: ui(15, color: Pal.muted, height: 1.4)),
          const SizedBox(height: 16),
          BigButton(
            label: 'Back up every week',
            color: store.tint,
            onPressed: () {
              Navigator.pop(s);
              setUpAutoBackup(context, store);
            },
          ),
          const SizedBox(height: 8),
          SoftButton(
            label: 'Just once, now',
            onPressed: () {
              Navigator.pop(s);
              runBackup(context, store);
            },
          ),
          TextButton(onPressed: () => Navigator.pop(s), child: Text('LATER', style: pixel(10, color: Pal.muted))),
        ]),
      ),
    ),
  );
}

/// "3 days ago" style label for the settings row.
String backupAgo(Store store) {
  final at = store.number('autoBackupAt');
  if (at == 0) return 'not yet';
  final d = ((_now - at) / _day).floor();
  return d == 0 ? 'today' : d == 1 ? 'yesterday' : '$d days ago';
}

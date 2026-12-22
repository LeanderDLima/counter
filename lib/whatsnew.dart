import 'package:flutter/material.dart';

import 'store.dart';
import 'theme.dart';

const _version = String.fromEnvironment('VERSION', defaultValue: '1.0.0');

/// The release the sheet belongs to, worked out from the app's own version:
/// 2.3.0 and 2.3.1 are both 203, so it shows once per feature release and
/// never needs remembering to bump. (Older installs stored small numbers,
/// like 26, so they see it once too.)
int get whatsNewVersion {
  final p = _version.split('.');
  final major = int.tryParse(p.isNotEmpty ? p[0] : '') ?? 1;
  final minor = int.tryParse(p.length > 1 ? p[1] : '') ?? 0;
  return major * 100 + minor;
}

const _items = <(IconData, String, String)>[
  (Icons.ac_unit_rounded, 'Runs cooler', "Card pages, Add and Search do far less work in the background. They look just the same."),
  (Icons.image_outlined, 'Share it as a picture', "Turn a ticket into a picture for stories and chats, in three looks. The barcode is never on it. Your month and year receipts too."),
  (Icons.group_outlined, 'One ticket for everyone', "Keep the whole group's codes on one ticket and swipe through them at the gate."),
  (Icons.restore_page_outlined, 'Add or replace', "Opening a backup asks first: only add what's missing, or go back to exactly what's in it. Replacing can be undone."),
  (Icons.photo_library_outlined, 'Card pictures stay put', "Some card pictures disappeared after a few days. Fixed. Settings > Backup can bring lost ones back from an older backup."),
];

Future<void> showWhatsNew(BuildContext context, Store store) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Pal.surface,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('WHAT\'S NEW · ${_version.split('.').take(2).join('.')}', style: pixel(10, color: store.tint)),
          const SizedBox(height: 6),
          Text('Fresh in COUNTER', style: ui(26, weight: FontWeight.w800, color: Colors.white, spacing: -0.6)),
          const SizedBox(height: 16),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final (icon, head, line) in _items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: alpha(store.tint, 0.16), borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, size: 20, color: store.tint),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(head, style: ui(16, weight: FontWeight.w700, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text(line, style: ui(14, color: Pal.muted)),
                      ]),
                    ),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: store.tint, padding: const EdgeInsets.symmetric(vertical: 15)),
            onPressed: () => Navigator.pop(ctx),
            child: Text('NICE', style: pixel(12, color: Colors.black)),
          ),
        ]),
      ),
    ),
  );
}

/// Shows the sheet once after an update. New installs skip it: everything is new to them.
Future<void> maybeShowWhatsNew(BuildContext context, Store store) async {
  final seen = store.number('seenWhatsNew');
  if (seen >= whatsNewVersion) return;
  await store.put('seenWhatsNew', whatsNewVersion);
  if (store.all.isEmpty || !store.flag('whatsNew') || !context.mounted) return;
  await showWhatsNew(context, store);
}

import 'package:flutter/material.dart';

import 'store.dart';
import 'theme.dart';

/// Bump this with each release that has something worth telling people.
const whatsNewVersion = 26;

const _items = <(IconData, String, String)>[
  (Icons.search_rounded, 'Opens in search', 'Type two letters, tap, done. The keyboard is already up.'),
  (Icons.collections_rounded, 'Add from screenshots', 'Pick several at once, or share one from any app into COUNTER.'),
  (Icons.casino_rounded, 'Roll a random look', 'The dice in LOOK, or shake your phone. Lock what you like.'),
  (Icons.verified_rounded, 'Wax seals and your own stickers', 'Draw one or use a photo, then drag them anywhere on the card.'),
  (Icons.tune_rounded, 'Clearer settings', 'Layout previews, one Visuals switch, and 1-bit mode.'),
  (Icons.unfold_less_rounded, 'Shorter forms', 'Just the basics first. The rest is under More details.'),
  (Icons.inventory_2_outlined, 'Archive cards', 'Put cards away without deleting them.'),
  (Icons.credit_card_rounded, 'Cards that look real', 'True card shape, glossy plastic and a raised number.'),
  (Icons.toggle_on_outlined, 'Tweak everything', 'Hide tabs, pick what Today shows, receipt paper, currency and more in Settings.'),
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
          Text('WHAT\'S NEW · BUILD $whatsNewVersion', style: pixel(10, color: store.accent)),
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
                      decoration: BoxDecoration(color: alpha(store.accent, 0.16), borderRadius: BorderRadius.circular(12)),
                      child: Icon(icon, size: 20, color: store.accent),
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
            style: FilledButton.styleFrom(backgroundColor: store.accent, padding: const EdgeInsets.symmetric(vertical: 15)),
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

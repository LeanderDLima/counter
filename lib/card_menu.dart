import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'backup.dart';
import 'card_view.dart';
import 'home.dart';
import 'lock.dart';
import 'platform.dart';
import 'sharepic.dart';
import 'sounds.dart';
import 'store.dart';
import 'tapshare.dart';
import 'theme.dart';
import 'widgets.dart' show say;

/// Everything you can do to one card. Long-press a card, or swipe it left.
void showCardMenu(BuildContext context, Store store, CardItem c) {
  buzz('click');
  final pinned = c.data['pinned'] == true;
  final vault = c.data['vault'] == true;
  Widget item(IconData i, String t, VoidCallback onTap, {String? sub, Color? color}) => ListTile(
        leading: Icon(i, color: color),
        title: Text(t, style: ui(16, color: color ?? Pal.ink)),
        subtitle: sub == null ? null : Text(sub, style: ui(13, color: Pal.muted)),
        onTap: onTap,
      );
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      void go(VoidCallback f) {
        Navigator.pop(sheet);
        f();
      }

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.8),
          child: ListView(shrinkWrap: true, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(c.name.toUpperCase(), style: pixel(12, color: c.main)),
            ),
            item(Icons.open_in_full_rounded, 'Open', () => go(() => openCard(context, store, c))),
            if (!c.isPast)
              item(Icons.edit_outlined, 'Edit', () => go(() => openAddCard(context, store, editing: c))),
            item(pinned ? Icons.push_pin : Icons.push_pin_outlined, pinned ? 'Unpin' : 'Pin to the top',
                () => go(() => store.update(c, (x) => x.data['pinned'] = !pinned)),
                // your own arranged order is exactly yours, so pins don't move anything there
                sub: store.opt('cardOrder') == 'manual' ? 'Pins don\'t work in your own card order' : null),
            item(Icons.folder_outlined, c.s('folder').isEmpty ? 'Put in a folder' : 'Folder: ${c.s('folder')}',
                () => go(() => _folder(context, store, c))),
            // opened by mistake: only offered while it's fresh
            if (c.lastUsed != null &&
                DateTime.now().millisecondsSinceEpoch - c.lastUsed! < const Duration(hours: 12).inMilliseconds)
              item(Icons.undo_rounded, 'Undo last visit', () => go(() async {
                    await store.unmarkUsed(c);
                    if (context.mounted) say(context, '> NOT COUNTED. NEVER HAPPENED.');
                  }), sub: 'Counted at ${clockLabel(DateTime.fromMillisecondsSinceEpoch(c.lastUsed!))}'),
            item(vault ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                vault ? 'Take out of the vault' : 'Hide in the vault',
                () => go(() async {
                      if (!vault && !await authenticate('Hide ${c.name} in the vault')) return;
                      await store.update(c, (x) => x.data['vault'] = !vault);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(vault
                                ? 'BACK IN YOUR CARDS'
                                : 'HIDDEN · OPEN THE VAULT IN SETTINGS OR TYPE /VAULT')));
                      }
                    }),
                sub: vault ? null : 'Only shows after fingerprint, face or PIN'),
            if (c.type == 'ticket')
              item(Icons.image_outlined, 'Share as a picture', () => go(() => openTicketPicture(context, store, c)),
                  sub: 'For stories and chats. The barcode is never on it'),
            item(Icons.contactless_outlined, 'Tap phones to share', () => go(() => showNfcShare(context, store, c)),
                sub: 'Hold the backs together. NFC, no internet'),
            item(Icons.qr_code_2_rounded, 'Share to another phone', () => go(() => showShareQr(context, c)),
                sub: 'One QR code, no internet'),
            item(Icons.ios_share_rounded, 'Send as a .counter file', () => go(() => shareCardFile(context, store, c)),
                sub: 'WhatsApp, email, anything. They open it in COUNTER'),
            item(Icons.add_to_home_screen_rounded, 'Add to home screen', () => go(() async {
                  final ok = await Launch.i.pinShortcut(c);
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('YOUR LAUNCHER DOESN\'T ALLOW PINNED SHORTCUTS')));
                  }
                })),
            item(Icons.widgets_outlined,
                store.opt('widgetCard') == c.id ? 'Take off the home screen widget' : 'Show on the home screen widget',
                () => go(() async {
                  final on = store.opt('widgetCard') != c.id;
                  await store.put('widgetCard', on ? c.id : '');
                  await Launch.i.updateWidget(store);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(on
                            ? 'ON THE WIDGET · LONG-PRESS YOUR HOME SCREEN → WIDGETS → COUNTER TO ADD IT'
                            : 'THE WIDGET PICKS FOR YOU AGAIN')));
                  }
                }),
                sub: 'Its barcode, right on your home screen'),
            item(Icons.nfc_rounded, 'Tap-to-open NFC tag', () => go(() => _nfc(context, c))),
            item(Icons.copy_rounded, 'Duplicate', () => go(() {
                  final d = c.copy();
                  store.upsert(CardItem(
                    id: store.newId(),
                    type: d.type,
                    name: '${d.name} (copy)',
                    code: d.code,
                    format: d.format,
                    color: d.color,
                    color2: d.color2,
                    note: d.note,
                    data: d.data..remove('files'),
                    created: DateTime.now().millisecondsSinceEpoch,
                  ));
                  sfx('stamp');
                }), sub: 'For a second family card, say'),
            item(Icons.inventory_2_outlined, c.data['archived'] == true ? 'Unarchive' : 'Archive',
                () => go(() async {
                  final on = c.data['archived'] != true;
                  await store.setArchived(c, on);
                  if (context.mounted) {
                    final bar = ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      duration: const Duration(seconds: 5),
                      content: Text(on ? 'ARCHIVED · FIND IT IN SETTINGS' : 'BACK IN YOUR WALLET'),
                      action: on
                          ? SnackBarAction(
                              label: 'UNDO', textColor: c.main, onPressed: () => store.setArchived(c, false))
                          : null,
                    ));
                    Timer(const Duration(seconds: 5), bar.close);
                  }
                }), sub: 'Out of sight, not deleted'),
            item(Icons.delete_outline, 'Delete', () => go(() async {
                  if (store.flag('confirmDelete') && !await confirmDelete(context, c.name)) return;
                  if (context.mounted) deleteWithUndo(context, store, c);
                }), color: Pal.warn),
            const SizedBox(height: 8),
          ]),
        ),
      );
    },
  );
}

Future<void> _folder(BuildContext context, Store store, CardItem c) async {
  final ctl = TextEditingController(text: c.s('folder'));
  final existing = store.folders;
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('FOLDER', style: pixel(13)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. Mall, Gym, Family'),
          onSubmitted: (s) => Navigator.pop(d, s.trim()),
        ),
        if (existing.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in existing)
              ActionChip(label: Text(f), onPressed: () => Navigator.pop(d, f)),
          ]),
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, ''), child: const Text('No folder')),
        FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: const Text('OK')),
      ],
    ),
  );
  if (v == null) return;
  await store.update(c, (x) {
    if (v.isEmpty) {
      x.data.remove('folder');
    } else {
      x.data['folder'] = v;
    }
  });
}

void _nfc(BuildContext context, CardItem c) {
  final link = 'counter://card/${c.id}';
  showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('NFC TAG', style: pixel(13)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'Stick a cheap NFC tag by your gym door or in your wallet. Write this link to it as a URI record '
            '(any NFC writer app works, like NFC Tools). Tap the tag and this card opens. Nothing goes online.',
            style: ui(14, color: Pal.muted, height: 1.4)),
        const SizedBox(height: 12),
        SelectableText(link, style: mono(22, color: Colors.white)),
      ]),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: link));
            Navigator.pop(d);
            say(context, '> LINK COPIED. WRITE IT TO A TAG.');
          },
          child: const Text('Copy link'),
        ),
      ],
    ),
  );
}

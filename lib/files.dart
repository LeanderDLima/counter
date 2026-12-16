import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Files attached to cards live in the app's own private folder on the phone.

Future<Directory> _root() async {
  final d = await getApplicationDocumentsDirectory();
  final dir = Directory('${d.path}/files');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

String kindOf(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.pdf')) return 'pdf';
  if (n.endsWith('.png') ||
      n.endsWith('.jpg') ||
      n.endsWith('.jpeg') ||
      n.endsWith('.webp') ||
      n.endsWith('.gif') ||
      n.endsWith('.heic')) {
    return 'image';
  }
  return 'file';
}

Future<Map<String, dynamic>> saveCardFile(
    String cardId, String name, Uint8List bytes) async {
  final root = await _root();
  final dir = Directory('${root.path}/$cardId');
  if (!await dir.exists()) await dir.create(recursive: true);
  final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final path = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$safe';
  await File(path).writeAsBytes(bytes, flush: true);
  return {
    'name': name,
    'path': path,
    'kind': kindOf(name),
    't': DateTime.now().millisecondsSinceEpoch,
  };
}

Future<void> deleteCardFiles(String cardId) async {
  try {
    final root = await _root();
    final dir = Directory('${root.path}/$cardId');
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {}
}

Future<void> deleteAllFiles() async {
  try {
    final root = await _root();
    if (await root.exists()) await root.delete(recursive: true);
  } catch (_) {}
}

List<Map<String, dynamic>> filesOf(CardItem c) {
  final v = c.data['files'];
  if (v is! List) return [];
  return v
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .where((e) => e['path'] is String)
      .toList();
}

/// Lets the user pick a photo or any file, copies it in, returns its record.
Future<Map<String, dynamic>?> pickAndSave(
    BuildContext context, String cardId) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.image_outlined),
          title: Text('Photo or screenshot', style: ui(16)),
          onTap: () => Navigator.pop(s, 'image'),
        ),
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: Text('PDF or other file', style: ui(16)),
          subtitle: Text('Ticket confirmations, receipts, terms', style: ui(13, color: Pal.muted)),
          onTap: () => Navigator.pop(s, 'file'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null) return null;
  try {
    if (choice == 'image') {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (x == null) return null;
      return saveCardFile(cardId, x.name, await x.readAsBytes());
    }
    final res = await FilePicker.pickFiles();
    if (res.isEmpty) return null;
    final f = res.first;
    return saveCardFile(cardId, f.name, await f.xFile.readAsBytes());
  } catch (_) {
    return null;
  }
}

Future<void> openCardFile(BuildContext context, Map<String, dynamic> f) async {
  final path = f['path'] as String;
  if (f['kind'] == 'image') {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ImageViewer(path: path, name: (f['name'] ?? '').toString()),
    ));
    return;
  }
  final r = await OpenFilex.open(path);
  if (r.type != ResultType.done && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('> NOTHING ON THIS PHONE OPENS THAT KIND OF FILE.')));
  }
}

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.path, required this.name});
  final String path;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black,
          title: Text(name.toUpperCase(), overflow: TextOverflow.ellipsis)),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(child: Image.file(File(path))),
      ),
    );
  }
}

/// The F-01 panel on every card.
class FilesPanel extends StatelessWidget {
  const FilesPanel({super.key, required this.store, required this.card});
  final Store store;
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final files = filesOf(card);
    return Panel(
      tag: 'F-01',
      title: 'YOUR FILES',
      trailing: GestureDetector(
        onTap: () async {
          final f = await pickAndSave(context, card.id);
          if (f == null) return;
          store.update(card, (x) {
            final l = filesOf(x)..add(f);
            x.data['files'] = l;
          });
        },
        child: Tag('+ ADD', color: store.tint),
      ),
      child: files.isEmpty
          ? Text('Keep the confirmation email, a PDF or a screenshot with this card. Stored only on this phone.',
              style: ui(14, color: Pal.muted, height: 1.4))
          : GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              children: [
                for (final f in files)
                  Pressable(
                    onTap: () => openCardFile(context, f),
                    onLongPress: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text('REMOVE FILE?', style: pixel(13)),
                          content: Text((f['name'] ?? '').toString(), style: ui(15, color: Pal.muted)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                            TextButton(
                                onPressed: () => Navigator.pop(d, true),
                                child: Text('Remove', style: ui(15, color: Pal.warn))),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      try {
                        await File(f['path'] as String).delete();
                      } catch (_) {}
                      store.update(card, (x) {
                        x.data['files'] =
                            filesOf(x).where((e) => e['path'] != f['path']).toList();
                      });
                    },
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: Pal.surface2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Pal.line),
                      ),
                      child: f['kind'] == 'image'
                          ? Image.file(File(f['path'] as String),
                              fit: BoxFit.cover, cacheWidth: 240,
                              errorBuilder: (c, e, s) => const Center(child: Icon(Icons.broken_image_outlined)))
                          : Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                      f['kind'] == 'pdf'
                                          ? Icons.picture_as_pdf_outlined
                                          : Icons.insert_drive_file_outlined,
                                      color: Pal.ink),
                                  const SizedBox(height: 6),
                                  Text((f['name'] ?? '').toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: pixel(7, color: Pal.muted)),
                                ],
                              ),
                            ),
                    ),
                  ),
              ],
            ),
    );
  }
}

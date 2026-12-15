import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'quickadd.dart';
import 'scan.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme.dart';
import 'types.dart';
import 'platform.dart';

/// Add several cards at once from barcode screenshots: pick them, COUNTER
/// reads each one on the phone, you name them, done.
Future<void> openBulkAdd(BuildContext context, Store store) async {
  final shots = await ImagePicker().pickMultiImage(limit: 20);
  if (shots.isEmpty || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _BulkPage(store: store, paths: [for (final s in shots) s.path])));
}

class _Row {
  _Row(this.path);
  final String path;
  ScanResult? result;
  bool done = false;
  final name = TextEditingController();
  String type = 'points';
  int color = 0xFFE5484D;
  bool twin = false;
}

class _BulkPage extends StatefulWidget {
  const _BulkPage({required this.store, required this.paths});
  final Store store;
  final List<String> paths;

  @override
  State<_BulkPage> createState() => _BulkPageState();
}

class _BulkPageState extends State<_BulkPage> {
  late final List<_Row> _rows = [for (final p in widget.paths) _Row(p)];
  int _read = 0;

  @override
  void initState() {
    super.initState();
    _readAll();
  }

  Future<void> _readAll() async {
    final r = math.Random();
    for (final row in _rows) {
      row.result = await scanImageFile(row.path);
      row.done = true;
      row.color = HSVColor.fromAHSV(1, r.nextDouble() * 360, 0.6, 0.85).toColor().toARGB32();
      final code = row.result?.code;
      row.twin = code != null && widget.store.all.any((c) => c.code.trim() == code);
      if (mounted) setState(() => _read++);
    }
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.name.dispose();
    }
    super.dispose();
  }

  List<_Row> get _found => _rows.where((r) => r.result != null).toList();

  Future<void> _saveAll() async {
    final store = widget.store;
    var n = 0;
    for (final r in _found) {
      final name = r.name.text.trim().isEmpty ? 'Card ${n + 1}' : r.name.text.trim();
      await store.upsert(CardItem(
        id: store.newId(),
        type: r.type,
        name: name,
        code: r.result!.code,
        format: r.result!.format,
        color: r.color,
        data: <String, dynamic>{},
        created: DateTime.now().millisecondsSinceEpoch,
      ));
      n++;
    }
    buzz('click');
    sfx('stamp');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n CARDS ADDED')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final total = _rows.length;
    final found = _found.length;
    final reading = _read < total;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Add from screenshots', style: ui(20, weight: FontWeight.w700, color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          Text(
            reading
                ? 'Reading $_read of $total on your phone…'
                : '$found of $total have a barcode. Name them and you\'re done.',
            style: ui(15, color: Pal.muted),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: total == 0 ? 1 : _read / total,
            minHeight: 3,
            color: widget.store.tint,
            backgroundColor: Pal.surface,
          ),
          const SizedBox(height: 16),
          for (final r in _rows)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border(left: BorderSide(color: r.result == null ? Pal.line : Color(r.color), width: 5)),
              ),
              child: !r.done
                  ? Text('Reading…', style: pixel(10, color: Pal.muted))
                  : r.result == null
                      ? Text('No barcode found in this one. Skipped.', style: ui(14, color: Pal.muted))
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          TextField(
                            controller: r.name,
                            textCapitalization: TextCapitalization.words,
                            style: ui(17, weight: FontWeight.w700, color: Colors.white),
                            decoration: const InputDecoration(
                                isDense: true, labelText: 'NAME', hintText: 'e.g. Corner Grocer'),
                            onChanged: (v) {
                              final g = guessType(v);
                              if (g != null) {
                                setState(() {
                                  r.type = g.type;
                                  if (g.color != null) r.color = g.color!;
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: Text(r.result!.code,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(18, color: Pal.muted)),
                            ),
                            DropdownButton<String>(
                              value: r.type,
                              underline: const SizedBox(),
                              dropdownColor: Pal.surface,
                              items: [
                                for (final t in cardTypes.where((t) => t.id != 'ticket'))
                                  DropdownMenuItem(value: t.id, child: Text(t.label, style: pixel(10))),
                              ],
                              onChanged: (v) => setState(() => r.type = v ?? r.type),
                            ),
                          ]),
                          if (r.twin)
                            Text('Already in your wallet. It will be added again.',
                                style: ui(12, color: Pal.warn)),
                        ]),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: widget.store.tint,
                padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: reading || found == 0 ? null : _saveAll,
            child: Text(found == 0 ? 'NOTHING TO ADD' : 'ADD $found CARDS',
                style: pixel(12, color: Colors.black)),
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'platform.dart';

/// Custom fields: anyone can add their own, with a type that decides how it
/// looks and what tapping it does.
const fieldTypes = <String, String>{
  'text': 'TEXT',
  'long': 'LONG NOTE',
  'number': 'NUMBER',
  'counter': 'COUNTER +/-',
  'money': 'MONEY',
  'date': 'DATE',
  'toggle': 'YES / NO',
  'secret': 'SECRET',
  'phone': 'PHONE',
  'email': 'EMAIL',
  'link': 'LINK',
  'address': 'ADDRESS',
  'checklist': 'CHECKLIST',
  'rating': 'RATING',
  'barcode': 'SECOND BARCODE',
};

const fieldIcons = <String, IconData>{
  'text': Icons.short_text_rounded,
  'long': Icons.notes_rounded,
  'number': Icons.pin_outlined,
  'counter': Icons.exposure_rounded,
  'money': Icons.payments_outlined,
  'date': Icons.event_outlined,
  'toggle': Icons.toggle_on_outlined,
  'secret': Icons.key_rounded,
  'phone': Icons.call_outlined,
  'email': Icons.alternate_email_rounded,
  'link': Icons.link_rounded,
  'address': Icons.place_outlined,
  'checklist': Icons.checklist_rounded,
  'rating': Icons.star_outline_rounded,
  'barcode': Icons.qr_code_2_rounded,
};

List<Map<String, dynamic>> fieldsOf(CardItem c) {
  final l = c.data['fields'];
  if (l is! List) return [];
  return l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

// ---------------------------------------------------------------------------
// Templates: a set of field names and types to reuse on new cards
// ---------------------------------------------------------------------------

class Templates {
  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString('templates') ?? '[]') as List;
      return l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(String name, String type, List<Map<String, dynamic>> fields) async {
    final all = await load();
    all.removeWhere((t) => t['name'] == name);
    all.add({
      'name': name,
      'type': type,
      'fields': [
        for (final f in fields) {'name': f['name'], 'type': f['type']},
      ],
    });
    final p = await SharedPreferences.getInstance();
    await p.setString('templates', jsonEncode(all));
  }

  static Future<void> remove(String name) async {
    final all = await load()..removeWhere((t) => t['name'] == name);
    final p = await SharedPreferences.getInstance();
    await p.setString('templates', jsonEncode(all));
  }
}

// ---------------------------------------------------------------------------
// Editor, used in the add / edit flow
// ---------------------------------------------------------------------------

class FieldsEditor extends StatefulWidget {
  const FieldsEditor({super.key, required this.fields, required this.onChanged, required this.color, required this.cardType});
  final List<Map<String, dynamic>> fields;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;
  final Color color;
  final String cardType;

  @override
  State<FieldsEditor> createState() => _FieldsEditorState();
}

class _FieldsEditorState extends State<FieldsEditor> {
  List<Map<String, dynamic>> _templates = [];

  @override
  void initState() {
    super.initState();
    Templates.load().then((t) {
      if (mounted) setState(() => _templates = t);
    });
  }

  void _emit(List<Map<String, dynamic>> l) => widget.onChanged(l);

  Future<void> _add() async {
    final name = TextEditingController();
    var type = 'text';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(s).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('NEW FIELD', style: pixel(12)),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'NAME', hintText: 'e.g. Locker code, Parking validated'),
            ),
            const SizedBox(height: 14),
            Text('TYPE', style: pixel(9, color: Pal.muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in fieldTypes.entries)
                GestureDetector(
                  onTap: () => set(() => type = t.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: type == t.key ? widget.color : Pal.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: type == t.key ? widget.color : Pal.line),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(fieldIcons[t.key], size: 15, color: type == t.key ? onColor(widget.color) : Pal.muted),
                      const SizedBox(width: 6),
                      Text(t.value, style: pixel(8, color: type == t.key ? onColor(widget.color) : Pal.ink)),
                    ]),
                  ),
                ),
            ]),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () => Navigator.pop(s, true),
                style: FilledButton.styleFrom(backgroundColor: widget.color, foregroundColor: onColor(widget.color)),
                child: const Text('Add field'),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    _emit([
      ...widget.fields,
      {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        'name': name.text.trim(),
        'type': type,
        'value': _blank(type),
        'big': false,
      },
    ]);
  }

  static Object _blank(String type) {
    switch (type) {
      case 'number':
      case 'counter':
      case 'money':
      case 'rating':
        return 0;
      case 'toggle':
        return false;
      case 'checklist':
        return <Map<String, dynamic>>[];
      default:
        return '';
    }
  }

  void _set(int i, Map<String, dynamic> f) {
    final l = List<Map<String, dynamic>>.of(widget.fields);
    l[i] = f;
    _emit(l);
  }

  Widget _valueEditor(int i, Map<String, dynamic> f) {
    final type = f['type'] as String? ?? 'text';
    final v = f['value'];
    switch (type) {
      case 'toggle':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: v == true,
          title: Text(v == true ? 'YES' : 'NO', style: pixel(9)),
          onChanged: (b) => _set(i, {...f, 'value': b}),
        );
      case 'rating':
        final n = (v is num) ? v.toInt() : 0;
        return Row(children: [
          for (var s = 1; s <= 5; s++)
            IconButton(
              onPressed: () => _set(i, {...f, 'value': s == n ? 0 : s}),
              icon: Icon(s <= n ? Icons.star_rounded : Icons.star_outline_rounded, color: widget.color),
            ),
        ]);
      case 'date':
        final d = v is int && v > 0 ? DateTime.fromMillisecondsSinceEpoch(v) : null;
        return TextButton.icon(
          onPressed: () async {
            final now = DateTime.now();
            final p = await showDatePicker(
              context: context,
              initialDate: d ?? now,
              firstDate: DateTime(now.year - 20),
              lastDate: DateTime(now.year + 30),
            );
            if (p != null) _set(i, {...f, 'value': p.millisecondsSinceEpoch});
          },
          icon: const Icon(Icons.event_outlined),
          label: Text(d == null ? 'PICK A DATE' : dateLabel(d).toUpperCase(), style: pixel(9)),
        );
      case 'checklist':
        final items = (v is List) ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
        final add = TextEditingController();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var k = 0; k < items.length; k++)
            Row(children: [
              Expanded(child: Text(items[k]['t'].toString(), style: ui(15, color: Colors.white))),
              IconButton(
                onPressed: () => _set(i, {...f, 'value': [...items]..removeAt(k)}),
                icon: const Icon(Icons.close_rounded, size: 16, color: Pal.muted),
              ),
            ]),
          TextField(
            controller: add,
            decoration: const InputDecoration(hintText: 'Add an item, then press enter'),
            onSubmitted: (t) {
              if (t.trim().isEmpty) return;
              _set(i, {
                ...f,
                'value': [...items, {'t': t.trim(), 'done': false}],
              });
            },
          ),
        ]);
      case 'barcode':
        final m = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
        return Row(children: [
          Expanded(
            child: TextFormField(
              initialValue: (m['code'] ?? '').toString(),
              style: mono(22, color: Colors.white),
              decoration: const InputDecoration(hintText: 'The number under the code'),
              onChanged: (t) => _set(i, {...f, 'value': {...m, 'code': t.trim(), 'format': m['format'] ?? 'code128'}}),
            ),
          ),
          const SizedBox(width: 8),
          DropdownButton<String>(
            value: (m['format'] ?? 'code128').toString(),
            items: [
              for (final e in formatNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value, style: pixel(8))),
            ],
            onChanged: (x) => _set(i, {...f, 'value': {...m, 'format': x}}),
          ),
        ]);
      default:
        final numeric = const {'number', 'counter', 'money'}.contains(type);
        return TextFormField(
          initialValue: v == null || v == 0 && !numeric ? '' : v.toString(),
          maxLines: type == 'long' || type == 'address' ? 3 : 1,
          obscureText: type == 'secret',
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : type == 'phone'
                  ? TextInputType.phone
                  : type == 'email'
                      ? TextInputType.emailAddress
                      : type == 'link'
                          ? TextInputType.url
                          : TextInputType.text,
          style: numeric ? mono(26, color: Colors.white) : ui(16, color: Colors.white),
          decoration: InputDecoration(hintText: fieldTypes[type]?.toLowerCase()),
          onChanged: (t) => _set(i, {...f, 'value': numeric ? (num.tryParse(t.replaceAll(',', '')) ?? 0) : t}),
        );
    }
  }

  Future<void> _saveTemplate() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('SAVE AS TEMPLATE', style: pixel(13)),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'e.g. My gym template'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await Templates.save(name.text.trim(), widget.cardType, widget.fields);
    final t = await Templates.load();
    if (!mounted) return;
    setState(() => _templates = t);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('TEMPLATE SAVED')));
  }

  void _useTemplate(Map<String, dynamic> t) {
    final have = widget.fields.map((f) => f['name']).toSet();
    final add = <Map<String, dynamic>>[];
    for (final f in (t['fields'] as List? ?? const []).whereType<Map>()) {
      if (have.contains(f['name'])) continue;
      final type = (f['type'] ?? 'text').toString();
      add.add({
        'id': '${DateTime.now().microsecondsSinceEpoch}${add.length}',
        'name': f['name'],
        'type': type,
        'value': _blank(type),
        'big': false,
      });
    }
    _emit([...widget.fields, ...add]);
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.fields;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text('YOUR OWN FIELDS', style: pixel(11, color: Pal.muted))),
        if (fields.isNotEmpty)
          TextButton(onPressed: _saveTemplate, child: Text('SAVE AS TEMPLATE', style: pixel(8, color: widget.color))),
      ]),
      if (_templates.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _templates)
            InputChip(
              label: Text('USE ${t['name'].toString().toUpperCase()}', style: pixel(8)),
              onPressed: () => _useTemplate(t),
              onDeleted: () async {
                await Templates.remove(t['name'].toString());
                final l = await Templates.load();
                if (mounted) setState(() => _templates = l);
              },
            ),
        ]),
      ],
      const SizedBox(height: 8),
      for (var i = 0; i < fields.length; i++)
        Container(
          key: ValueKey(fields[i]['id']),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: Pal.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Pal.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(fieldIcons[fields[i]['type']] ?? Icons.short_text_rounded, size: 16, color: widget.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${fields[i]['name']}'.toUpperCase(), style: pixel(9, color: Colors.white)),
              ),
              Text(fieldTypes[fields[i]['type']] ?? '', style: pixel(7, color: Pal.faint)),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 18, color: Pal.muted),
                onSelected: (a) {
                  final l = List<Map<String, dynamic>>.of(fields);
                  if (a == 'big') l[i] = {...l[i], 'big': l[i]['big'] != true};
                  if (a == 'up' && i > 0) l.insert(i - 1, l.removeAt(i));
                  if (a == 'down' && i < l.length - 1) l.insert(i + 1, l.removeAt(i));
                  if (a == 'del') l.removeAt(i);
                  _emit(l);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: 'big',
                      child: Text(fields[i]['big'] == true ? 'Don\'t show at the counter' : 'Show big at the counter')),
                  const PopupMenuItem(value: 'up', child: Text('Move up')),
                  const PopupMenuItem(value: 'down', child: Text('Move down')),
                  const PopupMenuItem(value: 'del', child: Text('Remove')),
                ],
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _valueEditor(i, fields[i]),
            ),
          ]),
        ),
      OutlinedButton.icon(
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text('ADD A FIELD', style: pixel(9)),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          side: const BorderSide(color: Pal.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      const SizedBox(height: 12),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Panel on the card screen: every field, with its own tap action
// ---------------------------------------------------------------------------

class FieldsPanel extends StatefulWidget {
  const FieldsPanel({super.key, required this.store, required this.card, this.onlyBig = false});
  final Store store;
  final CardItem card;
  final bool onlyBig;

  @override
  State<FieldsPanel> createState() => _FieldsPanelState();
}

class _FieldsPanelState extends State<FieldsPanel> {
  final _shown = <String>{};

  void _update(Map<String, dynamic> f) {
    widget.store.update(widget.card, (x) {
      final l = fieldsOf(x);
      final i = l.indexWhere((e) => e['id'] == f['id']);
      if (i >= 0) l[i] = f;
      x.data['fields'] = l;
    });
  }

  Future<void> _open(String action, String data) async {
    try {
      await AndroidIntent(action: action, data: data).launch();
    } catch (_) {}
  }

  Widget _value(Map<String, dynamic> f) {
    final c = widget.card;
    final type = (f['type'] ?? 'text').toString();
    final v = f['value'];
    final big = widget.onlyBig;
    TextStyle txt([Color col = Colors.white]) =>
        big ? mono(40, color: col) : ui(16, weight: FontWeight.w700, color: col);
    switch (type) {
      case 'toggle':
        return Switch(value: v == true, onChanged: (b) => _update({...f, 'value': b}));
      case 'counter':
        final n = (v is num) ? v : 0;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: () => _update({...f, 'value': n - 1}), icon: const Icon(Icons.remove_rounded)),
          Text(fmtNum(n), style: mono(30, color: Colors.white)),
          IconButton(
              onPressed: () {
                buzz('tick');
                _update({...f, 'value': n + 1});
              },
              icon: Icon(Icons.add_rounded, color: c.main)),
        ]);
      case 'rating':
        final n = (v is num) ? v.toInt() : 0;
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (var s = 1; s <= 5; s++)
            GestureDetector(
              onTap: () => _update({...f, 'value': s == n ? 0 : s}),
              child: Icon(s <= n ? Icons.star_rounded : Icons.star_outline_rounded, color: c.main),
            ),
        ]);
      case 'money':
        return Text(aed((v is num) ? v : 0), style: txt());
      case 'number':
        return Text(fmtNum((v is num) ? v : 0), style: txt());
      case 'date':
        if (v is! int || v == 0) return Text('—', style: txt(Pal.muted));
        final d = DateTime.fromMillisecondsSinceEpoch(v);
        final left = daysUntil(d);
        return Text('${dateLabel(d)} · ${left < 0 ? 'PASSED' : inDays(left)}',
            style: txt(left >= 0 && left <= 7 ? Pal.warn : Colors.white));
      case 'secret':
        final shown = _shown.contains(f['id']);
        return GestureDetector(
          onTap: () => setState(() => shown ? _shown.remove(f['id']) : _shown.add(f['id'].toString())),
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: v.toString()));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('COPIED')));
          },
          child: Text(shown ? v.toString() : '•' * v.toString().length.clamp(4, 10), style: txt()),
        );
      case 'phone':
        return _link(v.toString(), () => _open('action_dial', 'tel:$v'), txt(c.main));
      case 'email':
        return _link(v.toString(), () => _open('action_view', 'mailto:$v'), txt(c.main));
      case 'link':
        final url = v.toString().startsWith('http') ? v.toString() : 'https://$v';
        return _link(v.toString(), () => _open('action_view', url), txt(c.main));
      case 'address':
        return _link(v.toString(), () => _open('action_view', 'geo:0,0?q=${Uri.encodeComponent(v.toString())}'),
            txt(c.main));
      case 'checklist':
        final items = (v is List) ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var k = 0; k < items.length; k++)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: items[k]['done'] == true,
              title: Text(items[k]['t'].toString(), style: ui(15, color: Colors.white)),
              onChanged: (b) {
                final l = [...items];
                l[k] = {...l[k], 'done': b == true};
                _update({...f, 'value': l});
              },
            ),
        ]);
      case 'barcode':
        final m = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
        final code = (m['code'] ?? '').toString();
        if (code.isEmpty) return Text('—', style: txt(Pal.muted));
        return BarcodeView(code: code, format: (m['format'] ?? 'code128').toString(), height: 70);
      default:
        return GestureDetector(
          onLongPress: () {
            Clipboard.setData(ClipboardData(text: v.toString()));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('COPIED')));
          },
          child: Text(v.toString().isEmpty ? '—' : v.toString(), style: txt()),
        );
    }
  }

  Widget _link(String label, VoidCallback onTap, TextStyle style) => GestureDetector(
        onTap: onTap,
        child: Text(label.isEmpty ? '—' : label, style: style.copyWith(decoration: TextDecoration.underline)),
      );

  @override
  Widget build(BuildContext context) {
    final all = fieldsOf(widget.card);
    final fields = widget.onlyBig ? all.where((f) => f['big'] == true).toList() : all;
    if (fields.isEmpty) return const SizedBox.shrink();
    if (widget.onlyBig) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final f in fields)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: alpha(widget.card.main, 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: alpha(widget.card.main, 0.5)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${f['name']}'.toUpperCase(), style: pixel(8, color: widget.card.main)),
                const SizedBox(height: 4),
                _value(f),
              ]),
            ),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Panel(
        tag: 'U-01',
        title: 'YOUR FIELDS',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final f in fields)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(fieldIcons[f['type']] ?? Icons.short_text_rounded, size: 14, color: Pal.muted),
                  const SizedBox(width: 6),
                  Text('${f['name']}'.toUpperCase(), style: pixel(8, color: Pal.muted)),
                ]),
                const SizedBox(height: 4),
                _value(f),
              ]),
            ),
        ]),
      ),
    );
  }
}

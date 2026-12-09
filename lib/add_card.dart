import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'home.dart' show confirmDelete;
import 'scan.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> openAddCard(BuildContext context, Store store,
    {CardItem? editing, bool scanFirst = false, bool fromImage = false}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => AddCardPage(
        store: store,
        editing: editing,
        scanFirst: scanFirst,
        fromImage: fromImage),
  ));
}

class AddCardPage extends StatefulWidget {
  const AddCardPage(
      {super.key,
      required this.store,
      this.editing,
      this.scanFirst = false,
      this.fromImage = false});
  final Store store;
  final CardItem? editing;
  final bool scanFirst;
  final bool fromImage;

  @override
  State<AddCardPage> createState() => _AddCardPageState();
}

class _AddCardPageState extends State<AddCardPage> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _note = TextEditingController();
  final _codeFocus = FocusNode();
  String _format = 'code128';
  late Color _main;
  Color? _second;
  String _slot = 'main';
  bool _tried = false;

  bool get _editing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _name.text = e.name;
      _code.text = e.code;
      _note.text = e.note;
      _format = e.format;
      _main = e.main;
      _second = e.color2 != null ? Color(e.color2!) : null;
    } else {
      _main = widget.store.accent;
    }
    if (widget.scanFirst || widget.fromImage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.scanFirst) _scan();
        if (widget.fromImage) _fromImage();
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _note.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final r = await Navigator.of(context).push<ScanResult>(
        MaterialPageRoute<ScanResult>(builder: (_) => const ScanPage()));
    if (r == null || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _code.text = r.code;
      _format = r.format;
    });
  }

  Future<void> _fromImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    final r = await scanImageFile(x.path);
    if (!mounted) return;
    if (r == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'No barcode found in that picture. Try a sharper screenshot, or type the number.')));
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _code.text = r.code;
      _format = r.format;
    });
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (_name.text.trim().isEmpty || _code.text.trim().isEmpty) return;
    final e = widget.editing;
    final card = CardItem(
      id: e?.id ?? widget.store.newId(),
      name: _name.text.trim(),
      code: _code.text.trim(),
      format: _format,
      color: _main.toARGB32(),
      color2: _second?.toARGB32(),
      note: _note.text.trim(),
      uses: e?.uses ?? 0,
      lastUsed: e?.lastUsed,
      created: e?.created ?? DateTime.now().millisecondsSinceEpoch,
    );
    await widget.store.upsert(card);
    HapticFeedback.mediumImpact();
    if (mounted) Navigator.of(context).pop();
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Text(t, style: ui(15, weight: FontWeight.w700)),
      );

  Widget _source(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: Material(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 76,
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Pal.line)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Pal.ink),
                const SizedBox(height: 6),
                Text(label, style: ui(13, weight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final second = _second ?? partnerOf(_main);
    final name = _name.text.trim().isEmpty ? 'New card' : _name.text.trim();
    final fg = onColor(_main);
    final hasCode = _code.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit card' : 'New card'),
        actions: [
          TextButton(
            onPressed: _save,
            child: Text('Save',
                style: ui(16, weight: FontWeight.w800, color: Colors.white)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          // Live preview
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            height: 150,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: cardGradient(_main, second),
              boxShadow: [
                BoxShadow(
                    color: alpha(_main, 0.3),
                    blurRadius: 40,
                    offset: const Offset(0, 16))
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    hasCode
                        ? (formatNames[_format] ?? _format).toUpperCase()
                        : 'PREVIEW',
                    style: pixel(10, color: fg)),
                const Spacer(),
                Row(children: [
                  Expanded(
                    child: Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: ui(32,
                            weight: FontWeight.w800, color: fg, spacing: -1)),
                  ),
                  CardChip(name: name, a: second, b: _main, size: 44),
                ]),
              ],
            ),
          ),

          _label('1 · The barcode'),
          Row(children: [
            _source(Icons.qr_code_scanner_rounded, 'Scan', _scan),
            const SizedBox(width: 10),
            _source(Icons.image_outlined, 'Screenshot', _fromImage),
            const SizedBox(width: 10),
            _source(Icons.keyboard_outlined, 'Type it',
                () => _codeFocus.requestFocus()),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            focusNode: _codeFocus,
            onChanged: (_) => setState(() {}),
            style: pixel(16, color: Colors.white, spacing: 1),
            decoration: InputDecoration(
              labelText: 'Card number',
              errorText: _tried && !hasCode ? 'Scan or type the number' : null,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Pal.line)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _format,
                isExpanded: true,
                dropdownColor: Pal.surface2,
                style: ui(16),
                items: [
                  for (final e in formatNames.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => _format = v ?? 'code128'),
              ),
            ),
          ),
          if (hasCode) ...[
            const SizedBox(height: 12),
            BarcodeView(code: _code.text.trim(), format: _format, height: 70),
          ],

          _label('2 · Name'),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            style: ui(17, weight: FontWeight.w700, color: Colors.white),
            decoration: InputDecoration(
              hintText: 'What do you call this card?',
              errorText: _tried && _name.text.trim().isEmpty
                  ? 'Give it a name'
                  : null,
            ),
          ),

          _label('3 · Colour'),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: 'main', label: Text('Main')),
              ButtonSegment(
                  value: 'second',
                  label: Text(_second == null ? 'Second · auto' : 'Second')),
            ],
            selected: {_slot},
            onSelectionChanged: (s) => setState(() => _slot = s.first),
          ),
          const SizedBox(height: 16),
          ColorWheel(
            key: ValueKey(_slot),
            value: _slot == 'main' ? _main : second,
            size: 160,
            compact: true,
            onChanged: (c) => setState(() {
              if (_slot == 'main') {
                _main = c;
              } else {
                _second = c;
              }
            }),
          ),
          if (_slot == 'second' && _second != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _second = null),
                child: const Text('Back to auto'),
              ),
            ),

          _label('4 · Note (optional)'),
          TextField(
            controller: _note,
            maxLines: 2,
            style: ui(16),
            decoration: const InputDecoration(
                hintText: 'Locker number, PIN hint, what you usually order…'),
          ),
          const SizedBox(height: 28),
          BigButton(
              label: _editing ? 'Save changes' : 'Save card',
              color: _main,
              height: 60,
              onPressed: _save),
          const SizedBox(height: 10),
          Text('Saved only on this phone.',
              textAlign: TextAlign.center, style: ui(13, color: Pal.faint)),
          if (_editing) ...[
            const SizedBox(height: 20),
            TextButton(
              onPressed: () async {
                final ok = await confirmDelete(context, widget.editing!.name);
                if (!ok) return;
                await widget.store.delete(widget.editing!.id);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: Text('Delete this card', style: ui(15, color: Pal.warn)),
            ),
          ],
        ],
      ),
    );
  }
}

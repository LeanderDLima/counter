import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'files.dart';
import 'pixel.dart';
import 'sounds.dart';
import 'stamps.dart';
import 'scan.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

Future<void> openAddCard(BuildContext context, Store store,
    {CardItem? editing, String? type, bool scan = false, bool fromImage = false}) {
  final motion = store.flag('motion');
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: motion ? 460 : 0),
    reverseTransitionDuration: Duration(milliseconds: motion ? 320 : 0),
    pageBuilder: (context, a, b) => AddCardPage(
        store: store,
        editing: editing,
        type: type,
        scan: scan,
        fromImage: fromImage),
    transitionsBuilder: (context, a, b, child) {
      final v = Curves.easeOutCubic.transform(a.value);
      return Opacity(
        opacity: v.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(offset: Offset(0, 60 * (1 - v)), child: child),
      );
    },
  ));
}

class AddCardPage extends StatefulWidget {
  const AddCardPage(
      {super.key,
      required this.store,
      this.editing,
      this.type,
      this.scan = false,
      this.fromImage = false});
  final Store store;
  final CardItem? editing;
  final String? type;
  final bool scan;
  final bool fromImage;

  @override
  State<AddCardPage> createState() => _AddCardPageState();
}

class _AddCardPageState extends State<AddCardPage> {
  static const _steps = ['TYPE', 'CODE', 'DETAILS', 'LOOK'];
  int _step = 0;
  int _dir = 1;
  String? _type;
  bool _pendingScan = false;
  bool _pendingImage = false;
  bool _tried = false;

  final _name = TextEditingController();
  final _code = TextEditingController();
  final _note = TextEditingController();
  final Map<String, TextEditingController> _f = {
    for (final k in [
      'points', 'rate', 'goal', 'goalLabel', 'stamps', 'total', 'reward',
      'plan', 'balance', 'pin', 'dueLabel', 'venue', 'seats', 'runtime',
      'admit', 'format2', 'screen', 'rating', 'bookedBy'
    ])
      k: TextEditingController()
  };
  final Map<String, DateTime?> _dates = {};
  String _format = 'code128';
  late Color _main;
  Color? _second;
  String _slot = 'main';
  String _pattern = 'dots';
  String _iconMode = 'type'; // type | draw | picture
  List<String> _iconRows = List.filled(12, '............');
  List<int>? _pix;
  int _stampDesign = 1;
  String _logo = '';
  int? _codeInk;
  int _codePaper = 0xFFFFFFFF;
  late final String _id = widget.editing?.id ?? widget.store.newId();

  Store get store => widget.store;
  bool get _editing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _type = e.type;
      _name.text = e.name;
      _code.text = e.code;
      _note.text = e.note;
      _format = e.format;
      _main = e.main;
      _second = e.color2 != null ? Color(e.color2!) : null;
      _pattern = e.s('pattern', 'dots');
      _stampDesign = e.n('stampDesign', 1).toInt();
      _logo = e.s('logo');
      final ci = e.data['codeInk'];
      if (ci is int) _codeInk = ci;
      final cp = e.data['codePaper'];
      if (cp is int) _codePaper = cp;
      final ic = customIconOf(e);
      final px = pictureOf(e);
      if (px != null) {
        _iconMode = 'picture';
        _pix = px;
      } else if (ic != null) {
        _iconMode = 'draw';
        _iconRows = ic;
      }
      _f.forEach((k, c) {
        final v = e.data[k];
        if (v != null) c.text = v is double && v == v.roundToDouble() ? v.toInt().toString() : v.toString();
      });
      for (final k in ['expiry', 'renews', 'due', 'when']) {
        _dates[k] = e.date(k);
      }
      _step = 1;
    } else {
      _type = widget.type;
      _main = Color(typeOf(_type ?? 'points').defaultColor);
      _applyDefaults();
      _step = _type == null ? 0 : 1;
      _pendingScan = widget.scan;
      _pendingImage = widget.fromImage;
      if (_type != null && (widget.scan || widget.fromImage)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _runPending());
      }
    }
  }

  void _applyDefaults() {
    if (_f['rate']!.text.isEmpty) _f['rate']!.text = '100';
    if (_f['total']!.text.isEmpty) _f['total']!.text = '10';
    if (_f['reward']!.text.isEmpty) _f['reward']!.text = 'Free coffee';
  }

  void _runPending() {
    if (!mounted) return;
    if (_pendingScan) {
      _pendingScan = false;
      _scan();
    } else if (_pendingImage) {
      _pendingImage = false;
      _fromImage();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _note.dispose();
    for (final c in _f.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(int s) {
    FocusScope.of(context).unfocus();
    haptic(store.flag('haptics'));
    sfx(s >= _step ? 'next' : 'back');
    setState(() {
      _dir = s >= _step ? 1 : -1;
      _step = s.clamp(0, 3);
    });
  }

  void _pickType(String id) {
    setState(() {
      final wasDefault = !_editing &&
          (_type == null || _main.toARGB32() == typeOf(_type!).defaultColor);
      _type = id;
      if (wasDefault) _main = Color(typeOf(id).defaultColor);
    });
    _go(1);
    if (_pendingScan || _pendingImage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runPending());
    }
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
          content: Text('NO BARCODE FOUND. TRY A SHARPER SCREENSHOT OR TYPE IT.')));
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _code.text = r.code;
      _format = r.format;
    });
  }

  String? _problem() {
    if (_type == null) return 'Pick a type first';
    if (_type != 'ticket' && _code.text.trim().isEmpty) {
      return 'Scan or type the barcode number';
    }
    if (_name.text.trim().isEmpty) return 'Give it a name';
    if (_type == 'ticket' && _dates['when'] == null) return 'Set the date and time';
    return null;
  }

  num? _num(String k) => num.tryParse(_f[k]!.text.trim().replaceAll(',', ''));

  Future<void> _save() async {
    setState(() => _tried = true);
    final p = _problem();
    if (p != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(p.toUpperCase())));
      if (_type == null) {
        _go(0);
      } else if (_type != 'ticket' && _code.text.trim().isEmpty) {
        _go(1);
      } else {
        _go(2);
      }
      return;
    }
    final t = _type!;
    final e = widget.editing;
    final data = <String, dynamic>{...?e?.data};
    void putNum(String k) {
      final v = _num(k);
      if (v == null) {
        data.remove(k);
      } else {
        data[k] = v;
      }
    }

    void putStr(String k) {
      final v = _f[k]!.text.trim();
      if (v.isEmpty) {
        data.remove(k);
      } else {
        data[k] = v;
      }
    }

    void putDate(String k) {
      final d = _dates[k];
      if (d == null) {
        data.remove(k);
      } else {
        data[k] = d.millisecondsSinceEpoch;
      }
    }

    switch (t) {
      case 'points':
        putNum('points');
        putNum('rate');
        putNum('goal');
        putStr('goalLabel');
        putDate('expiry');
        break;
      case 'stamps':
        putNum('stamps');
        putNum('total');
        putStr('reward');
        data['stampDesign'] = _stampDesign;
        break;
      case 'member':
        putStr('plan');
        putDate('renews');
        break;
      case 'gift':
        putNum('balance');
        if (e == null || data['start'] == null) data['start'] = data['balance'] ?? 0;
        putStr('pin');
        putDate('expiry');
        break;
      case 'id':
        putStr('dueLabel');
        putDate('due');
        break;
      case 'ticket':
        putStr('venue');
        putStr('seats');
        putNum('runtime');
        putNum('admit');
        putStr('format2');
        putStr('screen');
        putStr('rating');
        putStr('bookedBy');
        putDate('when');
        if (_logo.isEmpty) {
          data.remove('logo');
        } else {
          data['logo'] = _logo;
        }
        break;
    }
    if (_codeInk == null) {
      data.remove('codeInk');
    } else {
      data['codeInk'] = _codeInk;
    }
    data['codePaper'] = _codePaper;
    data['pattern'] = _pattern;
    data.remove('icon');
    data.remove('pix');
    if (_iconMode == 'draw' && _iconRows.any((r) => r.contains('#'))) {
      data['icon'] = _iconRows;
    } else if (_iconMode == 'picture' && _pix != null) {
      data['pix'] = _pix;
    }
    final card = CardItem(
      id: _id,
      type: t,
      name: _name.text.trim(),
      code: _code.text.trim(),
      format: _format,
      color: _main.toARGB32(),
      color2: _second?.toARGB32(),
      note: _note.text.trim(),
      data: data,
      log: e?.log,
      uses: e?.uses ?? 0,
      created: e?.created ?? DateTime.now().millisecondsSinceEpoch,
    );
    await store.upsert(card);
    HapticFeedback.mediumImpact();
    sfx('stamp');
    if (mounted) Navigator.of(context).pop();
  }

  CardItem _preview() {
    final data = <String, dynamic>{};
    for (final k in ['points', 'rate', 'goal', 'stamps', 'total', 'balance']) {
      final v = _num(k);
      if (v != null) data[k] = v;
    }
    for (final k in ['reward', 'plan', 'dueLabel', 'venue', 'seats']) {
      if (_f[k]!.text.trim().isNotEmpty) data[k] = _f[k]!.text.trim();
    }
    _dates.forEach((k, v) {
      if (v != null) data[k] = v.millisecondsSinceEpoch;
    });
    if (_iconMode == 'draw' && _iconRows.any((r) => r.contains('#'))) {
      data['icon'] = _iconRows;
    } else if (_iconMode == 'picture' && _pix != null) {
      data['pix'] = _pix;
    }
    return CardItem(
      id: 'preview',
      type: _type ?? 'points',
      name: _name.text.trim().isEmpty ? 'New card' : _name.text.trim(),
      code: _code.text.trim(),
      format: _format,
      color: _main.toARGB32(),
      color2: _second?.toARGB32(),
      data: data,
      created: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final acc = store.accent;
    return PopScope(
      canPop: _step == 0 || (_editing && _step == 1),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_step - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            // top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 6),
              child: Row(children: [
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
                Text(_editing ? 'EDIT CARD' : 'NEW CARD', style: pixel(13)),
                const Spacer(),
                for (var i = 0; i < _steps.length; i++)
                  GestureDetector(
                    onTap: (i <= _step || _editing) && (i == 0 || _type != null)
                        ? () => _go(i)
                        : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(left: 4),
                      width: i == _step ? 26 : 10,
                      height: 10,
                      color: i <= _step ? acc : Pal.line,
                    ),
                  ),
              ]),
            ),
            if (_step > 0) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: _miniFace(_preview()),
              ),
            ],
            Expanded(
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: store.flag('motion') ? 380 : 0),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, a) {
                  final incoming = child.key == ValueKey(_step);
                  final dx = (incoming ? 0.08 : -0.08) * _dir;
                  return FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: Offset(dx, 0), end: Offset.zero)
                          .animate(a),
                      child: child,
                    ),
                  );
                },
                child: KeyedSubtree(key: ValueKey(_step), child: _body()),
              ),
            ),
            if (_step > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(children: [
                  Expanded(
                      flex: 2,
                      child: SoftButton(
                          label: 'Back', height: 58, onPressed: () => _go(_step - 1))),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: _step == 3 || _editing
                        ? BigButton(
                            label: _editing ? 'Save changes' : 'Save card',
                            color: _main,
                            height: 58,
                            onPressed: _save)
                        : BigButton(
                            label: 'Next',
                            arrow: true,
                            color: Pal.ink,
                            height: 58,
                            onPressed: () => _go(_step + 1)),
                  ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _miniFace(CardItem c) {
    final fg = onColor(c.main);
    final t = typeOf(c.type);
    return SizedBox(
      height: 104,
      child: LiveGradient(
        a: c.main,
        b: c.second,
        pattern: _pattern,
        dither: store.flag('dither'),
        animate: store.flag('motion'),
        borderRadius: 22,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Tag('PREVIEW · ${t.label}',
                      color: alpha(Colors.black, 0.35), fg: Colors.white),
                  const Spacer(),
                  Text(c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui(28, weight: FontWeight.w800, color: fg, spacing: -1)),
                  Text(summaryOf(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixel(8, color: fg)),
                ],
              ),
            ),
            customIconOf(c) != null || pictureOf(c) != null
                ? CardChip.of(c, size: 56)
                : PixelArt(t.art, size: 56, ink: fg, accent: fg),
          ]),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_step) {
      case 0:
        return _typeStep();
      case 1:
        return _codeStep();
      case 2:
        return _detailStep();
      default:
        return _lookStep();
    }
  }

  // ---------- step 0: type ----------
  Widget _typeStep() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text('What kind of card?',
            style: ui(30, weight: FontWeight.w800, color: Colors.white, spacing: -0.8)),
        const SizedBox(height: 6),
        Text(
            _pendingScan
                ? 'Pick a type, then the scanner opens.'
                : 'Each type gets its own screen and its own fields.',
            style: ui(15, color: Pal.muted)),
        const SizedBox(height: 18),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
          children: [
            for (var i = 0; i < cardTypes.length; i++)
              _TypeTile(
                t: cardTypes[i],
                selected: _type == cardTypes[i].id,
                accent: store.accent,
                index: i,
                motion: store.flag('motion'),
                onTap: () => _pickType(cardTypes[i].id),
              ),
          ],
        ),
      ],
    );
  }

  // ---------- step 1: code ----------
  Widget _codeStep() {
    final hasCode = _code.text.trim().isNotEmpty;
    Widget source(List<String> icon, String label, VoidCallback onTap) => Expanded(
          child: Pressable(
            onTap: onTap,
            child: Container(
              height: 84,
              decoration: BoxDecoration(
                  color: Pal.panel,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Pal.line)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                PixelArt(icon, size: 26, ink: Pal.ink),
                const SizedBox(height: 8),
                Text(label, style: pixel(9)),
              ]),
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(_type == 'ticket' ? 'The ticket code' : 'The barcode',
            style: ui(26, weight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 4),
        Text(
            _type == 'ticket'
                ? 'Scan the QR on your ticket, or skip if it has none.'
                : 'Scan it, pick a screenshot, or type the number.',
            style: ui(15, color: Pal.muted)),
        const SizedBox(height: 16),
        Row(children: [
          source(iconScan, 'SCAN', _scan),
          const SizedBox(width: 10),
          source(iconCards, 'SCREENSHOT', _fromImage),
          const SizedBox(width: 10),
          source(iconPlus, 'TYPE IT', () {}),
        ]),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          onChanged: (_) => setState(() {}),
          style: pixel(16, color: Colors.white, spacing: 1),
          decoration: InputDecoration(
            labelText: 'CARD NUMBER',
            errorText: _tried && !hasCode && _type != 'ticket'
                ? 'Scan or type the number'
                : null,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
              color: Pal.panel,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: Pal.line)),
          child: Row(children: [
            Text('FORMAT', style: pixel(10, color: Pal.muted)),
            const SizedBox(width: 12),
            Expanded(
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
          ]),
        ),
        if (hasCode) ...[
          const SizedBox(height: 14),
          BarcodeView(
              code: _code.text.trim(),
              format: _format,
              height: 70,
              quiet: store.number('quiet').toDouble()),
          const SizedBox(height: 8),
          Text('✓ READY · ${(formatNames[_format] ?? _format).toUpperCase()}',
              style: pixel(10, color: Pal.good)),
        ],
      ],
    );
  }

  // ---------- step 2: details ----------
  Widget _field(String k, String label,
      {String? hint, bool number = false, bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _f[k],
        onChanged: (_) => setState(() {}),
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        textCapitalization: TextCapitalization.sentences,
        style: number ? mono(28, color: Colors.white) : ui(17, color: Colors.white),
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  Widget _dateField(String k, String label, {bool withTime = false}) {
    final d = _dates[k];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Pressable(
        onTap: () async {
          final now = DateTime.now();
          final picked = await showDatePicker(
            context: context,
            initialDate: d ?? now.add(const Duration(days: 7)),
            firstDate: now.subtract(const Duration(days: 365 * 2)),
            lastDate: now.add(const Duration(days: 365 * 10)),
          );
          if (picked == null || !mounted) return;
          var out = picked;
          if (withTime) {
            final tm = await showTimePicker(
              context: context,
              initialTime: d != null
                  ? TimeOfDay(hour: d.hour, minute: d.minute)
                  : const TimeOfDay(hour: 19, minute: 30),
            );
            if (tm == null || !mounted) return;
            out = DateTime(picked.year, picked.month, picked.day, tm.hour, tm.minute);
          }
          setState(() => _dates[k] = out);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Pal.panel,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
                color: _tried && k == 'when' && d == null ? Pal.warn : Pal.line),
          ),
          child: Row(children: [
            Expanded(child: Text(label, style: pixel(11, color: Pal.muted))),
            Text(
                d == null
                    ? 'SET'
                    : (withTime ? dateTimeLabel(d) : dateLabel(d)),
                style: mono(24, color: d == null ? Pal.faint : Colors.white)),
            if (d != null && !withTime)
              IconButton(
                tooltip: 'Clear date',
                onPressed: () => setState(() => _dates[k] = null),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _detailStep() {
    final t = _type ?? 'points';
    final fields = <Widget>[];
    switch (t) {
      case 'points':
        fields.addAll([
          _field('points', 'POINTS NOW', hint: '2480', number: true),
          _field('rate', 'POINTS PER AED 1', hint: '100', number: true),
          _field('goal', 'NEXT REWARD AT (POINTS)', hint: 'optional', number: true),
          _field('goalLabel', 'REWARD NAME', hint: 'e.g. AED 30 voucher'),
          _dateField('expiry', 'POINTS EXPIRE'),
        ]);
        break;
      case 'stamps':
        fields.addAll([
          _field('stamps', 'STAMPS SO FAR', hint: '0', number: true),
          _field('total', 'STAMPS FOR A REWARD', hint: '10', number: true),
          _field('reward', 'THE REWARD', hint: 'Free coffee'),
          Text('YOUR STAMP', style: pixel(11, color: Pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < stampDesigns.length; i++)
              Pressable(
                onTap: () {
                  sfx('stamp');
                  haptic(store.flag('haptics'));
                  setState(() => _stampDesign = i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: _stampDesign == i ? alpha(Pal.ink, 0.1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: _stampDesign == i ? Pal.ink : Colors.transparent, width: 2),
                  ),
                  child: Column(children: [
                    PostageStamp(design: stampDesigns[i], size: 52, label: '${i + 1}'),
                    const SizedBox(height: 4),
                    Text(stampDesigns[i].name, style: pixel(7, color: Pal.muted)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 14),
        ]);
        break;
      case 'member':
        fields.addAll([
          _field('plan', 'PLAN', hint: 'e.g. Gold, Student'),
          _dateField('renews', 'RENEWS ON'),
        ]);
        break;
      case 'gift':
        fields.addAll([
          _field('balance', 'BALANCE (AED)', hint: '200', number: true),
          _field('pin', 'PIN (OPTIONAL)', hint: 'hidden until you tap'),
          _dateField('expiry', 'VALID UNTIL'),
        ]);
        break;
      case 'id':
        fields.addAll([
          _field('dueLabel', "WHAT'S DUE (OPTIONAL)", hint: 'e.g. 2 books'),
          _dateField('due', 'DUE DATE'),
        ]);
        break;
      case 'ticket':
        fields.addAll([
          _dateField('when', 'DATE & TIME', withTime: true),
          _field('venue', 'VENUE', hint: 'e.g. VOX Mall of the Emirates'),
          _field('seats', 'SEATS', hint: 'e.g. M-12 to M-14'),
          _field('runtime', 'RUNTIME (MINUTES)', hint: '150', number: true),
          _field('admit', 'ADMIT (PEOPLE)', hint: '3', number: true),
          _field('format2', 'FORMAT', hint: 'e.g. MAX 2D, IMAX, standing'),
          _field('screen', 'SCREEN / HALL / GATE', hint: 'e.g. MAX 1'),
          _field('rating', 'RATING · LANGUAGE', hint: 'e.g. PG15 · English'),
          _field('bookedBy', 'BOOKED BY', hint: 'e.g. Leander'),
          _logoPicker(),
        ]);
        break;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            style: ui(20, weight: FontWeight.w700, color: Colors.white),
            decoration: InputDecoration(
              labelText: t == 'ticket' ? 'EVENT' : 'NAME',
              hintText: t == 'ticket' ? 'e.g. Avengers: Doomsday' : 'e.g. LuLu',
              errorText:
                  _tried && _name.text.trim().isEmpty ? 'Give it a name' : null,
            ),
          ),
        ),
        ...fields,
        TextField(
          controller: _note,
          maxLines: 2,
          style: ui(16),
          decoration: const InputDecoration(
              labelText: 'NOTE (OPTIONAL)',
              hintText: 'Locker number, what you usually order…'),
        ),
      ],
    );
  }

  // ---------- step 3: look ----------
  Widget _lookStep() {
    final second = _second ?? partnerOf(_main);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(children: [
          Text('COLOUR', style: pixel(11, color: Pal.muted)),
          const Spacer(),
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
        ]),
        const SizedBox(height: 14),
        ColorWheel(
          key: ValueKey(_slot),
          value: _slot == 'main' ? _main : second,
          size: 156,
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
        const SizedBox(height: 18),
        Text('PATTERN', style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.6,
          children: [
            for (final p in cardPatterns)
              Pressable(
                onTap: () => setState(() => _pattern = p),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: _pattern == p ? Colors.white : Colors.transparent,
                        width: 2.5),
                  ),
                  child: LiveGradient(
                    a: _main,
                    b: second,
                    pattern: p,
                    animate: false,
                    dither: store.flag('dither'),
                    borderRadius: 14,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(p.toUpperCase(),
                            style: pixel(8, color: onColor(_main))),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 22),
        _codeStyle(_main, second),
        const SizedBox(height: 22),
        Row(children: [
          Text('ICON', style: pixel(11, color: Pal.muted)),
          const Spacer(),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'type', label: Text('Type')),
              ButtonSegment(value: 'draw', label: Text('Draw')),
              ButtonSegment(value: 'picture', label: Text('Picture')),
            ],
            selected: {_iconMode},
            onSelectionChanged: (v) {
              setState(() => _iconMode = v.first);
              if (v.first == 'picture' && _pix == null) _pickPicture();
            },
          ),
        ]),
        const SizedBox(height: 14),
        if (_iconMode == 'type')
          Text('Uses the ${typeOf(_type ?? 'points').label.toLowerCase()} icon.',
              style: ui(14, color: Pal.muted)),
        if (_iconMode == 'draw') ...[
          PixelEditor(
            rows: _iconRows,
            color: _main,
            onChanged: (r) => setState(() => _iconRows = r),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text('TAP OR DRAG TO PAINT', style: pixel(9, color: Pal.muted)),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() => _iconRows = List.filled(12, '............')),
              child: const Text('Clear'),
            ),
            TextButton(
              onPressed: () => setState(() => _iconRows = List.of(typeOf(_type ?? 'points').icon)),
              child: const Text('Start from type'),
            ),
          ]),
        ],
        if (_iconMode == 'picture')
          Row(children: [
            Container(
              width: 96,
              height: 96,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: Pal.surface2, borderRadius: BorderRadius.circular(20)),
              child: _pix == null
                  ? Center(child: Text('NONE', style: pixel(9, color: Pal.muted)))
                  : CustomPaint(painter: PixPainter(_pix!), size: const Size.square(96)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Pick a logo or poster from your photos. It gets shrunk to 16x16 pixels on your phone.',
                    style: ui(14, color: Pal.muted, height: 1.35)),
                const SizedBox(height: 10),
                SoftButton(label: _pix == null ? 'Pick a picture' : 'Pick another', onPressed: _pickPicture),
              ]),
            ),
          ]),
      ],
    );
  }

  Widget _logoPicker() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: [
        Container(
          width: 64,
          height: 80,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Pal.surface2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Pal.line),
          ),
          child: _logo.isEmpty
              ? Center(child: Text('LOGO', style: pixel(8, color: Pal.muted)))
              : Image.file(File(_logo),
                  fit: BoxFit.cover, cacheWidth: 48, filterQuality: FilterQuality.none),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('A logo for the ticket (the cinema, the band, the venue). Shown pixelated.',
                style: ui(13, color: Pal.muted, height: 1.35)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: SoftButton(
                  label: _logo.isEmpty ? 'Pick a logo' : 'Change',
                  height: 44,
                  onPressed: () async {
                    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
                    if (x == null) return;
                    final f = await saveCardFile(_id, 'logo_${x.name}', await x.readAsBytes());
                    if (mounted) setState(() => _logo = f['path'] as String);
                  },
                ),
              ),
              if (_logo.isNotEmpty) ...[
                const SizedBox(width: 8),
                SoftButton(label: 'Remove', height: 44, onPressed: () => setState(() => _logo = '')),
              ],
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _codeStyle(Color main, Color second) {
    final paper = Color(_codePaper);
    final options = <List<Object?>>[
      ['BLACK', null],
      ['CARD', main.toARGB32()],
      ['CARD 2', second.toARGB32()],
      ['DEEP', HSLColor.fromColor(main).withLightness(0.18).toColor().toARGB32()],
    ];
    final raw = _codeInk == null ? Colors.black : Color(_codeInk!);
    final ink = safeInk(raw, paper);
    final adjusted = ink.toARGB32() != raw.toARGB32();
    final ratio = contrastRatio(ink, paper);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('CODE COLOUR', style: pixel(11, color: Pal.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in options)
          GestureDetector(
            onTap: () => setState(() => _codeInk = o[1] as int?),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: _codeInk == o[1] ? Pal.ink : Pal.line, width: _codeInk == o[1] ? 2 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: safeInk(o[1] == null ? Colors.black : Color(o[1] as int), paper),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(width: 8),
                Text(o[0] as String, style: pixel(9)),
              ]),
            ),
          ),
        for (final pp in codePapers)
          GestureDetector(
            onTap: () => setState(() => _codePaper = pp),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: _codePaper == pp ? Pal.ink : Pal.line, width: _codePaper == pp ? 2 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                      color: Color(pp),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Pal.line)),
                ),
                const SizedBox(width: 8),
                Text(pp == 0xFFFFFFFF ? 'WHITE' : 'CREAM', style: pixel(9)),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      BarcodeView(
        code: _code.text.trim().isEmpty ? '0000000000' : _code.text.trim(),
        format: _code.text.trim().isEmpty ? 'code128' : _format,
        height: 56,
        quiet: store.number('quiet').toDouble(),
        ink: ink,
        paper: paper,
      ),
      const SizedBox(height: 8),
      Text(
          adjusted
              ? 'DARKENED SO SCANNERS CAN READ IT · ${ratio.toStringAsFixed(1)}:1'
              : 'SCANNER SAFE · CONTRAST ${ratio.toStringAsFixed(1)}:1',
          style: pixel(9, color: adjusted ? const Color(0xFFF2A33A) : Pal.good)),
    ]);
  }

  Future<void> _pickPicture() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    final px = await pixelate(await x.readAsBytes());
    if (!mounted) return;
    if (px == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('COULD NOT READ THAT PICTURE')));
      return;
    }
    setState(() {
      _pix = px;
      _iconMode = 'picture';
    });
  }
}

class _TypeTile extends StatefulWidget {
  const _TypeTile({
    required this.t,
    required this.selected,
    required this.accent,
    required this.index,
    required this.motion,
    required this.onTap,
  });
  final CardType t;
  final bool selected;
  final Color accent;
  final int index;
  final bool motion;
  final VoidCallback onTap;

  @override
  State<_TypeTile> createState() => _TypeTileState();
}

class _TypeTileState extends State<_TypeTile> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    if (!widget.motion) {
      _c.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: 60 * widget.index), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return Pressable(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final v = Curves.easeOutCubic.transform(_c.value);
          return Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, 18 * (1 - v)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Pal.panel,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                            color: widget.selected ? widget.accent : Pal.surface2,
                            width: widget.selected ? 2 : 1),
                      ),
                      child: Center(
                        child: PixelArt(t.art,
                            size: 96,
                            ink: Pal.ink,
                            accent: widget.accent,
                            reveal: v),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: '${t.title} ',
                          style: ui(15, weight: FontWeight.w700, color: Colors.white)),
                      TextSpan(text: t.blurb, style: ui(15, color: Pal.muted)),
                    ]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

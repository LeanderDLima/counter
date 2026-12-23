import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'card_face.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'decor.dart';
import 'editions.dart';
import 'material.dart';
import 'extras.dart' show usualKinds;
import 'faces.dart';
import 'fields.dart';
import 'pixel.dart';
import 'quickadd.dart';
import 'sounds.dart';
import 'slowloop.dart';
import 'stamps.dart';
import 'scan.dart';
import 'seats.dart';
import 'backup.dart';
import 'bulk.dart';
import 'cardbg.dart';
import 'reminders.dart';
import 'card_view.dart' show openCard, textDialog;
import 'store.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';
import 'platform.dart';

Future<void> openAddCard(BuildContext context, Store store,
    {CardItem? editing, String? type, bool scan = false, bool fromImage = false, Uint8List? sharedImage}) {
  final motion = store.flag('motion');
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: motion ? 460 : 0),
    reverseTransitionDuration: Duration(milliseconds: motion ? 320 : 0),
    pageBuilder: (context, a, b) => AddCardPage(
        store: store,
        editing: editing,
        type: type,
        scan: scan,
        fromImage: fromImage || sharedImage != null,
        sharedImage: sharedImage),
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
      this.fromImage = false,
      this.sharedImage});
  final Store store;
  final CardItem? editing;
  final String? type;
  final bool scan;
  final bool fromImage;
  final Uint8List? sharedImage;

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
  late Uint8List? _shared = widget.sharedImage;
  bool _tried = false;

  final _name = TextEditingController();
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _note = TextEditingController();
  final Map<String, TextEditingController> _f = {
    for (final k in <String>{
      'points', 'rate', 'goal', 'goalLabel', 'stamps', 'total', 'reward',
      'plan', 'balance', 'pin', 'dueLabel', 'earn', 'tier', 'fee', 'guests',
      'hours', 'where', 'issuer', 'memberPlan',
      'valPts', 'valAed', 'earnSpent', 'earnPts', 'rewards', 'usual', 'weekGoal',
      'locker', 'classes', 'backText', 'usualTitle', 'stampTerms',
      ...ticketFieldKeys,
    })
      k: TextEditingController()
  };
  final Map<String, DateTime?> _dates = {};
  String _format = 'code128';
  late Color _main;
  Color? _second;
  String _slot = 'main';
  String _pattern = 'dots';
  String _finish = 'gradient';
  String _font = 'modern';
  String _corners = 'round';
  int? _nameColor;
  // stamp cards: the reward can be off, and the favourite isn't always coffee
  bool _rewardOn = true;
  String _usualKind = 'drink';
  bool _usualHide = false;
  bool _bookHide = false;
  bool _stampsOff = false;
  bool _stampMore = false;
  int? _subColor; // the other writing on the card
  bool _subWheel = false;
  String _texture = 'none';
  double _shine = 1.0;
  String _light = 'studio';
  String _thick = 'standard';
  String _edition = 'base';
  String _seal = 'none';
  List<int> _stickers = [];
  String _sealEmblem = 'c';
  List<Map<String, dynamic>> _mine = [];
  final Map<String, Offset> _place = {};
  final Map<String, (double, double)> _fx = {};
  // your own front picture: what's shown, the cropped original, and pixels across (0 = smooth)
  String _bg = '', _bgSrc = '';
  int _bgPx = 0;
  // your own logo picture: what's shown, the cropped original, and pixels across (0 = smooth)
  String _chip = '', _chipSrc = '';
  int _chipPx = 0;
  String? _picked; // the sticker being resized on the board

  /// Until someone has a few cards, the LOOK step shows colour and pattern
  /// only, with everything else behind MORE LOOKS.
  bool _allLooks = false;
  bool _hideLogo = false; // this card only: no logo in the corner of the card page
  bool get _simpleLook => !_allLooks;

  /// One line saying what's set behind MORE LOOKS, so nothing feels hidden.
  String get _lookSummary {
    final bits = <String>[
      if (_finish != 'gradient') (finishLabel[_finish] ?? _finish).toLowerCase(),
      if (_texture != 'none') (textureLabel[_texture] ?? _texture).toLowerCase(),
      if (_edition != 'base') _edition,
      if (_seal != 'none') '$_seal seal',
      if (_stickers.length + _mine.length > 0) '${_stickers.length + _mine.length} sticker${_stickers.length + _mine.length == 1 ? '' : 's'}',
      if (_font != 'modern') '$_font font',
    ];
    return bits.isEmpty ? 'Finish, font, shine, wax seal, stickers and your own icon.' : bits.join(' · ').toUpperCase();
  }
  final Set<String> _keep = {}; // parts the dice leaves alone
  late bool _more = widget.editing != null; // editing shows everything
  StreamSubscription<AccelerometerEvent>? _shakeSub;
  List<Map<String, dynamic>> _custom = [];
  bool _nameWheel = false;
  String _iconMode = 'type'; // type | draw | picture
  List<String> _iconRows = List.filled(12, '............');
  List<int>? _pix;
  int _stampDesign = 1;
  String _logo = '';
  int? _codeInk;
  int _codePaper = 0xFFFFFFFF;
  bool _codeGuard = true;
  String? _wheel; // which code colour the wheel edits: ink | paper
  late final String _id = widget.editing?.id ?? widget.store.newId();
  String _kind = 'movie';
  List<String> _seatList = [];

  /// The other people's codes on a group ticket (the first one is [_code]).
  final List<TicketCode> _others = [];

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
      _finish = finishOf(e);
      _texture = textureOf(e);
      _shine = shineOf(e);
      _light = lightOf(e);
      _thick = e.s('thick', 'standard');
      final sc = e.data['subColor'];
      if (sc is int) _subColor = sc;
      _font = e.s('font', 'modern');
      _corners = e.s('corners', 'round');
      _custom = fieldsOf(e);
      _edition = e.s('edition', 'base');
      _seal = e.s('seal', 'none');
      _stickers = stickersOf(e).toList();
      _sealEmblem = e.s('sealEmblem', 'c');
      _bg = e.s('bg');
      _bgSrc = e.s('bgSrc', _bg);
      _bgPx = e.n('bgPx').toInt();
      _mine = mineOf(e).toList();
      for (final k in ['seal', 's0', 's1', 's2', 's3', 'm0', 'm1']) {
        final f = placeOf(e, k);
        if (f != null) _place[k] = f;
        final fx = e.data['fx'];
        if (fx is Map && fx[k] != null) _fx[k] = fxOf(e, k);
      }
      final nc = e.data['nameColor'];
      if (nc is int) _nameColor = nc;
      _stampDesign = e.n('stampDesign', 1).toInt();
      _logo = e.s('logo');
      final ci = e.data['codeInk'];
      if (ci is int) _codeInk = ci;
      final cp = e.data['codePaper'];
      if (cp is int) _codePaper = cp;
      _codeGuard = e.data['codeGuard'] != false;
      final ic = customIconOf(e);
      final px = pictureOf(e);
      _chip = e.s('chip');
      _chipSrc = e.s('chipSrc', _chip);
      _chipPx = e.n('chipPx').toInt();
      _hideLogo = e.data['hideLogo'] == true;
      if (_chip.isNotEmpty) {
        _iconMode = 'picture';
      } else if (px != null) {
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
      _rewardOn = e.data['rewardOn'] != false;
      _usualKind = e.s('usualKind', 'drink');
      _usualHide = e.data['usualHide'] == true;
      _bookHide = e.data['bookHide'] == true;
      _stampsOff = e.data['stampsOff'] == true;
      for (final k in ['expiry', 'renews', 'due', 'when', 'idExpiry', 'stampsExpire']) {
        _dates[k] = e.date(k);
      }
      if (e.type == 'ticket') {
        _kind = e.s('kind', 'movie');
        _seatList = seatListOf(e);
        _others.addAll(codesOf(e).skip(1));
      }
      if (e.type == 'points') {
        final r = e.n('rate'), er = e.n('earn');
        if (r > 0) {
          _f['valPts']!.text = fmtRate(r);
          _f['valAed']!.text = '1';
        }
        if (er > 0) {
          _f['earnSpent']!.text = '100';
          _f['earnPts']!.text = ((er * 10000).round() / 100).toString();
        }
      }
      // membership 'plan' shares a key with the ticket to-see list
      if (e.type == 'member') _f['memberPlan']!.text = e.s('plan');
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
    _shakeSub?.cancel();
    _name.dispose();
    _code.dispose();
    _codeFocus.dispose();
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
    if (await _maybeShared(r.code)) return;
    buzz('click');
    setState(() {
      _code.text = r.code;
      _format = r.format;
    });
  }

  /// A COUNTER share code from another phone: add the whole card at once.
  Future<bool> _maybeShared(String code) async {
    final c = decodeShared(code, store.newId());
    if (c == null) return false;
    await store.upsert(c);
    buzz('heavy');
    sfx('stamp');
    if (!mounted) return true;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('ADDED ${c.name.toUpperCase()} FROM ANOTHER PHONE')));
    Navigator.of(context).pop();
    return true;
  }

  /// The picture to read: a shared screenshot, or one picked from the gallery.
  /// `picked` is false when the person backed out of the picker.
  Future<({bool picked, ScanResult? result})> _readPicked() async {
    final shared = _shared;
    if (shared != null) {
      // a screenshot shared into COUNTER from another app
      _shared = null;
      return (picked: true, result: await working(context, '> READING BARCODE…', () => scanImageBytes(shared)));
    }
    final x = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (x == null) return (picked: false, result: null);
    if (!mounted) return (picked: true, result: null);
    return (picked: true, result: await working(context, '> READING BARCODE…', () => scanImageFile(x.path)));
  }

  Future<void> _fromImage() async {
    final got = await _readPicked();
    if (!got.picked || !mounted) return;
    final r = got.result;
    if (r == null) {
      say(context, '> NO BARCODE IN THAT ONE.\n> A SHARPER SCREENSHOT USUALLY DOES IT. OR TYPE THE NUMBER.');
      return;
    }
    if (await _maybeShared(r.code)) return;
    buzz('click');
    setState(() {
      _code.text = r.code;
      _format = r.format;
    });
  }

  Future<void> _fromPdf() async {
    Uint8List? bytes;
    try {
      final l = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
      if (l.isEmpty) return;
      bytes = await l.first.xFile.readAsBytes();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final pdf = bytes;
    final got = await working(context, '> READING THE PDF…', () => scanPdfBytes(pdf));
    if (!mounted) return;
    if (got == null) {
      say(context, '> READ THE FIRST PAGES. NO BARCODE.\n> SCREENSHOT THE CODE INSTEAD?');
      return;
    }
    if (await _maybeShared(got.result.code)) return;
    buzz('click');
    setState(() {
      _code.text = got.result.code;
      _format = got.result.format;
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
    // same barcode already on another card? Ask before making a twin.
    final code = _code.text.trim();
    if (code.isNotEmpty) {
      // the same number typed with or without spaces or dashes is the same card
      String bare(String x) => x.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
      final twin = store.all.where((c) => bare(c.code) == bare(code) && c.id != widget.editing?.id).firstOrNull;
      if (twin != null) {
        final go = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Pal.surface,
            title: Text('Already in your wallet', style: ui(20, weight: FontWeight.w700, color: Colors.white)),
            content: Text('${twin.name} already has this number. Open that one, or save a second copy anyway?',
                style: ui(15, color: Pal.muted)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: Text('CANCEL', style: pixel(11, color: Pal.muted))),
              TextButton(onPressed: () => Navigator.pop(ctx, 'open'), child: Text('OPEN IT', style: pixel(11, color: Colors.white))),
              TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text('SAVE ANYWAY', style: pixel(11, color: store.tint))),
            ],
          ),
        );
        if (!mounted) return;
        if (go == 'open') {
          // straight to the card you already have, the half-made one dropped
          final nav = Navigator.of(context);
          nav.pop();
          await openCard(nav.context, store, twin);
          return;
        }
        if (go != 'save') return;
      }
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
        double? ratio(String a, String b) {
          final x = double.tryParse(_f[a]!.text.replaceAll(',', '').trim());
          final y = double.tryParse(_f[b]!.text.replaceAll(',', '').trim());
          if (x == null || y == null || x <= 0 || y <= 0) return null;
          return x / y;
        }
        final rate = ratio('valPts', 'valAed');
        if (rate != null) {
          data['rate'] = rate;
        } else if (_f['valPts']!.text.trim().isEmpty) {
          data.remove('rate');
        }
        final earn = ratio('earnPts', 'earnSpent');
        if (earn != null) {
          data['earn'] = earn;
        } else if (_f['earnPts']!.text.trim().isEmpty) {
          data.remove('earn');
        }
        putStr('rewards');
        putStr('tier');
        putNum('goal');
        putStr('goalLabel');
        putDate('expiry');
        break;
      case 'stamps':
        putNum('stamps');
        putNum('total');
        putStr('reward');
        putStr('usual');
        putStr('usualTitle');
        putStr('stampTerms');
        putDate('stampsExpire');
        if (_rewardOn) {
          data.remove('rewardOn');
        } else {
          data['rewardOn'] = false;
        }
        data['usualKind'] = _usualKind;
        if (_usualHide) {
          data['usualHide'] = true;
        } else {
          data.remove('usualHide');
        }
        if (_bookHide) {
          data['bookHide'] = true;
        } else {
          data.remove('bookHide');
        }
        if (_stampsOff) {
          data['stampsOff'] = true;
        } else {
          data.remove('stampsOff');
        }
        data['stampDesign'] = _stampDesign;
        break;
      case 'member':
        final mp = _f['memberPlan']!.text.trim();
        if (mp.isEmpty) {
          data.remove('plan');
        } else {
          data['plan'] = mp;
        }
        putDate('renews');
        putNum('fee');
        putNum('guests');
        putStr('hours');
        putNum('weekGoal');
        putStr('locker');
        putStr('classes');
        break;
      case 'gift':
        putNum('balance');
        if (e == null || data['start'] == null) data['start'] = data['balance'] ?? 0;
        putStr('pin');
        putDate('expiry');
        putStr('where');
        break;
      case 'id':
        putStr('dueLabel');
        putDate('due');
        putStr('issuer');
        putDate('idExpiry');
        break;
      case 'ticket':
        data['kind'] = _kind;
        const nums = {'runtime', 'admit', 'doors', 'price', 'ads', 'interval'};
        for (final k in ticketFieldKeys) {
          if (nums.contains(k)) {
            putNum(k);
          } else {
            putStr(k);
          }
        }
        data['seatList'] = _seatList;
        if (_others.isEmpty) {
          data.remove('codes');
        } else {
          data['codes'] = [for (final x in _others) {'c': x.code, 'f': x.format}];
          // the ticket says ADMIT 4 by itself
          if (_f['admit']!.text.trim().isEmpty) data['admit'] = _others.length + 1;
        }
        if (_seatList.isEmpty) {
          data.remove('seats');
        } else {
          data['seats'] = _seatList.join(' · ');
        }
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
    data['codeGuard'] = _codeGuard;
    data['pattern'] = _pattern;
    data['finish'] = _finish;
    data['edition'] = _edition;
    data['seal'] = _seal;
    data['stickers'] = _stickers;
    data['sealEmblem'] = _sealEmblem;
    data['mine'] = _mine;
    data['place'] = {for (final e in _place.entries) e.key: [e.value.dx, e.value.dy]};
    data['fx'] = {for (final e in _fx.entries) e.key: [e.value.$1, e.value.$2]};
    if (_bg.isEmpty) {
      data..remove('bg')..remove('bgSrc')..remove('bgPx');
    } else {
      data['bg'] = _bg;
      data['bgSrc'] = _bgSrc;
      data['bgPx'] = _bgPx;
    }
    if (_custom.isEmpty) {
      data.remove('fields');
    } else {
      data['fields'] = _custom;
    }
    putStr('backText');
    data['font'] = _font;
    data['corners'] = _corners;
    if (_hideLogo) {
      data['hideLogo'] = true;
    } else {
      data.remove('hideLogo');
    }
    if (_nameColor == null) {
      data.remove('nameColor');
    } else {
      data['nameColor'] = _nameColor;
    }
    if (_subColor == null) {
      data.remove('subColor');
    } else {
      data['subColor'] = _subColor;
    }
    if (_texture == 'none') {
      data.remove('texture');
    } else {
      data['texture'] = _texture;
    }
    if (_shine == 1.0) {
      data.remove('shine');
    } else {
      data['shine'] = _shine;
    }
    if (_light == 'studio') {
      data.remove('light');
    } else {
      data['light'] = _light;
    }
    if (_thick == 'standard') {
      data.remove('thick');
    } else {
      data['thick'] = _thick;
    }
    data.remove('icon');
    data.remove('pix');
    data..remove('chip')..remove('chipSrc')..remove('chipPx');
    if (_iconMode == 'draw' && _iconRows.any((r) => r.contains('#'))) {
      data['icon'] = _iconRows;
    } else if (_iconMode == 'picture' && _chip.isNotEmpty) {
      data['chip'] = _chip;
      data['chipSrc'] = _chipSrc;
      data['chipPx'] = _chipPx;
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
    // your very first card: straight to its page, where the code is, rather
    // than back to the wallet. Every card after that saves as usual.
    final first = e == null && store.all.isEmpty && store.opt('hintCard').isEmpty;
    await store.upsert(card);
    // a ticket with reminders on: ask once to let doors-open arrive on the minute
    if (card.type == 'ticket' && store.flag('reminders')) await Reminders.i.askExact(store);
    buzz('click');
    sfx('stamp');
    if (!mounted) return;
    if (first) {
      await store.put('hintCard', card.id);
      if (!mounted) return;
      final nav = Navigator.of(context);
      nav.pop();
      await openCard(nav.context, store, card);
      return;
    }
    Navigator.of(context).pop();
  }

  CardItem _preview() {
    final data = <String, dynamic>{};
    for (final k in ['points', 'rate', 'goal', 'stamps', 'total', 'balance']) {
      final v = _num(k);
      if (v != null) data[k] = v;
    }
    final vp = _num('valPts'), va = _num('valAed');
    if (vp != null && va != null && vp > 0 && va > 0) data['rate'] = vp / va;
    for (final k in ['reward', 'dueLabel', 'venue']) {
      if (_f[k]!.text.trim().isNotEmpty) data[k] = _f[k]!.text.trim();
    }
    if (_f['memberPlan']!.text.trim().isNotEmpty) data['plan'] = _f['memberPlan']!.text.trim();
    if (_seatList.isNotEmpty) data['seats'] = _seatList.join(' · ');
    if (_type == 'ticket') data['kind'] = _kind;
    data['pattern'] = _pattern;
    data['finish'] = _finish;
    data['edition'] = _edition;
    data['seal'] = _seal;
    data['stickers'] = _stickers;
    data['sealEmblem'] = _sealEmblem;
    data['mine'] = _mine;
    data['place'] = {for (final e in _place.entries) e.key: [e.value.dx, e.value.dy]};
    data['fx'] = {for (final e in _fx.entries) e.key: [e.value.$1, e.value.$2]};
    if (_bg.isEmpty) {
      data..remove('bg')..remove('bgSrc')..remove('bgPx');
    } else {
      data['bg'] = _bg;
      data['bgSrc'] = _bgSrc;
      data['bgPx'] = _bgPx;
    }
    if (_custom.isEmpty) {
      data.remove('fields');
    } else {
      data['fields'] = _custom;
    }
    data['font'] = _font;
    data['corners'] = _corners;
    if (_hideLogo) {
      data['hideLogo'] = true;
    } else {
      data.remove('hideLogo');
    }
    if (_nameColor == null) {
      data.remove('nameColor');
    } else {
      data['nameColor'] = _nameColor;
    }
    if (_subColor == null) {
      data.remove('subColor');
    } else {
      data['subColor'] = _subColor;
    }
    if (_texture == 'none') {
      data.remove('texture');
    } else {
      data['texture'] = _texture;
    }
    if (_shine == 1.0) {
      data.remove('shine');
    } else {
      data['shine'] = _shine;
    }
    if (_light == 'studio') {
      data.remove('light');
    } else {
      data['light'] = _light;
    }
    if (_thick == 'standard') {
      data.remove('thick');
    } else {
      data['thick'] = _thick;
    }
    _dates.forEach((k, v) {
      if (v != null) data[k] = v.millisecondsSinceEpoch;
    });
    if (_iconMode == 'draw' && _iconRows.any((r) => r.contains('#'))) {
      data['icon'] = _iconRows;
    } else if (_iconMode == 'picture' && _chip.isNotEmpty) {
      data['chip'] = _chip;
      data['chipSrc'] = _chipSrc;
      data['chipPx'] = _chipPx;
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
    final acc = store.tint;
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
                  onPressed: () async {
                    // a new card with something typed in: check before throwing it away
                    if (!_editing && (_name.text.trim().isNotEmpty || _code.text.trim().isNotEmpty)) {
                      final leave = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text('LEAVE THIS CARD?', style: pixel(13)),
                          content: Text('What you typed won\'t be saved.', style: ui(15, color: Pal.muted)),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('KEEP GOING')),
                            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('LEAVE')),
                          ],
                        ),
                      );
                      if (leave != true || !context.mounted) return;
                    }
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
                Text(_editing ? 'EDIT CARD' : 'NEW CARD', style: pixel(13)),
                const Spacer(),
                // the big Save button takes over on the last step
                if (_editing && _step != 3)
                  TextButton(
                    onPressed: _save,
                    child: Text('SAVE', style: pixel(12, color: _main)),
                  ),
                if (!_editing)
                for (var i = 0; i < _steps.length; i++)
                  GestureDetector(
                    onTap: (i <= _step || _editing) && (i == 0 || _type != null)
                        ? () => _go(i)
                        : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.only(left: 4),
                      width: i == _step ? 26 : 10,
                      height: 10,
                      color: i <= _step ? acc : Pal.line,
                    ),
                  ),
              ]),
            ),
            if (_editing)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  for (var i = 1; i < _steps.length; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _go(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          height: 38,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == _step ? _main : Pal.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: i == _step ? _main : Pal.line),
                          ),
                          child: Text(_steps[i],
                              style: pixel(9, color: i == _step ? onColor(_main) : Pal.ink)),
                        ),
                      ),
                    ),
                ]),
              ),
            if (_step > 0) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: _shapedPreview(_preview()),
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
                          label: 'Back',
                          height: 58,
                          onPressed: _editing && _step == 1
                              ? () => Navigator.of(context).pop()
                              : () => _go(_step - 1))),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: _step == 3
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

  List<String> _boardKeys() => [
        if (_seal != 'none') 'seal',
        for (var i = 0; i < _stickers.length; i++) 's$i',
        for (var i = 0; i < _mine.length; i++) 'm$i',
      ];

  Widget _fxSlider(String label, double v, double min, double max, ValueChanged<double> on) => Row(children: [
        SizedBox(width: 48, child: Text(label, style: pixel(9, color: Pal.muted))),
        Expanded(
          child: Slider(value: v.clamp(min, max), min: min, max: max, activeColor: _main, onChanged: on),
        ),
      ]);

  /// The real card layout (tag, icon, name) without the stickers, so you place
  /// them around what's actually there.
  Widget _boardFace(CardItem c, {bool decor = false}) {
    // laid out exactly like the card page (and a ticket's top), at the same
    // size, so where you drop a sticker is where it stays
    final fg = subInk(c);
    final t = typeOf(c.type);
    if (c.type == 'ticket') {
      return CardSurface(
        card: c,
        store: store,
        radius: 18,
        decor: decor,
        animate: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Tag(store.labelOf(c, ticketKindOf(c).label), color: alpha(Colors.black, 0.35), fg: Colors.white),
                const Spacer(),
                Text(c.name.isEmpty ? 'Your ticket' : c.name,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: nameStyle(c, 32, nameInk(c))),
                const SizedBox(height: 6),
                Text('AUTO-ARCHIVES AFTER THE SHOW', style: pixel(7, color: fg)),
              ]),
            ),
            const SizedBox(width: 12),
            if (showsLogo(c)) Align(alignment: Alignment.topRight, child: ticketIcon(c, 72, fg)),
          ]),
        ),
      );
    }
    // not a copy of the card page's face: the very same widget, at the same
    // size, so the name, logo and stickers sit exactly where they will
    final face = decor
        ? c
        : (CardItem.fromJson(c.toJson())
          ..data.remove('stickers')
          ..data.remove('mine')
          ..data['seal'] = 'none');
    return CardFace(card: face, store: store, shadow: false, animate: false);
  }

  /// Width over height of the real thing: a card, or a ticket's top.
  double _aspectOf(CardItem c) =>
      c.type == 'ticket' ? (MediaQuery.of(context).size.width - 32) / 170 : 1.586;

  /// The preview in the same shape as the real card, so stickers land where
  /// they will on the card page.
  /// It's the drag board's face, built at the board's full size and shrunk, so
  /// the name, logo and stickers keep the same proportions in both places.
  Widget _shapedPreview(CardItem c) {
    final w = MediaQuery.of(context).size.width - 32;
    return Center(
      child: SizedBox(
        height: c.type == 'ticket' ? 112 : 140,
        child: AspectRatio(
          aspectRatio: _aspectOf(c),
          // on the LOOK step it tilts, so you can see the finish, texture and shine
          child: TiltCard(
            enabled: _step == 3 && store.flag('tilt') && store.flag('motion'),
            card: c,
            radius: 12,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: w,
                height: w / _aspectOf(c),
                child: _boardFace(c, decor: true),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    switch (_step) {
      case 0:
        _shakeToRoll(false);
        return _typeStep();
      case 1:
        _shakeToRoll(false);
        return _codeStep();
      case 2:
        _shakeToRoll(false);
        return _detailStep();
      default:
        return _lookStep();
    }
  }

  // ---------- step 0: type ----------
  Guess? _guess;

  /// Type the store's name and COUNTER picks the type and a colour.
  Widget _quickAdd() {
    final g = _guess;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      decoration: BoxDecoration(color: Pal.panel, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.bolt_rounded, color: Pal.muted, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              style: ui(17, color: Colors.white),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Quick add: type the store name',
                hintStyle: ui(16, color: Pal.faint),
              ),
              onChanged: (v) => setState(() => _guess = guessType(v)),
              onSubmitted: (_) => _useGuess(),
            ),
          ),
          if (g != null)
            TextButton(
              onPressed: _useGuess,
              child: Text('${typeOf(g.type).label} →', style: pixel(11, color: store.tint)),
            ),
        ]),
      ]),
    );
  }

  void _useGuess() {
    final g = _guess ?? guessType(_name.text);
    if (g == null) return;
    _pickType(g.type);
    if (g.color != null) setState(() => _main = Color(g.color!));
  }

  /// A wide row for the extras under the six types.
  Widget _extraRow(IconData icon, String bold, String rest, VoidCallback onTap, {bool accent = false}) => Pressable(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: Pal.panel,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent ? alpha(store.tint, 0.5) : Pal.surface2),
          ),
          child: Row(children: [
            Icon(icon, color: accent ? store.tint : Pal.muted, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '$bold ', style: ui(15, weight: FontWeight.w700, color: Colors.white)),
                TextSpan(text: rest, style: ui(15, color: Pal.muted)),
              ])),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.faint),
          ]),
        ),
      );

  Widget _typeStep() {
    // The six types, several at once and quick add all fit on one screen:
    // the tiles shrink to make room, down to a size that still reads well.
    return LayoutBuilder(builder: (context, view) {
      final ts = MediaQuery.textScalerOf(context).scale(1);
      final w = (view.maxWidth - 32 - 12) / 2;
      // title block + gaps + bottom room, then three rows of tiles
      final head = 8 + ts * 36 + 6 + ts * 20 + 14;
      final text = ts * (20 + 3 + 2 * 16.5) + 26;
      // several at once + quick add + the gaps around them
      final extras = _editing ? 0.0 : 16 + ts * 48 + 8 + ts * 52 + 8;
      final extent = ((view.maxHeight - head - extras - 2 * 12 - 32) / 3).clamp(text + 44, 260.0).toDouble();
      final art = (extent - text).clamp(44.0, math.min(100.0, w * 0.7)).toDouble();
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          Text('What kind of card?',
              style: ui(30, weight: FontWeight.w800, color: Colors.white, spacing: -0.8)),
          const SizedBox(height: 6),
          Text(
              _shared != null
                  ? 'Got your screenshot. Pick a type and COUNTER reads the barcode.'
                  : _pendingScan
                      ? 'Pick a type, then the scanner opens.'
                      : 'Each type gets its own screen and its own fields.',
              style: ui(15, color: _pendingScan ? store.tint : Pal.muted)),
          const SizedBox(height: 14),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: extent,
            ),
            children: [
              for (var i = 0; i < cardTypes.length; i++)
                _TypeTile(
                  t: cardTypes[i],
                  selected: _type == cardTypes[i].id,
                  accent: store.tint,
                  index: i,
                  motion: store.flag('motion'),
                  artHeight: art,
                  onTap: () => _pickType(cardTypes[i].id),
                ),
            ],
          ),
          if (!_editing) ...[
            const SizedBox(height: 16),
            _extraRow(Icons.collections_rounded, 'Add several at once.', 'From screenshots.', () async {
              final nav = Navigator.of(context);
              nav.pop();
              await openBulkAdd(nav.context, store);
            }),
            const SizedBox(height: 8),
            _quickAdd(),
          ],
        ],
      );
    });
  }

  // ---------- step 1: code ----------
  /// Puts the cursor in the number box and brings the keyboard up.
  void _typeIt() {
    buzz('click');
    // still focused after the keyboard was swiped away: focusing again does
    // nothing by itself, so ask for the keyboard directly
    if (_codeFocus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _codeFocus.requestFocus();
    }
  }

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
                : 'Pick a screenshot of the barcode, scan it, or type the number.',
            style: ui(15, color: Pal.muted)),
        const SizedBox(height: 16),
        Row(children: [
          source(iconCards, 'SCREENSHOT', _fromImage),
          const SizedBox(width: 10),
          source(iconScan, 'CAMERA', _scan),
          const SizedBox(width: 10),
          source(iconPlus, 'TYPE IT', _typeIt),
        ]),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _fromPdf,
            child: Text('OR FROM A PDF', style: pixel(9, color: Pal.muted)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          focusNode: _codeFocus,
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
  /// Adds codes for the other people, skipping any that are here already.
  void _addOthers(List<ScanResult> found) {
    final fresh = <ScanResult>[];
    for (final r in found) {
      if (r.code == _code.text.trim() || _others.any((x) => x.code == r.code) || fresh.any((x) => x.code == r.code)) continue;
      fresh.add(r);
    }
    buzz('click');
    setState(() {
      // no main code yet: the first one found is it
      if (_code.text.trim().isEmpty && fresh.isNotEmpty) {
        _code.text = fresh.first.code;
        _format = fresh.first.format;
        fresh.removeAt(0);
      }
      _others.addAll([for (final r in fresh) (code: r.code, format: r.format)]);
    });
  }

  Future<void> _addPeople() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (icon, id, label, sub) in const [
            (Icons.photo_library_outlined, 'shots', 'Screenshots', 'Pick them all at once'),
            (Icons.picture_as_pdf_outlined, 'pdf', 'A PDF', 'Finds the code on each page'),
            (Icons.qr_code_scanner_rounded, 'camera', 'Camera', 'One at a time'),
            (Icons.keyboard_outlined, 'type', 'Type it', 'The number on the ticket'),
          ])
            ListTile(
              leading: Icon(icon),
              title: Text(label, style: ui(16)),
              subtitle: Text(sub, style: ui(13, color: Pal.muted)),
              onTap: () => Navigator.pop(s, id),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (how == null || !mounted) return;
    var found = <ScanResult>[];
    try {
      switch (how) {
        case 'shots':
          final shots = await ImagePicker().pickMultiImage(limit: 20);
          if (shots.isEmpty || !mounted) return;
          found = await working(context, '> READING ${shots.length} ${shots.length == 1 ? 'PICTURE' : 'PICTURES'}…', () async {
            return [
              for (final x in shots)
                if (await scanImageFile(x.path) case final r?) r,
            ];
          });
        case 'pdf':
          final l = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
          if (l.isEmpty) return;
          final bytes = await l.first.xFile.readAsBytes();
          if (!mounted) return;
          found = await working(context, '> READING THE PDF…', () => scanPdfAll(bytes));
        case 'camera':
          final r = await Navigator.of(context)
              .push<ScanResult>(MaterialPageRoute<ScanResult>(builder: (_) => const ScanPage()));
          if (r == null) return;
          found = [r];
        case 'type':
          final t = await textDialog(context, 'THEIR TICKET NUMBER', 'e.g. VX-48214');
          if (t == null || t.trim().isEmpty) return;
          found = [ScanResult(t.trim(), _code.text.trim().isEmpty ? 'qr' : _format)];
      }
    } catch (_) {}
    if (!mounted) return;
    if (found.isEmpty) {
      say(context, '> NO BARCODE THERE. A SHARPER SCREENSHOT USUALLY DOES IT.');
      return;
    }
    final before = _others.length + (_code.text.trim().isEmpty ? 0 : 1);
    _addOthers(found);
    final n = _others.length + 1 - before;
    say(context, n == 0 ? '> ALREADY ON THIS TICKET.' : '> $n ${n == 1 ? 'CODE' : 'CODES'} ADDED.');
  }

  /// A code for each person, on the one ticket.
  Widget _groupCodes() {
    Widget line(int i, String code, {VoidCallback? remove}) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            SizedBox(width: 26, child: Text('$i', style: pixel(11, color: readable(_main)))),
            Expanded(child: Text(code, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(20))),
            if (_seatList.length == _others.length + 1)
              Text(_seatList[i - 1], style: pixel(9, color: Pal.muted)),
            if (remove == null)
              const SizedBox(width: 40, height: 40)
            else
              IconButton(
                tooltip: 'Take this code off',
                onPressed: remove,
                icon: const Icon(Icons.close_rounded, size: 18, color: Pal.muted),
              ),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 10),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Pal.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('GOING TOGETHER?', style: pixel(10, color: Pal.muted)),
        const SizedBox(height: 6),
        Text(_others.isEmpty
                ? 'Keep everyone\'s code on this one ticket and swipe through them at the gate.'
                : 'Swipe through these at the gate.',
            style: ui(14, color: Pal.muted, height: 1.35)),
        const SizedBox(height: 8),
        if (_others.isNotEmpty) ...[
          line(1, _code.text.trim().isEmpty ? 'No code yet' : _code.text.trim()),
          for (final (i, x) in _others.indexed)
            line(i + 2, x.code, remove: () => setState(() => _others.removeAt(i))),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addPeople,
            icon: Icon(Icons.group_add_outlined, size: 20, color: readable(_main)),
            label: Text(_others.isEmpty ? 'ADD THEIR CODES' : 'ADD MORE', style: pixel(10, color: readable(_main))),
          ),
        ),
      ]),
    );
  }

  /// Two numbers side by side, with the rate worked out live underneath.
  Widget _pair(String title, String k1, String l1, String h1, String k2, String l2, String h2, String line) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: pixel(9, color: Pal.muted)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _field(k1, l1, hint: h1, number: true)),
          const SizedBox(width: 10),
          Expanded(child: _field(k2, l2, hint: h2, number: true)),
        ]),
        if (line.isNotEmpty) Text(line, style: pixel(9, color: _main)),
      ]),
    );
  }

  String _rateLine(String top, String bottom, String Function(double) fmt) {
    final x = double.tryParse(top.replaceAll(',', '').trim());
    final y = double.tryParse(bottom.replaceAll(',', '').trim());
    if (x == null || y == null || x <= 0 || y <= 0) return '';
    return '= ${fmt(x / y)}';
  }

  Widget _multi(String k, String label, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: _f[k],
          maxLines: 4,
          minLines: 2,
          onChanged: (_) => setState(() {}),
          style: ui(16, color: Colors.white),
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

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
    // how many of [fields] show before "More details"
    var essentials = const {'points': 2, 'stamps': 3, 'member': 2, 'gift': 2, 'id': 2}[t] ?? 2;
    switch (t) {
      case 'points':
        fields.addAll([
          _field('points', 'POINTS NOW', hint: '2480', number: true),
          _pair(
            'WHAT ARE THEY WORTH? COPY IT FROM THE APP',
            'valPts', 'POINTS', '556',
            'valAed', 'ARE WORTH ($currencyLabel)', '27.80',
            _rateLine(_f['valPts']!.text, _f['valAed']!.text,
                (r) => '${fmtRate(r)} PTS = $currencyLabel 1'),
          ),
          _pair(
            'HOW FAST DO YOU EARN? COPY ONE RECEIPT',
            'earnSpent', 'I SPENT ($currencyLabel)', '241.21',
            'earnPts', 'I EARNED (POINTS)', '45.85',
            _rateLine(_f['earnPts']!.text, _f['earnSpent']!.text,
                (r) => '${fmtRate(r)} PTS PER $currencyLabel 1 SPENT'),
          ),
          _field('goal', 'NEXT REWARD AT (POINTS)', hint: 'optional', number: true),
          _field('goalLabel', 'REWARD NAME', hint: 'e.g. 10 off voucher'),
          _multi('rewards', 'REWARD LADDER (ONE PER LINE)', '500 = AED 25 voucher\n1000 = AED 55 voucher'),
          _field('tier', 'TIER (OPTIONAL)', hint: 'e.g. Silver, Gold'),
          _dateField('expiry', 'POINTS EXPIRE'),
        ]);
        break;
      case 'stamps':
        fields.addAll([
          _field('stamps', 'STAMPS SO FAR', hint: '0', number: true),
          _field('total', 'STAMPS FOR A REWARD', hint: '10', number: true),
          if (_rewardOn) _field('reward', 'THE REWARD', hint: 'Free coffee'),
          if (!_usualHide)
            _field('usual', _usualKind == 'drink' ? 'YOUR USUAL ORDER' : (usualKinds[_usualKind] ?? 'FAVOURITE'),
                hint: _usualKind == 'drink' ? 'e.g. Iced Spanish latte, oat, no sugar' : 'Optional'),
          // the rest only if you want it
          // a proper button, so it's clear there's more in here
          Pressable(
            onTap: () => setState(() => _stampMore = !_stampMore),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Pal.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _stampMore ? alpha(store.tint, 0.6) : Pal.surface2),
              ),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('STAMP CARD OPTIONS', style: pixel(11, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(
                        _stampMore
                            ? 'Tap to close'
                            : 'The stamp card itself, free reward, the stamp book, the favourite, expiry, small print. Now: ${[
                                if (_stampsOff) 'stamp card off' else _rewardOn ? 'reward on' : 'no reward',
                                _usualHide ? 'favourite hidden' : 'favourite shown',
                                if (_bookHide) 'book hidden',
                              ].join(' · ')}',
                        style: ui(13, color: Pal.muted, height: 1.3)),
                  ]),
                ),
                Icon(_stampMore ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Pal.muted),
              ]),
            ),
          ),
          if (_stampMore) ...[
            // for a card you only show, never collect on: no stamps anywhere
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: !_stampsOff,
              onChanged: (v) => setState(() => _stampsOff = !v),
              title: Text('Stamp card', style: ui(15, weight: FontWeight.w700)),
              subtitle: Text('Off hides the whole stamp card: no stamps, no +1, no reward, nothing on the card face. Your stamps are kept if you turn it back on',
                  style: ui(13, color: Pal.muted)),
            ),
            if (!_stampsOff) SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _rewardOn,
              onChanged: (v) => setState(() => _rewardOn = v),
              title: Text('Free reward', style: ui(15, weight: FontWeight.w700)),
              subtitle: Text('Off for a card that just counts stamps. No chest, no countdown',
                  style: ui(13, color: Pal.muted)),
            ),
            if (!_stampsOff) SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: !_bookHide,
              onChanged: (v) => setState(() => _bookHide = !v),
              title: Text('Show the stamp book', style: ui(15, weight: FontWeight.w700)),
              subtitle: Text('The framed row of stamps and the chest. Off keeps just the count and the +1 button',
                  style: ui(13, color: Pal.muted)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: !_usualHide,
              onChanged: (v) => setState(() => _usualHide = !v),
              title: Text('Show a favourite', style: ui(15, weight: FontWeight.w700)),
              subtitle: Text('A note on the card page to show at the till', style: ui(13, color: Pal.muted)),
            ),
            if (!_usualHide) ...[
              const SizedBox(height: 4),
              Text('THE FAVOURITE IS', style: pixel(11, color: Pal.muted)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in usualKinds.keys)
                  ChoiceChip(
                    label: Text(const {'drink': 'A drink', 'item': 'An item', 'meal': 'A meal', 'note': 'A note'}[k]!),
                    selected: _usualKind == k,
                    onSelected: (_) => setState(() => _usualKind = k),
                  ),
              ]),
              const SizedBox(height: 12),
              _field('usualTitle', 'OWN HEADING (OPTIONAL)', hint: 'e.g. MY SUB ORDER'),
            ],
            _dateField('stampsExpire', 'STAMPS EXPIRE (OPTIONAL)'),
            _field('stampTerms', 'SMALL PRINT (OPTIONAL)', hint: 'e.g. Any size · one stamp per visit'),
          ],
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
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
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
          _field('memberPlan', 'PLAN', hint: 'e.g. Gold, Student'),
          _dateField('renews', 'RENEWS ON'),
          _field('fee', 'MONTHLY FEE ($currencyLabel)', hint: 'for cost per visit', number: true),
          _field('guests', 'GUEST PASSES LEFT', hint: 'optional', number: true),
          _field('hours', 'OPENING HOURS', hint: 'e.g. 6:00 to 23:00'),
          _field('weekGoal', 'VISITS PER WEEK GOAL', hint: 'e.g. 4', number: true),
          _field('locker', 'LOCKER / DOOR CODE', hint: 'e.g. 112 · 4471'),
          _field('classes', 'CLASSES', hint: 'e.g. Spin Tue 7pm'),
        ]);
        break;
      case 'gift':
        fields.addAll([
          _field('balance', 'BALANCE ($currencyLabel)', hint: '200', number: true),
          _field('pin', 'PIN (OPTIONAL)', hint: 'hidden until you tap'),
          _dateField('expiry', 'VALID UNTIL'),
          _field('where', 'WORKS AT', hint: 'e.g. Any branch'),
        ]);
        break;
      case 'id':
        fields.addAll([
          _field('dueLabel', "WHAT'S DUE (OPTIONAL)", hint: 'e.g. 2 books'),
          _dateField('due', 'DUE DATE'),
          _field('issuer', 'ISSUED BY', hint: 'e.g. City Library'),
          _dateField('idExpiry', 'THE CARD EXPIRES'),
        ]);
        break;
      case 'ticket':
        final kind = ticketKinds.firstWhere((k) => k.id == _kind,
            orElse: () => ticketKinds.first);
        fields.addAll([
          Text('WHAT KIND OF TICKET?', style: pixel(11, color: Pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in ticketKinds)
              GestureDetector(
                onTap: () {
                  haptic(store.flag('haptics'));
                  setState(() => _kind = k.id);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _kind == k.id ? _main : Pal.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kind == k.id ? _main : Pal.line),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(k.icon, size: 18, color: _kind == k.id ? onColor(_main) : Pal.ink),
                    const SizedBox(width: 6),
                    Text(k.label,
                        style: pixel(9, color: _kind == k.id ? onColor(_main) : Pal.ink)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          _dateField('when', 'DATE & TIME', withTime: true),
          _field('venue', 'VENUE', hint: 'e.g. City Cinema, Screen 5'),
          if (kind.seated)
            SeatPicker(
              seats: _seatList,
              color: _main,
              onChanged: (l) => setState(() => _seatList = l),
            ),
          _groupCodes(),
          for (final f in kind.fields)
            f.lines > 1
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: _f[f.key],
                      maxLines: f.lines,
                      style: ui(16, color: Colors.white),
                      decoration: InputDecoration(labelText: f.label, hintText: f.hint),
                    ),
                  )
                : _field(f.key, f.label, hint: f.hint, number: f.number),
          Text('THE BASICS', style: pixel(11, color: Pal.muted)),
          const SizedBox(height: 10),
          _field('runtime', 'HOW LONG (MINUTES)', hint: '${kind.runtime}', number: true),
          _field('doors', 'DOORS OPEN (MIN BEFORE)', hint: '${kind.doors}', number: true),
          _field('admit', 'ADMIT (PEOPLE)', hint: '2', number: true),
          _field('ref', 'BOOKING REF', hint: 'e.g. VX-48213'),
          _field('price', 'PAID ($currencyLabel)', hint: 'optional', number: true),
          _field('parking', 'PARKING / GETTING THERE', hint: 'e.g. Car park P2, blue zone'),
          _field('bookedBy', 'BOOKED BY', hint: 'e.g. John Doe'),
        ]);
        essentials = fields.length - 9; // "THE BASICS" and below are optional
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
              hintText: t == 'ticket' ? 'e.g. Opening Night' : 'e.g. Corner Grocer',
              errorText:
                  _tried && _name.text.trim().isEmpty ? 'Give it a name' : null,
            ),
          ),
        ),
        ...fields.take(essentials),
        // the rest waits behind one tap, so a new card takes seconds
        Pressable(
          onTap: () => setState(() => _more = !_more),
          child: Container(
            margin: const EdgeInsets.only(top: 4, bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Pal.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _more ? _main : Pal.line),
            ),
            child: Row(children: [
              Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Pal.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_more ? 'Fewer details' : 'More details',
                    style: ui(16, weight: FontWeight.w700, color: Colors.white)),
              ),
              Text('OPTIONAL',
                  style: pixel(9, color: Pal.muted)),
            ]),
          ),
        ),
        if (_more) ...[
          ...fields.skip(essentials),
          TextField(
            controller: _note,
            maxLines: 2,
            style: ui(16),
            decoration: const InputDecoration(
                labelText: 'NOTE (OPTIONAL)',
                hintText: 'Locker number, what you usually order…'),
          ),
          const SizedBox(height: 12),
          FieldsEditor(
            fields: _custom,
            color: _main,
            cardType: t,
            onChanged: (l) => setState(() => _custom = l),
          ),
        ],
      ],
    );
  }

  // ---------- step 3: look ----------
  // ---------- your own stickers ----------
  Future<void> _drawSticker() async {
    var cols = List<int>.filled(16 * 16, 0);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Pal.surface,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          physics: const ClampingScrollPhysics(),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Draw a sticker', style: ui(20, weight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 4),
            Text('Pick a colour and paint. FILL pours into a space, MIRROR paints both sides.',
                style: ui(13, color: Pal.muted)),
            const SizedBox(height: 14),
            ColorPixelEditor(accent: _main, onChanged: (c) => cols = c),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('USE THIS STICKER')),
          ]),
        ),
      ),
    );
    if (ok == true && cols.any((v) => v != 0)) {
      setState(() => _mine.add({'k': 'px', 'n': 16, 'c': cols}));
    }
  }

  Future<void> _photoSticker() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200);
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    final px = await pixelate(bytes, size: 16, levels: 5);
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Pal.surface,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pixelate it?', style: ui(20, weight: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx, 'px'),
                child: Column(children: [
                  if (px != null) MySticker(data: {'k': 'px', 'n': 16, 'c': px}, size: 90),
                  const SizedBox(height: 8),
                  Text('PIXEL', style: pixel(11, color: Colors.white)),
                ]),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => Navigator.pop(ctx, 'img'),
                child: Column(children: [
                  MySticker(data: {'k': 'img', 'b': base64Encode(bytes)}, size: 90),
                  const SizedBox(height: 8),
                  Text('AS IT IS', style: pixel(11, color: Colors.white)),
                ]),
              ),
            ),
          ]),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    final Map<String, dynamic>? st = choice == 'px' && px != null ? {'k': 'px', 'n': 16, 'c': px} : photoSticker(bytes);
    if (st != null) setState(() => _mine.add(st));
  }

  // ---------- randomize ----------
  static const _rollParts = ['COLOUR', 'PATTERN', 'FINISH', 'FONT', 'SHINE', 'SEAL', 'STICKERS'];

  /// Textures join the roll once MORE LOOKS is open.
  List<String> get _rollable => _simpleLook ? _rollParts : [..._rollParts, 'TEXTURE'];

  void _roll() {
    final r = math.Random();
    T pick<T>(List<T> l) => l[r.nextInt(l.length)];
    buzz('click');
    sfx('stamp');
    setState(() {
      if (!_keep.contains('COLOUR')) {
        _main = HSVColor.fromAHSV(1, r.nextDouble() * 360, 0.55 + r.nextDouble() * 0.35, 0.65 + r.nextDouble() * 0.3)
            .toColor();
        _second = null;
      }
      if (!_keep.contains('PATTERN')) _pattern = pick(cardPatterns);
      if (!_keep.contains('FINISH')) _finish = pick(cardFinishes);
      if (!_keep.contains('FONT')) _font = pick(cardFonts);
      if (!_simpleLook && !_keep.contains('TEXTURE')) {
        _texture = r.nextDouble() < 0.4 ? 'none' : pick(cardTextures);
      }
      if (!_keep.contains('SHINE')) {
        final open = cardEditions.where((e) => showsToUnlock(store, e) == 0 || e == _edition).toList();
        _edition = r.nextDouble() < 0.35 ? 'base' : pick(open);
      }
      if (!_keep.contains('SEAL')) _seal = r.nextDouble() < 0.4 ? 'none' : pick(cardSeals);
      if (!_keep.contains('STICKERS')) {
        final n = r.nextInt(3);
        final all = List<int>.generate(stampDesigns.length, (i) => i)..shuffle(r);
        _stickers = all.take(n).toList();
      }
    });
  }

  /// Shake belongs to search now, so the LOOK step only rolls with the dice
  /// button. This just makes sure no old listener is left running.
  void _shakeToRoll(bool on) {
    _shakeSub?.cancel();
    _shakeSub = null;
  }

  Widget _rollBar() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Pal.panel, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Feeling lucky?', style: ui(17, weight: FontWeight.w700, color: Colors.white)),
              const SizedBox(height: 2),
              Text('Roll a random look. Tap a part to keep it.',
                  style: ui(13, color: Pal.muted)),
            ]),
          ),
          const SizedBox(width: 10),
          Pressable(
            onTap: _roll,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: store.tint, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.casino_rounded, color: Colors.black, size: 20),
                const SizedBox(width: 6),
                Text('ROLL', style: pixel(12, color: Colors.black)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final p in _rollable)
            GestureDetector(
              onTap: () => setState(() => _keep.contains(p) ? _keep.remove(p) : _keep.add(p)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _keep.contains(p) ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: _keep.contains(p) ? Colors.white : Pal.surface2),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_keep.contains(p) ? Icons.lock_rounded : Icons.lock_open_rounded,
                      size: 12, color: _keep.contains(p) ? Colors.black : Pal.muted),
                  const SizedBox(width: 4),
                  Text(p, style: pixel(9, color: _keep.contains(p) ? Colors.black : Pal.muted)),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  /// A colour for writing on the card: auto, a few quick picks, or any colour.
  List<Widget> _inkPicker(String title, int? value, void Function(int?) set, bool wheel,
      void Function(bool) setWheel, String key, Color second) {
    return [
      Text(title, style: pixel(11, color: Pal.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in <List<Object?>>[
          ['AUTO', null],
          ['WHITE', 0xFFFFFFFF],
          ['BLACK', 0xFF000000],
          ['CARD', _main.toARGB32()],
          ['CARD 2', second.toARGB32()],
        ])
          GestureDetector(
            onTap: () => setState(() {
              set(o[1] as int?);
              setWheel(false);
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: value == o[1] && !wheel ? Pal.ink : Pal.line,
                    width: value == o[1] && !wheel ? 2 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: o[1] == null ? Pal.surface2 : Color(o[1] as int),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Pal.line),
                  ),
                  child: o[1] == null ? Text('A', style: pixel(8, color: Pal.ink)) : null,
                ),
                const SizedBox(width: 8),
                Text(o[0] as String, style: pixel(9)),
              ]),
            ),
          ),
        GestureDetector(
          onTap: () => setState(() {
            if (value == null) set(0xFFFFFFFF);
            setWheel(!wheel);
          }),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              color: Pal.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: wheel ? Pal.ink : Pal.line, width: wheel ? 2 : 1),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SweepGradient(colors: [
                    Colors.red, Colors.yellow, Colors.green, Colors.cyan,
                    Colors.blue, Colors.purple, Colors.red,
                  ]),
                ),
              ),
              const SizedBox(width: 8),
              Text('CUSTOM', style: pixel(9)),
            ]),
          ),
        ),
      ]),
      if (wheel) ...[
        const SizedBox(height: 12),
        ColorWheel(
          key: ValueKey(key),
          value: Color(value ?? 0xFFFFFFFF),
          size: 150,
          compact: true,
          onChanged: (c) => setState(() => set(c.toARGB32())),
        ),
      ],
    ];
  }

  Widget _lookStep() {
    final second = _second ?? partnerOf(_main);
    _shakeToRoll(true);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _rollBar(),
        Row(children: [
          Text('COLOUR', style: pixel(11, color: Pal.muted)),
          const Spacer(),
          // two-colour cards are an extra: the switch shows under MORE LOOKS,
          // or straight away if this card already has its own second colour
          if (!_simpleLook || _second != null)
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
          value: _slot == 'main' || (_simpleLook && _second == null) ? _main : second,
          size: 156,
          compact: true,
          onChanged: (c) => setState(() {
            if (_slot == 'main' || (_simpleLook && _second == null)) {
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
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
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
        _bgPicker(),
        // the first few cards keep this page short; the rest is one tap away
        if (_simpleLook)
          Pressable(
            onTap: () => setState(() => _allLooks = true),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Pal.panel, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('MORE LOOKS', style: pixel(11, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(_lookSummary, style: ui(13, color: Pal.muted, height: 1.3)),
                  ]),
                ),
                const Icon(Icons.expand_more_rounded, color: Pal.muted),
              ]),
            ),
          )
        else ...[
        _swatches('FINISH', cardFinishes, _finish, (v) => setState(() => _finish = v), (c, v) => c.data['finish'] = v,
            labels: finishLabel),
        // how much light the surface throws back when you tilt it
        Row(children: [
          Text('SHINE', style: pixel(11, color: Pal.muted)),
          const Spacer(),
          Text(_shine == 0 ? 'OFF' : '${(_shine * 100).round()}%', style: pixel(9, color: Pal.ink)),
        ]),
        Slider(
          value: _shine,
          min: 0,
          max: 2,
          divisions: 20,
          onChanged: (v) => setState(() => _shine = v),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('Tilt the preview above to see it. Matte barely shines, mirror a lot.',
              style: ui(13, color: Pal.muted)),
        ),
        _choice('THICKNESS · THE SIDE YOU SEE AS IT TILTS', cardThickness, _thick, (v) => setState(() => _thick = v),
            sample: (v) => EdgeSample(v, color: v == _thick ? onColor(_main) : _main)),
        _choice('LIGHT', cardLights, _light, (v) => setState(() => _light = v)),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
              const {
                'studio': 'Follows the material: soft on matte, sharp on mirror, streaked on brushed metal.',
                'classic': 'The original: one soft white glow, the same on every finish.',
                'window': 'Daylight through a window: two tall panes slide across as you tilt.',
                'neon': 'A coloured light from the side, in the card\'s second colour.',
              }[_light]!,
              style: ui(13, color: Pal.muted)),
        ),
        _swatches('TEXTURE', cardTextures, _texture, (v) => setState(() => _texture = v),
            (c, v) => c.data['texture'] = v,
            labels: textureLabel),
        _choice('NAME FONT', cardFonts, _font, (v) => setState(() => _font = v)),
        _choice('CORNERS', cardCorners, _corners, (v) => setState(() => _corners = v)),
        _editionPicker(),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(editionBlurb[_edition] ?? '', style: ui(13, color: Pal.muted)),
        ),
        _choice('WAX SEAL', cardSeals, _seal, (v) => setState(() => _seal = v)),
        if (_seal != 'none') ...[
          Text('PRESSED INTO THE WAX', style: pixel(11, color: Pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final em in sealEmblems.keys.where((k) => k != 'pad' || store.flag('konami') || _sealEmblem == 'pad'))
              GestureDetector(
                onTap: () => setState(() => _sealEmblem = em),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Pal.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _sealEmblem == em ? Colors.white : Pal.line, width: _sealEmblem == em ? 2 : 1),
                  ),
                  child: WaxSeal(color: sealColor(_seal), emblem: em, size: 44),
                ),
              ),
          ]),
          const SizedBox(height: 16),
        ],
        Text('STICKERS · UP TO 4', style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < stampDesigns.length; i++)
            GestureDetector(
              onTap: () {
                haptic(store.flag('haptics'));
                setState(() {
                  if (_stickers.contains(i)) {
                    _stickers.remove(i);
                  } else if (_stickers.length < 4) {
                    _stickers.add(i);
                  }
                });
              },
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                opacity: _stickers.isEmpty || _stickers.contains(i) ? 1 : 0.45,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: _stickers.contains(i) ? _main : Colors.transparent, width: 2),
                  ),
                  child: PostageStamp(design: stampDesigns[i], size: 44),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Text('YOUR OWN STICKERS · UP TO 2', style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          for (var i = 0; i < _mine.length; i++)
            GestureDetector(
              onTap: () => setState(() {
                _mine.removeAt(i);
                _place.remove('m$i');
                _fx.remove('m$i');
              }),
              child: Stack(clipBehavior: Clip.none, children: [
                MySticker(data: _mine[i], size: 44),
                const Positioned(right: -6, top: -6, child: Icon(Icons.cancel, size: 18, color: Pal.muted)),
              ]),
            ),
          if (_mine.length < 2) ...[
            OutlinedButton.icon(onPressed: _drawSticker, icon: const Icon(Icons.brush_rounded, size: 18), label: const Text('DRAW')),
            OutlinedButton.icon(onPressed: _photoSticker, icon: const Icon(Icons.photo_rounded, size: 18), label: const Text('PHOTO')),
          ],
        ]),
        if (_seal != 'none' || _stickers.isNotEmpty || _mine.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('PLACE THEM · DRAG ANYWHERE', style: pixel(11, color: Pal.muted)),
          const SizedBox(height: 10),
          ArrangeBoard(
            aspect: _aspectOf(_preview()),
            background: _boardFace(_preview()),
            place: _place,
            fx: _fx,
            selected: _picked,
            onSelect: (k) => setState(() => _picked = k),
            items: {
              if (_seal != 'none') 'seal': WaxSeal(color: sealColor(_seal), emblem: _sealEmblem, size: 30),
              for (var i = 0; i < _stickers.length; i++) 's$i': builtInSticker(_stickers[i]),
              for (var i = 0; i < _mine.length; i++) 'm$i': MySticker(data: _mine[i], size: 34),
            },
            onMoved: (k, f) => setState(() => _place[k] = f),
          ),
          const SizedBox(height: 8),
          if (_picked == null || !_boardKeys().contains(_picked))
            Text('TAP ONE TO CHANGE ITS SIZE OR TURN IT', style: pixel(9, color: Pal.muted))
          else ...[
            _fxSlider('SIZE', (_fx[_picked] ?? (1.0, defaultTurn(_picked!))).$1, 0.6, 1.8,
                (v) => setState(() => _fx[_picked!] = (v, (_fx[_picked] ?? (1.0, defaultTurn(_picked!))).$2))),
            _fxSlider('TURN', (_fx[_picked] ?? (1.0, defaultTurn(_picked!))).$2, -45, 45,
                (v) => setState(() => _fx[_picked!] = ((_fx[_picked] ?? (1.0, defaultTurn(_picked!))).$1, v))),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _place.clear();
                _fx.clear();
                _picked = null;
              }),
              child: Text('RESET SPOTS', style: pixel(10, color: Pal.muted)),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _multi('backText', 'BACK OF THE CARD', 'Anything: a note, a member number, a joke'),
        ..._inkPicker('NAME COLOUR', _nameColor, (v) => _nameColor = v, _nameWheel,
            (v) => _nameWheel = v, 'name-wheel', second),
        const SizedBox(height: 16),
        ..._inkPicker('OTHER WRITING', _subColor, (v) => _subColor = v, _subWheel,
            (v) => _subWheel = v, 'sub-wheel', second),
        const SizedBox(height: 18),
        const SizedBox(height: 8),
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
              if (v.first == 'picture' && _pix == null && _chip.isEmpty) _pickPicture();
            },
          ),
        ]),
        const SizedBox(height: 6),
        // per card: a picture you made shouldn't have to sit under a logo
        Row(children: [
          Expanded(
            child: Text('Show the logo on this card', style: ui(15, weight: FontWeight.w600)),
          ),
          Switch(value: !_hideLogo, onChanged: (v) => setState(() => _hideLogo = !v)),
        ]),
        const SizedBox(height: 8),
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
        if (_iconMode == 'picture') ...[
          Row(children: [
            Container(
              width: 96,
              height: 96,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: Pal.surface2, borderRadius: BorderRadius.circular(96 * 0.3)),
              child: _chip.isNotEmpty
                  ? Image.memory(base64Decode(_chip),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      filterQuality: _chipPx > 0 ? FilterQuality.none : FilterQuality.medium)
                  : _pix == null
                      ? Center(child: Text('NONE', style: pixel(9, color: Pal.muted)))
                      : CustomPaint(painter: PixPainter(_pix!), size: const Size.square(96)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Pick a logo from your photos, then move and pinch it into the square. Stays on your phone.',
                    style: ui(14, color: Pal.muted, height: 1.35)),
                const SizedBox(height: 10),
                SoftButton(
                    label: _pix == null && _chip.isEmpty ? 'Pick a picture' : 'Pick another',
                    onPressed: _pickPicture),
              ]),
            ),
          ]),
          if (_chip.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('PIXELS ACROSS', style: pixel(9, color: Pal.faint)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in const [0, 64, 32, 16, 12])
                GestureDetector(
                  onTap: () {
                    haptic(store.flag('haptics'));
                    setState(() {
                      _chipPx = n;
                      _chip = n == 0 ? _chipSrc : pixelateBackground(_chipSrc, n, aspect: 1);
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: _chipPx == n ? _main : Pal.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _chipPx == n ? _main : Pal.line),
                    ),
                    child: Text(n == 0 ? 'SMOOTH' : '$n×$n',
                        style: pixel(9, color: _chipPx == n ? onColor(_main) : Pal.ink)),
                  ),
                ),
            ]),
          ],
        ],
        ],
      ],
    );
  }

  /// Your own picture on the front: upload, fit, and pick how pixelly.
  Widget _bgPicker() {
    Future<void> pick() async {
      final got = await pickCardBackground(context);
      if (got == null || !mounted) return;
      setState(() {
        _bgSrc = got;
        _bg = _bgPx > 0 ? pixelateBackground(got, _bgPx) : got;
      });
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('YOUR OWN PICTURE · FRONT', style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        if (_bg.isEmpty)
          OutlinedButton.icon(
            onPressed: pick,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: const Text('UPLOAD A PICTURE'),
          )
        else ...[
          Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 110,
                height: 110 / cardAspect,
                child: Image.memory(base64Decode(_bg),
                    fit: BoxFit.cover, filterQuality: _bgPx > 0 ? FilterQuality.none : FilterQuality.medium),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                OutlinedButton(onPressed: pick, child: const Text('CHANGE')),
                TextButton(
                  onPressed: () => setState(() {
                    _bg = '';
                    _bgSrc = '';
                  }),
                  child: Text('REMOVE', style: pixel(10, color: Pal.muted)),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Text('PIXELS ACROSS', style: pixel(9, color: Pal.faint)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final n in const [0, 96, 64, 32, 16])
              GestureDetector(
                onTap: () {
                  haptic(store.flag('haptics'));
                  setState(() {
                    _bgPx = n;
                    _bg = n == 0 ? _bgSrc : pixelateBackground(_bgSrc, n);
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _bgPx == n ? _main : Pal.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _bgPx == n ? _main : Pal.line),
                  ),
                  child: Text(n == 0 ? 'SMOOTH' : '$n×${(n / cardAspect).round()}',
                      style: pixel(9, color: _bgPx == n ? onColor(_main) : Pal.ink)),
                ),
              ),
          ]),
        ],
      ]),
    );
  }

  /// Choices shown as little cards wearing each option, so you see the
  /// metal, the glass or the holo before you pick it.
  Widget _swatches(String title, List<String> values, String current, ValueChanged<String> set,
      void Function(CardItem c, String v) apply,
      {Map<String, int> locked = const {}, Map<String, String> labels = const {}}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 12, children: [
          for (final v in values)
            Builder(builder: (context) {
              final on = v == current;
              final left = locked[v] ?? 0;
              final p = _preview()..data.remove('bg');
              apply(p, v);
              return GestureDetector(
                onTap: () {
                  if (left > 0) {
                    buzz('heavy');
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                          duration: const Duration(seconds: 3),
                          content: Text('${v.toUpperCase()} OPENS AFTER $left MORE SHOWS AT THE COUNTER')));
                    return;
                  }
                  haptic(store.flag('haptics'));
                  set(v);
                },
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: on ? Colors.white : Colors.transparent, width: 2),
                    ),
                    child: SizedBox(
                      width: 86,
                      height: 86 / 1.586,
                      child: Stack(children: [
                        Positioned.fill(
                          child: CardSurface(card: p, store: store, radius: 9, decor: false, animate: false),
                        ),
                        if (left > 0)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(color: alpha(Colors.black, 0.6), borderRadius: BorderRadius.circular(9)),
                              alignment: Alignment.center,
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.lock_rounded, size: 14, color: Pal.muted),
                                Text('$left TO GO', style: pixel(7, color: Pal.muted)),
                              ]),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(labels[v] ?? v.toUpperCase(), style: pixel(8, color: on ? Colors.white : Pal.muted)),
                ]),
              );
            }),
        ]),
      ]),
    );
  }

  /// Editions you've earned, and the rest with how many shows they need.
  Widget _editionPicker() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _swatches(
        'EDITION · THE SHINE',
        cardEditions,
        _edition,
        (v) => setState(() => _edition = v),
        (c, v) => c.data['edition'] = v,
        // a card that already has an edition keeps it, earned or not
        locked: {for (final e in cardEditions) if (e != _edition) e: showsToUnlock(store, e)},
      ),
    ]);
  }

  Widget _choice(String title, List<String> values, String current, ValueChanged<String> set,
      {Widget Function(String v)? sample}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: pixel(11, color: Pal.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in values)
            GestureDetector(
              onTap: () {
                haptic(store.flag('haptics'));
                set(v);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: v == current ? _main : Pal.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: v == current ? _main : Pal.line),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (sample != null) ...[sample(v), const SizedBox(width: 8)],
                  Text(v.toUpperCase(), style: pixel(9, color: v == current ? onColor(_main) : Pal.ink)),
                ]),
              ),
            ),
        ]),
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
    final presetInks = options.map((o) => o[1]).toSet();
    final customInk = _codeInk != null && !presetInks.contains(_codeInk);
    final customPaper = !codePapers.contains(_codePaper);
    final raw = _codeInk == null ? Colors.black : Color(_codeInk!);
    final ink = _codeGuard ? safeInk(raw, paper) : raw;
    final adjusted = ink.toARGB32() != raw.toARGB32();

    Widget chip(String label, Color swatch, bool on, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              color: Pal.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: on ? Pal.ink : Pal.line, width: on ? 2 : 1),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                    color: swatch,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Pal.line)),
              ),
              const SizedBox(width: 8),
              Text(label, style: pixel(9)),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('CODE COLOUR', style: pixel(11, color: Pal.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in options)
          chip(
              o[0] as String,
              o[1] == null ? Colors.black : Color(o[1] as int),
              _codeInk == o[1] && _wheel != 'ink',
              () => setState(() {
                    _codeInk = o[1] as int?;
                    _wheel = null;
                  })),
        chip('CUSTOM', customInk ? raw : Pal.surface2, customInk || _wheel == 'ink',
            () => setState(() {
                  _codeInk ??= 0xFF111111;
                  _wheel = _wheel == 'ink' ? null : 'ink';
                })),
      ]),
      const SizedBox(height: 14),
      Text('BACKGROUND', style: pixel(11, color: Pal.muted)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final pp in codePapers)
          chip(pp == 0xFFFFFFFF ? 'WHITE' : 'CREAM', Color(pp), _codePaper == pp && _wheel != 'paper',
              () => setState(() {
                    _codePaper = pp;
                    _wheel = null;
                  })),
        chip('CUSTOM', customPaper ? paper : Pal.surface2, customPaper || _wheel == 'paper',
            () => setState(() => _wheel = _wheel == 'paper' ? null : 'paper')),
      ]),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        child: _wheel == null
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(_wheel == 'ink' ? 'PICK THE CODE COLOUR' : 'PICK THE BACKGROUND',
                      style: pixel(9, color: Pal.muted)),
                  const SizedBox(height: 10),
                  ColorWheel(
                    key: ValueKey('code-$_wheel'),
                    value: _wheel == 'ink' ? raw : paper,
                    size: 150,
                    compact: true,
                    onChanged: (c) => setState(() {
                      if (_wheel == 'ink') {
                        _codeInk = c.toARGB32();
                      } else {
                        _codePaper = c.toARGB32();
                      }
                    }),
                  ),
                ]),
              ),
      ),
      const SizedBox(height: 14),
      BarcodeView(
        code: _code.text.trim().isEmpty ? '0000000000' : _code.text.trim(),
        format: _code.text.trim().isEmpty ? 'code128' : _format,
        height: 56,
        quiet: store.number('quiet').toDouble(),
        ink: ink,
        paper: paper,
      ),
      const SizedBox(height: 12),
      ContrastMeter(ink: ink, paper: paper),
      const SizedBox(height: 6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _codeGuard,
        onChanged: (v) => setState(() => _codeGuard = v),
        title: Text('Contrast guard', style: ui(15, weight: FontWeight.w700, color: Colors.white)),
        subtitle: Text(
            adjusted
                ? 'On: your colour was nudged to reach 7:1 so it always scans'
                : 'Keeps your code at 7:1 or better so it always scans',
            style: ui(13, color: Pal.muted)),
      ),
    ]);
  }

  /// A logo picture, cropped like the card's front picture: move and pinch
  /// it into a square, then keep it smooth or turn it into pixels.
  Future<void> _pickPicture() async {
    final got = await pickCropped(context,
        aspect: 1, outWidth: 320, title: 'FIT YOUR LOGO', hint: 'WHAT\'S INSIDE THE SQUARE IS YOUR LOGO');
    if (got == null || !mounted) return;
    setState(() {
      _chipSrc = got;
      _chip = _chipPx > 0 ? pixelateBackground(got, _chipPx, aspect: 1) : got;
      _pix = null;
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
    this.artHeight = 120,
  });
  final double artHeight;
  final CardType t;
  final bool selected;
  final Color accent;
  final int index;
  final bool motion;
  final VoidCallback onTap;

  @override
  State<_TypeTile> createState() => _TypeTileState();
}

/// A few words for each type, short enough to never be cut off.
const _typeShort = <String, String>{
  'points': 'What they\'re worth, when they expire',
  'stamps': 'Tap +1, count to the free one',
  'member': 'Visits, and when it renews',
  'gift': 'Spend it, know what\'s left',
  'id': 'Library, uni or work, with due dates',
  'ticket': 'A countdown, your seats, a keepsake',
};

class _TypeTileState extends State<_TypeTile> with SingleTickerProviderStateMixin, SlowLoopState {
  // in: each tile rises, grows and fades in, one after another
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650));
  // then the icons breathe, each slightly out of step with the others
  @override
  late final loop = SlowLoop(Duration(milliseconds: 2600 + 230 * widget.index), reverse: true);

  @override
  bool get loopWanted => widget.motion && _c.isCompleted;

  @override
  void initState() {
    super.initState();
    if (!widget.motion) {
      _c.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: 70 * widget.index), () {
        if (!mounted) return;
        _c.forward().whenComplete(syncLoop);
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
    final on = widget.selected;
    final accent = widget.accent;
    return Pressable(
      onTap: widget.onTap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_c, loop]),
        builder: (context, _) {
          final v = Curves.easeOutCubic.transform(_c.value);
          final bob = Curves.easeInOut.transform(loop.value);
          return Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, 22 * (1 - v)),
              child: Transform.scale(
                scale: 0.92 + 0.08 * v,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                  decoration: BoxDecoration(
                    color: on ? Color.lerp(Pal.panel, accent, 0.12) : Pal.panel,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: on ? accent : Pal.surface2, width: on ? 2 : 1),
                    boxShadow: on ? [BoxShadow(color: alpha(accent, 0.35), blurRadius: 22)] : null,
                  ),
                  child: Column(children: [
                    Expanded(
                      child: Center(
                        child: Transform.translate(
                          offset: Offset(0, -3 * bob),
                          child: PixelArt(t.art,
                              size: math.min(88.0, widget.artHeight - 12),
                              ink: on ? accent : Pal.ink,
                              accent: accent,
                              reveal: v),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(t.title.replaceAll('.', ''),
                          maxLines: 1, style: ui(16, weight: FontWeight.w800, color: Colors.white, spacing: -0.3)),
                    ),
                    const SizedBox(height: 3),
                    Text(_typeShort[t.id] ?? t.blurb,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ui(13, color: Pal.muted, height: 1.25)),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

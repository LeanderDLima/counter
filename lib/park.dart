import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';

import 'files.dart';
import 'pixel.dart';
import 'reminders.dart';
import 'store.dart';
import 'theme.dart';

/// PARK: find your car again. An instrument panel, like a field tool.
/// GPS and the compass both work offline; nothing leaves the phone.

const _ink = Color(0xFFECE8DF);
const _dim = Color(0xFF6F6B66);
const _red = Color(0xFFE5484D);
const _panel = Color(0xFF111014);

const iconPark = [
  '############',
  '#..........#',
  '#.#######..#',
  '#.##...##..#',
  '#.##...##..#',
  '#.#######..#',
  '#.##.......#',
  '#.##.......#',
  '#.##.......#',
  '#..........#',
  '############',
  '............',
];

const _car = [
  '................',
  '................',
  '....########....',
  '...#..#..#..#...',
  '..#...#..#...#..',
  '.##############.',
  '################',
  '#aa##########aa#',
  '#aa##########aa#',
  '################',
  '.###........###.',
  '.#.#........#.#.',
  '..#..........#..',
  '................',
  '................',
  '................',
];

const levels = ['B3', 'B2', 'B1', 'G', 'P1', 'P2', 'P3', 'P4', 'P5', 'P6', 'R'];

const zones = <String, int>{
  'RED': 0xFFE5484D,
  'ORANGE': 0xFFF2A33A,
  'YELLOW': 0xFFF2D14E,
  'GREEN': 0xFF3DD68C,
  'BLUE': 0xFF4C8DF6,
  'PURPLE': 0xFFA56BFF,
  'PINK': 0xFFFF71CE,
  'WHITE': 0xFFECE8DF,
};

TextStyle _m(double s, {Color color = _ink}) => mono(s, color: color, height: 1.0);
TextStyle _p(double s, {Color color = _dim}) => pixel(s, color: color);

class ParkPage extends StatefulWidget {
  const ParkPage({super.key, required this.store, required this.active});
  final Store store;

  /// Sensors only run while the tab is on screen.
  final bool active;

  @override
  State<ParkPage> createState() => _ParkPageState();
}

class _ParkPageState extends State<ParkPage> {
  Store get store => widget.store;
  StreamSubscription<Position>? _gps;
  StreamSubscription<MagnetometerEvent>? _mag;
  StreamSubscription<AccelerometerEvent>? _acc;
  Timer? _clock;
  Position? _here;
  double _heading = 0; // radians, 0 = north
  double _hs = 0, _hc = 1; // smoothed sin/cos
  List<double>? _g;
  bool _night = false;
  String? _gpsNote;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ParkPage old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _sync() {
    if (widget.active && store.parking != null) {
      _start();
    } else {
      _stop();
    }
  }

  void _stop() {
    _gps?.cancel();
    _mag?.cancel();
    _acc?.cancel();
    _clock?.cancel();
    _gps = null;
    _mag = null;
    _acc = null;
    _clock = null;
  }

  Future<bool> _permission() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _gpsNote = 'LOCATION IS OFF · TURN IT ON FOR THE ARROW');
        return false;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        setState(() => _gpsNote = 'NO LOCATION PERMISSION · LEVEL AND SPOT STILL WORK');
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _start() async {
    _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _acc ??= accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((e) {
      _g = [e.x, e.y, e.z];
    }, onError: (_) {});
    _mag ??= magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval).listen((m) {
      final g = _g;
      if (g == null) return;
      final h = _azimuth(g, [m.x, m.y, m.z]);
      if (h == null) return;
      _hs = _hs + (math.sin(h) - _hs) * 0.15;
      _hc = _hc + (math.cos(h) - _hc) * 0.15;
      final nh = math.atan2(_hs, _hc);
      if ((nh - _heading).abs() > 0.01 && mounted) setState(() => _heading = nh);
    }, onError: (_) {});
    if (_gps == null && store.parking?['lat'] != null && await _permission()) {
      _gps = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 2),
      ).listen((p) {
        if (mounted) setState(() => _here = p);
      }, onError: (_) {});
    }
  }

  /// Tilt-compensated compass heading, like Android's getOrientation.
  static double? _azimuth(List<double> a, List<double> e) {
    final hx = e[1] * a[2] - e[2] * a[1];
    final hy = e[2] * a[0] - e[0] * a[2];
    final hz = e[0] * a[1] - e[1] * a[0];
    final nh = math.sqrt(hx * hx + hy * hy + hz * hz);
    if (nh < 0.1) return null;
    final na = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    final ax = a[0] / na, ay = a[1] / na, az = a[2] / na;
    final hxn = hx / nh, hyn = hy / nh, hzn = hz / nh;
    final my = az * hxn - ax * hzn;
    return math.atan2(hyn, my);
  }

  Future<void> _mark() async {
    final p = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => _MarkPage(store: store)),
    );
    if (p == null) return;
    await store.setParking(p);
    HapticFeedback.heavyImpact();
    final free = (p['free'] as num?)?.toDouble() ?? 0;
    if (free > 0) {
      final at = DateTime.fromMillisecondsSinceEpoch(p['at'] as int)
          .add(Duration(minutes: (free * 60).round() - 15));
      Reminders.i.parkingReminder(at, '${p['level']} ${p['zone']} ${p['spot']}');
    }
    _sync();
  }

  Future<void> _done() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: _panel,
        title: Text('BACK AT THE CAR?', style: _p(13, color: _ink)),
        content: Text('This spot goes into your history.', style: ui(14, color: _dim)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Found it')),
        ],
      ),
    );
    if (ok != true) return;
    Reminders.i.parkingReminder(null, '');
    await store.setParking(null);
    HapticFeedback.mediumImpact();
    _stop();
    setState(() => _here = null);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.parking;
        final ink = _night ? _red : _ink;
        return Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
              children: [
                Row(children: [
                  Text('Park', style: ui(40, weight: FontWeight.w800, color: Colors.white, spacing: -1.6)),
                  const Spacer(),
                  if (p != null)
                    GestureDetector(
                      onTap: () => setState(() => _night = !_night),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: _night ? _red : const Color(0xFF2A2733)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(_night ? 'RED LIGHT ON' : 'RED LIGHT', style: _p(8, color: _night ? _red : _dim)),
                      ),
                    ),
                ]),
                const SizedBox(height: 4),
                Text(p == null ? 'Mark where you parked. Find it again later.' : 'Follow the arrow back to your car.',
                    style: ui(15, color: _dim)),
                const SizedBox(height: 18),
                if (p == null) _empty() else ..._parked(p, ink),
                if (store.parkHistory.isNotEmpty) ...[
                  const SizedBox(height: 26),
                  Text('PAST SPOTS', style: _p(9)),
                  const SizedBox(height: 8),
                  for (final h in store.parkHistory.take(8)) _historyRow(h),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _empty() => Column(children: [
        Container(
          height: 260,
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PixelArt(_car, size: 120, ink: _ink, accent: _red),
                const SizedBox(height: 12),
                Text('NO CAR MARKED', style: _p(10, color: _ink)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 60,
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
            onPressed: _mark,
            child: Text('MARK MY CAR', style: _p(13, color: Colors.white)),
          ),
        ),
      ]);

  List<Widget> _parked(Map<String, dynamic> p, Color ink) {
    final at = DateTime.fromMillisecondsSinceEpoch((p['at'] as num).toInt());
    final ago = DateTime.now().difference(at);
    final lat = (p['lat'] as num?)?.toDouble();
    final lng = (p['lng'] as num?)?.toDouble();
    double? dist, bearing;
    final here = _here;
    if (here != null && lat != null && lng != null) {
      dist = Geolocator.distanceBetween(here.latitude, here.longitude, lat, lng);
      bearing = Geolocator.bearingBetween(here.latitude, here.longitude, lat, lng) * math.pi / 180;
    }
    final weak = here != null && here.accuracy > 30;
    final zoneCol = Color(zones[(p['zone'] ?? '').toString().toUpperCase()] ?? 0xFF6F6B66);
    final rate = (p['rate'] as num?)?.toDouble() ?? 0;
    final free = (p['free'] as num?)?.toDouble() ?? 0;
    final hours = ago.inMinutes / 60;
    final paid = math.max(0.0, hours - free);
    final cost = rate > 0 ? (paid.ceil() * rate) : 0.0;
    final photo = (p['photo'] ?? '').toString();
    return [
      // the parking sign
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('PARKED', style: _p(9)),
            const Spacer(),
            Text('${two(ago.inHours)}:${two(ago.inMinutes % 60)}:${two(ago.inSeconds % 60)} AGO',
                style: _m(22, color: ink)),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            _sign('LEVEL', (p['level'] ?? '—').toString(), ink),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                height: 92,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _night ? Colors.black : zoneCol,
                  border: Border.all(color: _night ? _red : zoneCol, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ZONE', style: _p(8, color: _night ? _red : onColor(zoneCol))),
                  const Spacer(),
                  FittedBox(
                    child: Text((p['zone'] ?? '—').toString().toUpperCase(),
                        style: _m(44, color: _night ? _red : onColor(zoneCol))),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            _sign('SPOT', (p['spot'] ?? '—').toString(), ink),
          ]),
          if ((p['mall'] ?? '').toString().isNotEmpty || (p['entrance'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
                [
                  if ((p['mall'] ?? '').toString().isNotEmpty) (p['mall'] as String).toUpperCase(),
                  if ((p['entrance'] ?? '').toString().isNotEmpty) 'NEAR ${(p['entrance'] as String).toUpperCase()}',
                ].join(' · '),
                style: _p(9, color: ink)),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      // compass radar
      Container(
        height: 330,
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
        child: Stack(children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Radar(heading: _heading, bearing: bearing, ink: ink, accent: _red, night: _night),
            ),
          ),
          Positioned(
            left: 16,
            top: 14,
            child: Text('${((_heading * 180 / math.pi) % 360).round().toString().padLeft(3, '0')}°',
                style: _m(26, color: ink)),
          ),
          Positioned(
            right: 16,
            top: 14,
            child: Text(
                dist == null
                    ? (lat == null ? 'NO GPS SAVED' : 'FINDING YOU…')
                    : dist < 1000
                        ? '${dist.round()} M'
                        : '${(dist / 1000).toStringAsFixed(1)} KM',
                style: _m(26, color: dist == null ? _dim : ink)),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Text(
                _gpsNote ??
                    (weak
                        ? 'GPS WEAK HERE (±${here!.accuracy.round()} M) · UNDERGROUND? FOLLOW THE SIGN ABOVE'
                        : here == null
                            ? 'HOLD THE PHONE FLAT · ARROW POINTS TO YOUR CAR'
                            : 'ACCURATE TO ±${here.accuracy.round()} M · WALK WHERE THE ARROW POINTS'),
                textAlign: TextAlign.center,
                style: _p(7, color: weak ? _red : _dim)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      if (rate > 0 || free > 0)
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('METER', style: _p(9)),
            const SizedBox(height: 6),
            Text(
                rate > 0
                    ? (cost == 0 ? 'FREE SO FAR' : '${currencyLabel} ${cost.toStringAsFixed(0)} SO FAR')
                    : 'FREE FOR ${free.toStringAsFixed(free % 1 == 0 ? 0 : 1)}H',
                style: _m(40, color: cost > 0 ? _red : ink)),
            if (free > 0) ...[
              const SizedBox(height: 8),
              Row(children: [
                for (var i = 0; i < 24; i++)
                  Expanded(
                    child: Container(
                      height: 10,
                      margin: const EdgeInsets.only(right: 2),
                      color: i < (hours / free * 24).clamp(0, 24)
                          ? (hours > free ? _red : ink)
                          : const Color(0xFF2A2733),
                    ),
                  ),
              ]),
              const SizedBox(height: 6),
              Text(
                  hours < free
                      ? 'FREE TIME ENDS ${clockLabel(at.add(Duration(minutes: (free * 60).round())))} · REMINDER 15 MIN BEFORE'
                      : 'PAST THE FREE TIME',
                  style: _p(8, color: hours < free ? _dim : _red)),
            ],
          ]),
        ),
      if (photo.isNotEmpty && File(photo).existsSync())
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                    backgroundColor: Colors.black,
                    appBar: AppBar(title: const Text('PILLAR PHOTO')),
                    body: InteractiveViewer(child: Center(child: Image.file(File(photo)))),
                  ))),
          child: Container(
            height: 150,
            margin: const EdgeInsets.only(bottom: 12),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(24)),
            child: Stack(fit: StackFit.expand, children: [
              Image.file(File(photo), fit: BoxFit.cover, cacheWidth: 900),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: Colors.black87,
                  child: Text('PILLAR PHOTO · TAP TO ZOOM', style: _p(7, color: _ink)),
                ),
              ),
            ]),
          ),
        ),
      Row(children: [
        Expanded(
          child: _btn('SHARE', () {
            SharePlus.instance.share(ShareParams(
                text: 'My car: level ${p['level']} · zone ${p['zone']} · spot ${p['spot']}'
                    '${(p['mall'] ?? '').toString().isNotEmpty ? ' · ${p['mall']}' : ''}'
                    '${lat != null ? '\nhttps://maps.google.com/?q=$lat,$lng' : ''}'));
          }),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _btn('MAPS', lat == null
              ? null
              : () async {
                  try {
                    await AndroidIntent(action: 'action_view', data: 'geo:$lat,$lng?q=$lat,$lng(My car)').launch();
                  } catch (_) {}
                }),
        ),
        const SizedBox(width: 8),
        Expanded(child: _btn('EDIT', _mark)),
      ]),
      const SizedBox(height: 8),
      SizedBox(
        height: 58,
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: _red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
          onPressed: _done,
          child: Text("I'M BACK AT THE CAR", style: _p(12, color: Colors.white)),
        ),
      ),
    ];
  }

  Widget _sign(String label, String value, Color ink) => Container(
        width: 92,
        height: 92,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: ink, width: 2),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: _p(8, color: ink)),
          const Spacer(),
          FittedBox(child: Text(value.toUpperCase(), style: _m(44, color: ink))),
        ]),
      );

  Widget _btn(String label, VoidCallback? onTap) => GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap();
              },
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: onTap == null ? const Color(0xFF2A2733) : _ink),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(label, style: _p(9, color: onTap == null ? _dim : _ink)),
        ),
      );

  Widget _historyRow(Map<String, dynamic> h) {
    final at = DateTime.fromMillisecondsSinceEpoch(((h['at'] ?? 0) as num).toInt());
    final zc = Color(zones[(h['zone'] ?? '').toString().toUpperCase()] ?? 0xFF6F6B66);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF1E1C24)))),
      child: Row(children: [
        Container(width: 10, height: 10, color: zc),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
              '${h['level'] ?? ''} · ${(h['zone'] ?? '').toString().toUpperCase()} · ${h['spot'] ?? ''}'
              '${(h['mall'] ?? '').toString().isNotEmpty ? '  ${h['mall']}' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _m(20)),
        ),
        Text(dateLabel(at).toUpperCase(), style: _p(7)),
      ]),
    );
  }
}

/// Faint pixel grid, like graph paper on an instrument.
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF1A1820);
    for (var x = 0.0; x < size.width; x += 12) {
      for (var y = 0.0; y < size.height; y += 12) {
        canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => false;
}

/// A rotating compass card with N/E/S/W and a red arrow to the car.
class _Radar extends CustomPainter {
  _Radar({required this.heading, required this.bearing, required this.ink, required this.accent, required this.night});
  final double heading;
  final double? bearing;
  final Color ink;
  final Color accent;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 6);
    final r = math.min(size.width, size.height) / 2 - 46;
    final dot = Paint()..color = ink;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-heading);
    // ticks as pixel squares
    for (var i = 0; i < 72; i++) {
      final a = i * math.pi / 36;
      final long = i % 9 == 0;
      final len = long ? 14 : 6;
      for (var k = 0; k < len; k += 3) {
        final o = Offset(math.sin(a) * (r - k), -math.cos(a) * (r - k));
        canvas.drawRect(Rect.fromCenter(center: o, width: 3, height: 3), dot);
      }
    }
    // ring
    for (var i = 0; i < 180; i++) {
      final a = i * math.pi / 90;
      canvas.drawRect(
          Rect.fromCenter(center: Offset(math.sin(a) * (r + 6), -math.cos(a) * (r + 6)), width: 2, height: 2),
          Paint()..color = ink.withValues(alpha: 0.5));
    }
    void letter(String t, double a, Color col) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: mono(30, color: col)),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = Offset(math.sin(a) * (r - 34), -math.cos(a) * (r - 34));
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(heading);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    letter('N', 0, accent);
    letter('E', math.pi / 2, ink);
    letter('S', math.pi, ink);
    letter('W', 3 * math.pi / 2, ink);
    // arrow to the car, in world space
    if (bearing != null) {
      final a = bearing!;
      final tip = Offset(math.sin(a) * (r - 4), -math.cos(a) * (r - 4));
      final p = Paint()..color = accent;
      for (var t = 0.0; t < 1; t += 0.04) {
        final o = Offset.lerp(Offset.zero, tip, t)!;
        canvas.drawRect(Rect.fromCenter(center: o, width: 5, height: 5), p);
      }
      canvas.drawCircle(tip, 9, p);
      canvas.drawCircle(tip, 4, Paint()..color = night ? Colors.black : Colors.white);
    }
    canvas.restore();
    // fixed "you" marker at the top: the way you face
    final me = Paint()..color = ink;
    final path = Path()
      ..moveTo(c.dx, c.dy - r - 26)
      ..lineTo(c.dx - 8, c.dy - r - 12)
      ..lineTo(c.dx + 8, c.dy - r - 12)
      ..close();
    canvas.drawPath(path, me);
    canvas.drawCircle(c, 5, me);
  }

  @override
  bool shouldRepaint(covariant _Radar old) =>
      old.heading != heading || old.bearing != bearing || old.ink != ink || old.night != night;
}

/// Mark the spot: a quick, chunky form like an elevator panel.
class _MarkPage extends StatefulWidget {
  const _MarkPage({required this.store});
  final Store store;

  @override
  State<_MarkPage> createState() => _MarkPageState();
}

class _MarkPageState extends State<_MarkPage> {
  late final Map<String, dynamic> _old = widget.store.parking ?? {};
  late String _level = (_old['level'] ?? 'P1').toString();
  late String _zone = (_old['zone'] ?? 'BLUE').toString().toUpperCase();
  late final _spot = TextEditingController(text: (_old['spot'] ?? '').toString());
  late final _mall = TextEditingController(text: (_old['mall'] ?? '').toString());
  late final _near = TextEditingController(text: (_old['entrance'] ?? '').toString());
  late final _rate = TextEditingController(text: _old['rate'] == null ? '' : '${_old['rate']}');
  late final _free = TextEditingController(text: _old['free'] == null ? '' : '${_old['free']}');
  late String _photo = (_old['photo'] ?? '').toString();
  Position? _pos;
  String _gps = 'TAP TO SAVE GPS';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_old['lat'] != null) _gps = 'GPS SAVED EARLIER';
    _locate();
  }

  @override
  void dispose() {
    for (final c in [_spot, _mall, _near, _rate, _free]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _busy = true;
      _gps = 'FINDING GPS…';
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _gps = 'LOCATION IS OFF · TAP TO RETRY');
        return;
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        setState(() => _gps = 'NO PERMISSION · LEVEL AND SPOT STILL WORK');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
      );
      setState(() {
        _pos = pos;
        _gps = '${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} · ±${pos.accuracy.round()} M';
      });
    } catch (_) {
      setState(() => _gps = 'NO GPS FIX (UNDERGROUND?) · TAP TO RETRY');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _snap() async {
    final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 80);
    if (x == null) return;
    final r = await saveCardFile('parking', 'pillar.jpg', await x.readAsBytes());
    setState(() => _photo = (r['path'] ?? '').toString());
  }

  void _save() {
    final lat = _pos?.latitude ?? (_old['lat'] as num?)?.toDouble();
    final lng = _pos?.longitude ?? (_old['lng'] as num?)?.toDouble();
    Navigator.of(context).pop(<String, dynamic>{
      'level': _level,
      'zone': _zone,
      'spot': _spot.text.trim(),
      'mall': _mall.text.trim(),
      'entrance': _near.text.trim(),
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (_photo.isNotEmpty) 'photo': _photo,
      if (double.tryParse(_rate.text.trim()) != null) 'rate': double.parse(_rate.text.trim()),
      if (double.tryParse(_free.text.trim()) != null) 'free': double.parse(_free.text.trim()),
      'at': _old['at'] ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Widget build(BuildContext context) {
    final malls = widget.store.parkHistory
        .map((h) => (h['mall'] ?? '').toString())
        .where((m) => m.isNotEmpty)
        .toSet()
        .take(5)
        .toList();
    InputDecoration deco(String l, String h) => InputDecoration(labelText: l, hintText: h);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('MARK MY CAR', style: _p(13, color: _ink)),
        actions: [TextButton(onPressed: _save, child: Text('SAVE', style: _p(12, color: _red)))],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        Text('LEVEL', style: _p(9)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(20)),
          child: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final l in levels)
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _level = l);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 58,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _level == l ? _red : Colors.black,
                    border: Border.all(color: _level == l ? _red : const Color(0xFF3A3742), width: 2),
                    boxShadow: _level == l ? [BoxShadow(color: _red.withValues(alpha: 0.6), blurRadius: 14)] : null,
                  ),
                  child: Text(l, style: _m(26, color: _level == l ? Colors.white : _ink)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        Text('ZONE', style: _p(9)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final z in zones.entries)
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _zone = z.key);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _zone == z.key ? Color(z.value) : Colors.transparent,
                  border: Border.all(color: Color(z.value), width: 2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(z.key, style: _p(9, color: _zone == z.key ? onColor(Color(z.value)) : Color(z.value))),
              ),
            ),
          for (final l in ['A', 'B', 'C', 'D', 'E', 'F'])
            GestureDetector(
              onTap: () => setState(() => _zone = l),
              child: Container(
                width: 46,
                padding: const EdgeInsets.symmetric(vertical: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _zone == l ? _ink : Colors.transparent,
                  border: Border.all(color: _ink, width: 2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(l, style: _p(9, color: _zone == l ? Colors.black : _ink)),
              ),
            ),
        ]),
        const SizedBox(height: 18),
        TextField(
          controller: _spot,
          textCapitalization: TextCapitalization.characters,
          style: _m(40),
          decoration: deco('SPOT / BAY NUMBER', '47'),
        ),
        const SizedBox(height: 12),
        TextField(controller: _mall, textCapitalization: TextCapitalization.words, style: ui(17, color: Colors.white),
            decoration: deco('WHERE', 'e.g. Mall of the Emirates')),
        if (malls.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final m in malls) ActionChip(label: Text(m), onPressed: () => setState(() => _mall.text = m)),
          ]),
        ],
        const SizedBox(height: 12),
        TextField(controller: _near, textCapitalization: TextCapitalization.sentences, style: ui(17, color: Colors.white),
            decoration: deco('NEAR / ENTRANCE', 'e.g. by the Carrefour lift')),
        const SizedBox(height: 18),
        Text('LOCATION', style: _p(9)),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _busy ? null : _locate,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(Icons.my_location_rounded, color: _pos != null ? _red : _dim, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(_gps, style: _p(8, color: _pos != null ? _ink : _dim))),
              if (_busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _snap,
          child: Container(
            height: _photo.isEmpty ? 64 : 160,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF2A2733)),
            ),
            child: _photo.isEmpty
                ? Center(child: Text('+ PHOTO OF THE PILLAR OR SIGN', style: _p(9, color: _ink)))
                : Image.file(File(_photo), fit: BoxFit.cover, width: double.infinity),
          ),
        ),
        const SizedBox(height: 18),
        Text('PAID PARKING (OPTIONAL)', style: _p(9)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: _m(28),
              decoration: deco('$currencyLabel PER HOUR', '10'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _free,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: _m(28),
              decoration: deco('FREE HOURS', '4'),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        SizedBox(
          height: 58,
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _red,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
            onPressed: _save,
            child: Text('SAVE MY SPOT', style: _p(12, color: Colors.white)),
          ),
        ),
      ]),
    );
  }
}

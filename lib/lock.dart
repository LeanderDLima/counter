import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import 'pixel.dart';
import 'store.dart';
import 'theme.dart';

final _auth = LocalAuthentication();

/// Fingerprint, face or the phone's own PIN. Returns true when unlocked.
Future<bool> authenticate(String reason) async {
  try {
    if (!await _auth.isDeviceSupported()) return false;
    return await _auth.authenticate(
      localizedReason: reason,
      persistAcrossBackgrounding: true,
    );
  } catch (_) {
    return false;
  }
}

const _padlock = [
  '............',
  '....####....',
  '...#....#...',
  '..#......#..',
  '..#......#..',
  '.##########.',
  '.##########.',
  '.####..####.',
  '.####..####.',
  '.#####.####.',
  '.##########.',
  '............',
];

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.store, required this.onUnlocked});
  final Store store;
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _try());
  }

  Future<void> _try() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await authenticate('Unlock COUNTER');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !ok;
    });
    if (ok) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.store.accent;
    return Material(
      color: Colors.black,
      child: Stack(children: [
        const Positioned.fill(child: Scanlines(opacity: 0.3)),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Container(
                      color: c,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text('L-01', style: mono(22, color: Colors.black))),
                  const SizedBox(width: 8),
                  Text('LOCKED', style: mono(24, color: c)),
                ]),
                const Spacer(),
                Center(child: PixelArt(_padlock, size: 130, ink: c, accent: c)),
                const SizedBox(height: 24),
                Text('COUNTER IS LOCKED',
                    textAlign: TextAlign.center, style: mono(40, color: c)),
                Text(
                    _failed
                        ? 'NOT UNLOCKED. TRY AGAIN.'
                        : 'USE YOUR FINGERPRINT, FACE OR PHONE PIN',
                    textAlign: TextAlign.center,
                    style: mono(22, color: alpha(c, 0.75))),
                const Spacer(),
                SizedBox(
                  height: 60,
                  child: OutlinedButton(
                    onPressed: _busy ? null : _try,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: c, width: 2),
                      shape: const RoundedRectangleBorder(),
                      foregroundColor: c,
                    ),
                    child: Text('[ UNLOCK ]', style: mono(30, color: c)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

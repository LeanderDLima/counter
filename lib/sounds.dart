import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Tiny retro sounds, synthesised in code (square waves, like an old
/// handheld). No sound files, nothing downloaded. They use the phone's
/// system-sounds volume and never pause your music.
class Sfx {
  Sfx._();
  static final Sfx i = Sfx._();

  bool enabled = true;

  /// square (classic handheld) | soft (triangle) | blip (sine)
  String set = 'square';

  /// 0 to 100.
  int volume = 60;
  final Map<String, Uint8List> _wav = {};
  final List<AudioPlayer> _pool = [];
  int _next = 0;
  bool _ready = false;

  static final _ctx = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.assistanceSonification,
      audioFocus: AndroidAudioFocus.none,
    ),
  );

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    _build();
    for (var n = 0; n < 4; n++) {
      final p = AudioPlayer();
      try {
        await p.setAudioContext(_ctx);
        await p.setReleaseMode(ReleaseMode.stop);
      } catch (_) {}
      _pool.add(p);
    }
  }

  /// Changes the sound set or volume and rebuilds the sounds.
  void configure(String newSet, int newVolume) {
    final rebuild = newSet != set;
    set = newSet;
    volume = newVolume.clamp(0, 100);
    if (rebuild && _ready) _build();
  }

  void _build() {
    // name: list of (frequency Hz, milliseconds); 0 Hz = rest
    const tunes = <String, List<List<int>>>{
      'tap': [[1760, 14]],
      'key': [[2400, 8]],
      'soft': [[880, 18]],
      'next': [[988, 30], [1319, 40]],
      'back': [[1319, 30], [988, 40]],
      'boot': [[523, 70], [0, 20], [659, 70], [0, 20], [784, 70], [0, 20], [1047, 160]],
      'stamp': [[392, 25], [784, 45], [1175, 60]],
      'chest': [[523, 60], [659, 60], [784, 60], [1047, 60], [1319, 90], [1568, 200]],
      'error': [[220, 80], [0, 30], [196, 120]],
      'open': [[659, 30], [988, 30], [1319, 50]],
      'print': [[1200, 10], [0, 10], [1200, 10], [0, 10], [1200, 10], [0, 10], [1600, 30]],
    };
    tunes.forEach((k, v) => _wav[k] = _synth(v, set));
  }

  Future<void> play(String name, {double volume = 0.35}) async {
    if (!enabled || !_ready || this.volume == 0) return;
    volume = volume * this.volume / 60;
    if (volume > 1) volume = 1;
    final b = _wav[name];
    if (b == null || _pool.isEmpty) return;
    final p = _pool[_next];
    _next = (_next + 1) % _pool.length;
    try {
      await p.stop();
      await p.play(BytesSource(b, mimeType: 'audio/wav'), volume: volume);
    } catch (_) {}
  }

  static Uint8List _synth(List<List<int>> notes, String wave) {
    const rate = 22050;
    final samples = <int>[];
    for (final n in notes) {
      final f = n[0];
      final len = (rate * n[1] / 1000).round();
      for (var s = 0; s < len; s++) {
        if (f == 0) {
          samples.add(0);
          continue;
        }
        final t = s / rate;
        final ph = (f * t) % 1.0;
        final double square;
        if (wave == 'soft') {
          square = ph < 0.5 ? 4 * ph - 1 : 3 - 4 * ph; // triangle
        } else if (wave == 'blip') {
          square = math.sin(2 * math.pi * f * t); // sine
        } else {
          square = ph < 0.5 ? 1.0 : -1.0;
        }
        // quick attack and release so it clicks softly instead of popping
        final env = math.min(1.0, math.min(s / 60, (len - s) / 120));
        samples.add((square * env * 9000).round());
      }
    }
    final data = ByteData(44 + samples.length * 2);
    void str(int o, String v) {
      for (var k = 0; k < v.length; k++) {
        data.setUint8(o + k, v.codeUnitAt(k));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var k = 0; k < samples.length; k++) {
      data.setInt16(44 + k * 2, samples[k], Endian.little);
    }
    return data.buffer.asUint8List();
  }
}

/// Shorthand.
void sfx(String name) => Sfx.i.play(name);

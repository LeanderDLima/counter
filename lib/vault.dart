import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Where card pictures live on disk.
///
/// Cards keep their pictures (front picture, logo, drawn and photo stickers,
/// pen notes) as long strings in their data. Saving every card as one block
/// meant rewriting all of those pictures on every stamp or edit, which grows
/// slow and heavy with a big wallet. Now a big string is written once to its
/// own file, named by its content, and the save keeps only a short reference
/// to it. In memory nothing changes, so the rest of the app, backups and
/// sharing see the full pictures exactly as before.
class Vault {
  Vault._();

  static Directory? _dir;

  /// Strings at least this long go to a file.
  static const _min = 2048;

  /// What a saved reference looks like.
  static const _tag = '@pic:';

  /// Strings already written this session, by identity, so a save doesn't
  /// re-hash pictures that haven't changed.
  static final Map<int, List<Object>> _known = {};

  static Future<void> init() async {
    try {
      final base = await getApplicationSupportDirectory();
      final d = Directory('${base.path}/pictures');
      await d.create(recursive: true);
      _dir = d;
    } catch (_) {
      // no folder: pictures simply stay inside the save, as they always did
      _dir = null;
    }
  }

  /// Tests point the vault at a temporary folder instead of the app's own.
  static void useFolderForTests(Directory? d) {
    _dir = d;
    _known.clear();
  }

  /// A short, stable name for a picture's content (64-bit FNV-1a).
  static String _hash(String s) {
    var h = 0xcbf29ce484222325;
    for (var i = 0; i < s.length; i++) {
      h ^= s.codeUnitAt(i);
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${h.toUnsigned(64).toRadixString(16)}-${s.length}';
  }

  /// For saving: big strings anywhere in [v] become references to files.
  static dynamic out(dynamic v) {
    final dir = _dir;
    if (dir == null) return v;
    if (v is String) {
      if (v.length < _min || v.startsWith(_tag)) return v;
      final id = identityHashCode(v);
      final k = _known[id];
      if (k != null && identical(k[0], v)) return k[1];
      final h = _hash(v);
      try {
        final f = File('${dir.path}/$h');
        if (!f.existsSync()) {
          // written beside, then renamed into place: a half-written picture
          // never takes the real name
          final tmp = File('${f.path}.part');
          tmp.writeAsStringSync(v, flush: true);
          tmp.renameSync(f.path);
        }
      } catch (_) {
        return v; // couldn't write it: keep the picture inside the save
      }
      final ref = '$_tag$h';
      _known[id] = [v, ref];
      return ref;
    }
    if (v is List) return v.map(out).toList();
    if (v is Map) return v.map((k, x) => MapEntry(k, out(x)));
    return v;
  }

  /// For loading: references become the pictures again. A reference whose
  /// file is gone is dropped, so a missing picture never breaks a card.
  static dynamic back(dynamic v) {
    if (v is String) {
      if (!v.startsWith(_tag)) return v;
      final dir = _dir;
      if (dir == null) return null;
      try {
        final f = File('${dir.path}/${v.substring(_tag.length)}');
        if (!f.existsSync()) return null;
        final s = f.readAsStringSync();
        _known[identityHashCode(s)] = [s, v];
        return s;
      } catch (_) {
        return null;
      }
    }
    if (v is List) return v.map(back).where((x) => x != null).toList();
    if (v is Map) {
      final m = <String, dynamic>{};
      v.forEach((k, x) {
        final b = back(x);
        if (b != null) m['$k'] = b;
      });
      return m;
    }
    return v;
  }

  /// Full reset: every picture goes.
  static Future<void> clear() async {
    _known.clear();
    final dir = _dir;
    if (dir == null) return;
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
    } catch (_) {}
  }

  /// Removes picture files no saved card points to any more (a picture you
  /// replaced or a card you deleted). Only files a day old or more, so a
  /// save in flight is never caught out.
  static Future<void> sweep(String saved) async {
    final dir = _dir;
    if (dir == null) return;
    try {
      final used = RegExp('$_tag([0-9a-f]+-[0-9]+)').allMatches(saved).map((m) => m.group(1)).toSet();
      final dayAgo = DateTime.now().subtract(const Duration(days: 1));
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final name = e.uri.pathSegments.last;
        if (used.contains(name)) continue;
        if ((await e.lastModified()).isAfter(dayAgo)) continue;
        await e.delete();
      }
      _known.removeWhere((_, k) => !used.contains((k[1] as String).substring(_tag.length)));
    } catch (_) {}
  }
}

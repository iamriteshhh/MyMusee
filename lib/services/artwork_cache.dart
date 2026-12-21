import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Persists extracted embedded artwork and user-chosen playlist/track cover images locally.
class ArtworkCache {
  Directory? _dir;

  Future<Directory> _ensureDir() async {
    if (_dir != null) return _dir!;
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'artwork'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  /// Stores artwork bytes deduplicated by SHA-256 hash and returns the saved file path.
  Future<String> saveBytes(Uint8List bytes, {String ext = 'jpg'}) async {
    final dir = await _ensureDir();
    final digest = sha256.convert(bytes).toString().substring(0, 20);
    final safeExt = ext.replaceAll('.', '').toLowerCase();
    final file = File(p.join(dir.path, '$digest.$safeExt'));
    if (!await file.exists()) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }

  Future<String> copyFile(String sourcePath) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    final rawExt = p.extension(sourcePath).replaceAll('.', '');
    return saveBytes(bytes, ext: rawExt.isEmpty ? 'jpg' : rawExt);
  }
}

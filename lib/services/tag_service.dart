import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_taglib/flutter_taglib.dart';
import 'package:path/path.dart' as p;

import '../models/domain.dart';
import 'artwork_cache.dart';

/// Abstraction over TagLib for reading and explicitly writing audio file metadata.
class TagService {
  TagService(this.artworkCache);

  final ArtworkCache artworkCache;

  bool get isSupported => TagLibFile.isSupported;

  /// Reads metadata, duration, embedded lyrics, and optional cover artwork for one file.
  Future<BatchTagMetadata?> readFile(
    String pathOrUri, {
    bool readCover = true,
  }) async {
    try {
      return await TagLibFile.readMetadataAsync(
        pathOrUri,
        audioPropertiesStyle: TagLibAudioPropertiesStyle.average,
        readCover: readCover,
      );
    } catch (_) {
      return null;
    }
  }

  /// Reads metadata for a chunk of files on worker isolates off the UI thread.
  Future<List<BatchTagMetadata>> readBatch(
    List<String> paths, {
    bool readCover = true,
    void Function(int done, int total)? onProgress,
  }) async {
    if (paths.isEmpty) return const [];
    try {
      return await TagLibFile.readBatchAsync(
        paths,
        audioPropertiesStyle: TagLibAudioPropertiesStyle.fast,
        readCover: readCover,
        onProgress: onProgress,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Explicitly writes user-confirmed metadata, artwork, and lyrics into the audio file.
  /// Never called automatically; only after explicit user confirmation.
  Future<TagWriteResult> writeTags({
    required String pathOrUri,
    required String title,
    required String artist,
    required String album,
    String? lyrics,
    String? newArtworkPath,
  }) async {
    if (!isSupported) {
      return const TagWriteResult(
        success: false,
        message: 'Tag writing is unavailable on this platform. Edits stay saved in MyMuse.',
      );
    }

    TagLibFile? file;
    try {
      file = await TagLibFile.openAsync(
        pathOrUri,
        writeAccess: true,
        audioPropertiesStyle: TagLibAudioPropertiesStyle.none,
      );
      if (file == null) {
        final detail = TagLibFile.lastError ?? 'Permission denied or file cannot be opened.';
        return TagWriteResult(
          success: false,
          message: 'Could not open file for writing: $detail',
        );
      }

      file.title = title;
      file.artist = artist;
      file.album = album;

      if (lyrics != null) {
        file.setProperties({
          TagProperties.lyrics: lyrics.trim().isEmpty ? const [] : [lyrics],
        });
      }

      if (newArtworkPath != null && newArtworkPath.isNotEmpty) {
        final imgFile = File(newArtworkPath);
        if (await imgFile.exists()) {
          final Uint8List bytes = await imgFile.readAsBytes();
          final ext = p.extension(newArtworkPath).toLowerCase();
          final mime = ext == '.png' ? 'image/png' : 'image/jpeg';
          file.setCover(data: bytes, mimeType: mime);
        }
      }

      final ok = file.save();
      if (!ok) {
        final detail = TagLibFile.lastError ?? 'File format may not support writing these tags.';
        return TagWriteResult(
          success: false,
          message: 'Writing failed: $detail',
        );
      }

      return const TagWriteResult(
        success: true,
        message: 'Saved changes into the audio file.',
      );
    } catch (e) {
      return TagWriteResult(
        success: false,
        message: 'Unable to write tags: $e',
      );
    } finally {
      file?.close();
    }
  }

  /// Phase 0 diagnostic round-trip helper: reads tags and reports audio properties.
  Future<String> runReadDiagnostic(String pathOrUri) async {
    final meta = await readFile(pathOrUri, readCover: true);
    if (meta == null || !meta.success) {
      return 'TagLib read failed for "$pathOrUri" (${TagLibFile.lastError ?? "unknown error"}).';
    }
    final coverInfo = meta.hasCover
        ? '${meta.coverData?.length ?? 0} bytes'
        : 'none';
    return 'Format: ${meta.format.isEmpty ? "unknown" : meta.format}\n'
        'Title: ${meta.title.isEmpty ? "(empty)" : meta.title}\n'
        'Artist: ${meta.artist.isEmpty ? "(empty)" : meta.artist}\n'
        'Album: ${meta.album.isEmpty ? "(empty)" : meta.album}\n'
        'Duration: ${meta.duration.inSeconds}s | ${meta.bitrate} kbps | ${meta.sampleRate} Hz\n'
        'Cover: $coverInfo | Lyrics chars: ${meta.lyrics.length}';
  }
}

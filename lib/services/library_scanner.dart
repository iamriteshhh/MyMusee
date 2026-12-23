import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/domain.dart';
import '../ui/utils/formatters.dart';
import 'artwork_cache.dart';
import 'tag_service.dart';

const Set<String> kSupportedAudioExtensions = {
  '.mp3',
  '.m4a',
  '.flac',
  '.wav',
  '.ogg',
  '.opus',
  '.aac',
  '.wma',
  '.alac',
  '.webm',
};

/// Discovered file descriptor emitted by the off-UI-thread Windows folder walker.
class _WalkedFile {
  const _WalkedFile({
    required this.path,
    required this.sizeBytes,
    required this.modifiedMs,
  });

  final String path;
  final int sizeBytes;
  final int modifiedMs;
}

/// Platform-aware library scanner:
/// - Android: Kotlin `MethodChannel("com.mymuse/media_store")` querying MediaStore.
/// - Windows/Desktop: background `Isolate` recursive folder walk + chunked TagLib reads.
class LibraryScannerService {
  LibraryScannerService(this.tagService, this.artworkCache);

  static const MethodChannel _channel = MethodChannel('com.mymuse/media_store');

  final TagService tagService;
  final ArtworkCache artworkCache;

  bool _cancelRequested = false;

  void requestCancel() {
    _cancelRequested = true;
    if (Platform.isAndroid) {
      _channel.invokeMethod<void>('cancelScan').catchError((_) {});
    }
  }

  Future<AppPermissionStatus> checkPermission() async {
    if (!Platform.isAndroid) {
      return AppPermissionStatus.granted;
    }
    try {
      final raw = await _channel.invokeMethod<String>('checkAudioPermission');
      return _parsePermission(raw);
    } catch (_) {
      return AppPermissionStatus.denied;
    }
  }

  Future<AppPermissionStatus> requestPermission() async {
    if (!Platform.isAndroid) {
      return AppPermissionStatus.granted;
    }
    try {
      final raw = await _channel.invokeMethod<String>('requestAudioPermission');
      return _parsePermission(raw);
    } catch (_) {
      return AppPermissionStatus.denied;
    }
  }

  Future<void> openAppSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } catch (_) {
      // The settings screen is unavailable; the banner text still explains it.
    }
  }

  Future<List<String>> listAndroidFolders() async {
    if (!Platform.isAndroid) return const [];
    try {
      final list = await _channel.invokeListMethod<String>('listAudioFolders');
      return list ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<({List<ScannedAudioFile> files, bool cancelled})> scan({
    required List<String> folders,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    onProgress?.call(
      const ScanProgress(
        isScanning: true,
        foundCount: 0,
        processedCount: 0,
        currentLabel: 'Looking for audio files...',
      ),
    );

    if (Platform.isAndroid) {
      return _scanAndroid(folders: folders, onProgress: onProgress);
    }
    return _scanWindowsFolders(folders: folders, onProgress: onProgress);
  }

  Future<({List<ScannedAudioFile> files, bool cancelled})> _scanAndroid({
    required List<String> folders,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final rawItems = await _channel.invokeListMethod<Map<dynamic, dynamic>>(
          'scanAudioFiles',
          {'folderFilters': folders},
        ) ??
        const [];

    if (_cancelRequested) {
      return (files: const <ScannedAudioFile>[], cancelled: true);
    }

    final files = <ScannedAudioFile>[];
    final albumArtCacheById = <int, String?>{};
    final total = rawItems.length;
    onProgress?.call(
      ScanProgress(
        isScanning: true,
        foundCount: total,
        processedCount: 0,
        currentLabel: 'Reading library details...',
      ),
    );

    for (int i = 0; i < rawItems.length; i++) {
      if (_cancelRequested) {
        return (files: files, cancelled: true);
      }
      final m = rawItems[i];
      final sourceUri = (m['sourceUri'] as String?) ?? '';
      if (sourceUri.isEmpty) continue;
      final filePath = m['filePath'] as String?;
      final albumId = (m['albumId'] as num?)?.toInt() ?? 0;
      String? artPath;
      if (albumId > 0) {
        if (albumArtCacheById.containsKey(albumId)) {
          artPath = albumArtCacheById[albumId];
        } else {
          try {
            final bytes = await _channel.invokeMethod<Uint8List>(
              'getAlbumArt',
              {'albumId': albumId},
            );
            if (bytes != null && bytes.isNotEmpty) {
              artPath = await artworkCache.saveBytes(bytes);
            }
          } catch (_) {
            artPath = null;
          }
          albumArtCacheById[albumId] = artPath;
        }
      }
      final rawTitle = (m['title'] as String?)?.trim() ?? '';
      final displayName = (m['displayName'] as String?)?.trim() ?? '';
      final title = rawTitle.isNotEmpty
          ? rawTitle
          : fallbackTitleFromPath(displayName.isNotEmpty ? displayName : sourceUri);
      final rawArtist = (m['artist'] as String?)?.trim() ?? '';
      final artist = rawArtist == '<unknown>' ? '' : rawArtist;
      final rawAlbum = (m['album'] as String?)?.trim() ?? '';
      final album = rawAlbum == '<unknown>' ? '' : rawAlbum;
      final durationMs = (m['durationMs'] as num?)?.toInt() ?? 0;
      final sizeBytes = (m['sizeBytes'] as num?)?.toInt() ?? 0;
      final modifiedMs = (m['modifiedMs'] as num?)?.toInt() ?? 0;
      final addedMs = (m['addedMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch;
      final year = (m['year'] as num?)?.toInt();
      // MediaStore stores disc 1, track 3 as 1003.
      final trackNum = ((m['trackNumber'] as num?)?.toInt() ?? 0) % 1000;
      final format = filePath != null && filePath.isNotEmpty
          ? p.extension(filePath).replaceAll('.', '').toUpperCase()
          : null;

      files.add(
        ScannedAudioFile(
          sourceUri: sourceUri,
          filePath: filePath,
          sizeBytes: sizeBytes,
          modifiedMs: modifiedMs,
          title: title,
          artist: artist,
          album: album,
          durationMs: durationMs,
          dateAddedMs: addedMs > 0 ? addedMs : DateTime.now().millisecondsSinceEpoch,
          year: (year != null && year > 0) ? year : null,
          trackNumber: trackNum > 0 ? trackNum : null,
          artworkPath: artPath,
          format: format,
        ),
      );

      if ((i + 1) % 25 == 0 || i == rawItems.length - 1) {
        onProgress?.call(
          ScanProgress(
            isScanning: true,
            foundCount: total,
            processedCount: i + 1,
            currentLabel: title,
          ),
        );
      }
    }

    return (files: files, cancelled: false);
  }

  Future<({List<ScannedAudioFile> files, bool cancelled})> _scanWindowsFolders({
    required List<String> folders,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    if (folders.isEmpty) {
      return (files: const <ScannedAudioFile>[], cancelled: false);
    }

    final walked = await Isolate.run(() => _walkFoldersSync(folders));
    if (_cancelRequested) {
      return (files: const <ScannedAudioFile>[], cancelled: true);
    }

    final total = walked.length;
    onProgress?.call(
      ScanProgress(
        isScanning: true,
        foundCount: total,
        processedCount: 0,
        currentLabel: 'Reading audio tags...',
      ),
    );

    final results = <ScannedAudioFile>[];
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    const chunkSize = 40;

    for (int start = 0; start < walked.length; start += chunkSize) {
      if (_cancelRequested) {
        return (files: results, cancelled: true);
      }
      final end = (start + chunkSize).clamp(0, walked.length);
      final chunk = walked.sublist(start, end);
      final paths = [for (final f in chunk) f.path];

      final tagList = tagService.isSupported
          ? await tagService.readBatch(paths, readCover: true)
          : const [];

      final tagByPath = {for (final m in tagList) m.path: m};

      for (int i = 0; i < chunk.length; i++) {
        if (_cancelRequested) {
          return (files: results, cancelled: true);
        }
        final item = chunk[i];
        final meta = tagByPath[item.path];

        String? artPath;
        if (meta != null && meta.coverData != null && meta.coverData!.isNotEmpty) {
          try {
            artPath = await artworkCache.saveBytes(meta.coverData!);
          } catch (_) {
            artPath = null;
          }
        }

        final title = (meta != null && meta.title.trim().isNotEmpty)
            ? meta.title.trim()
            : fallbackTitleFromPath(item.path);
        final artist = meta?.artist.trim() ?? '';
        final album = meta?.album.trim() ?? '';
        final format = (meta != null && meta.format.trim().isNotEmpty)
            ? meta.format.trim().toUpperCase()
            : p.extension(item.path).replaceAll('.', '').toUpperCase();

        results.add(
          ScannedAudioFile(
            sourceUri: Uri.file(item.path).toString(),
            filePath: item.path,
            sizeBytes: item.sizeBytes,
            modifiedMs: item.modifiedMs,
            title: title,
            artist: artist,
            album: album,
            durationMs: meta?.duration.inMilliseconds ?? 0,
            dateAddedMs: nowMs,
            year: (meta != null && meta.year > 0) ? meta.year : null,
            trackNumber: (meta != null && meta.track > 0) ? meta.track : null,
            genre: (meta != null && meta.genre.trim().isNotEmpty)
                ? meta.genre.trim()
                : null,
            embeddedLyrics: (meta != null && meta.lyrics.trim().isNotEmpty)
                ? meta.lyrics
                : null,
            artworkPath: artPath,
            format: format,
          ),
        );
      }

      onProgress?.call(
        ScanProgress(
          isScanning: true,
          foundCount: total,
          processedCount: end,
          currentLabel: p.basename(chunk.last.path),
        ),
      );
    }

    return (files: results, cancelled: false);
  }

  /// Reads a single manually located audio file (e.g. from missing track "Locate").
  Future<ScannedAudioFile> inspectSingleFile(String path) async {
    final file = File(path);
    final stat = await file.stat();
    final meta = tagService.isSupported
        ? await tagService.readFile(path, readCover: true)
        : null;
    String? artPath;
    if (meta?.coverData != null && meta!.coverData!.isNotEmpty) {
      artPath = await artworkCache.saveBytes(meta.coverData!);
    }
    return ScannedAudioFile(
      sourceUri: Uri.file(path).toString(),
      filePath: path,
      sizeBytes: stat.size,
      modifiedMs: stat.modified.millisecondsSinceEpoch,
      title: (meta != null && meta.title.trim().isNotEmpty)
          ? meta.title.trim()
          : fallbackTitleFromPath(path),
      artist: meta?.artist.trim() ?? '',
      album: meta?.album.trim() ?? '',
      durationMs: meta?.duration.inMilliseconds ?? 0,
      dateAddedMs: DateTime.now().millisecondsSinceEpoch,
      year: (meta != null && meta.year > 0) ? meta.year : null,
      trackNumber: (meta != null && meta.track > 0) ? meta.track : null,
      genre: (meta != null && meta.genre.trim().isNotEmpty)
          ? meta.genre.trim()
          : null,
      embeddedLyrics: (meta != null && meta.lyrics.trim().isNotEmpty)
          ? meta.lyrics
          : null,
      artworkPath: artPath,
      format: p.extension(path).replaceAll('.', '').toUpperCase(),
    );
  }

  static AppPermissionStatus _parsePermission(String? raw) {
    return switch (raw) {
      'granted' => AppPermissionStatus.granted,
      'permanentlyDenied' => AppPermissionStatus.permanentlyDenied,
      _ => AppPermissionStatus.denied,
    };
  }
}

/// Top-level function executed inside a worker Isolate so scanning thousands of files never stalls the UI.
List<_WalkedFile> _walkFoldersSync(List<String> folders) {
  final seen = <String>{};
  final files = <_WalkedFile>[];

  // Folders are listed one at a time: a recursive listSync stops at the first
  // folder it may not read, and every later track would look missing.
  final pending = [for (final root in folders) Directory(root)];
  while (pending.isNotEmpty) {
    final List<FileSystemEntity> children;
    try {
      children = pending.removeLast().listSync(followLinks: false);
    } catch (_) {
      continue;
    }
    for (final entity in children) {
      if (entity is Directory) {
        pending.add(entity);
        continue;
      }
      if (entity is! File) continue;
      final ext = p.extension(entity.path).toLowerCase();
      if (!kSupportedAudioExtensions.contains(ext)) continue;
      final key = entity.path.replaceAll('\\', '/').toLowerCase();
      if (!seen.add(key)) continue;
      try {
        final stat = entity.statSync();
        files.add(
          _WalkedFile(
            path: entity.path,
            sizeBytes: stat.size,
            modifiedMs: stat.modified.millisecondsSinceEpoch,
          ),
        );
      } catch (_) {
        // Skip unreadable files without failing the entire library walk.
      }
    }
  }
  return files;
}

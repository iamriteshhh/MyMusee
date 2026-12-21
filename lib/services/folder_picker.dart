import 'dart:io';

import 'package:file_picker/file_picker.dart';

/// Cross-platform wrapper around `file_picker` 13.x.
class FolderPickerService {
  Future<String?> pickMusicFolder() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Choose a music folder',
    );
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      return uri.toFilePath(windows: Platform.isWindows);
    }
    return uri.toString();
  }

  Future<String?> pickAudioFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Locate audio file',
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'm4a', 'flac', 'wav', 'ogg', 'opus', 'aac', 'wma'],
    );
    return file?.path;
  }

  Future<String?> pickImageFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose artwork image',
      type: FileType.image,
    );
    return file?.path;
  }
}

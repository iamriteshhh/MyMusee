import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../models/domain.dart';

class FirstRunScreen extends StatelessWidget {
  const FirstRunScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final scheme = Theme.of(context).colorScheme;
    final scanning = library.scanProgress.isScanning;
    final denied = library.permissionStatus == AppPermissionStatus.denied ||
        library.permissionStatus == AppPermissionStatus.permanentlyDenied;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [scheme.primary, scheme.secondary],
                      ),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      size: 36,
                      color: scheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Welcome to MyMuse',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'A calm, personal player for the audio files already on your device. No account, no cloud, and everything works offline.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.folder_outlined, color: scheme.primary),
                              const SizedBox(width: 10),
                              Text(
                                'Why access is needed',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            Platform.isAndroid
                                ? 'MyMuse asks for audio access so it can read songs on your phone and show titles, artists, albums, and cover art. You can filter to specific folders in Settings.'
                                : 'Choose one or more folders containing your music. MyMuse reads MP3, M4A, FLAC, WAV, OGG, and more in the background without changing your files.',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (Platform.isAndroid && denied) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, color: scheme.error),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              library.permissionStatus ==
                                      AppPermissionStatus.permanentlyDenied
                                  ? 'Audio access was denied permanently. Re-enable it in Android app settings to scan your music.'
                                  : 'Audio access is needed to scan songs on this device.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (library.folders.isNotEmpty && !Platform.isAndroid) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Selected folders',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 8),
                    for (final f in library.folders)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Chip(
                          label: Text(f, overflow: TextOverflow.ellipsis),
                          onDeleted: scanning ? null : () => library.removeFolder(f),
                        ),
                      ),
                  ],
                  if (scanning) ...[
                    const SizedBox(height: 20),
                    LinearProgressIndicator(
                      value: library.scanProgress.foundCount > 0
                          ? (library.scanProgress.processedCount /
                                  library.scanProgress.foundCount)
                              .clamp(0.0, 1.0)
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            library.scanProgress.foundCount > 0
                                ? 'Scanned ${library.scanProgress.processedCount} of ${library.scanProgress.foundCount} files…'
                                : library.scanProgress.currentLabel,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: library.cancelScan,
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: scanning
                            ? null
                            : () async {
                                final ok = await library.addFolderViaPicker();
                                if (!ok) return;
                                await library.startScan();
                                if (context.mounted && library.firstRunComplete) {
                                  onFinished();
                                }
                              },
                        icon: Icon(
                          Platform.isAndroid
                              ? Icons.audio_file_rounded
                              : Icons.create_new_folder_rounded,
                        ),
                        label: Text(
                          Platform.isAndroid
                              ? 'Grant access & scan'
                              : 'Choose music folder',
                        ),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          await library.completeFirstRun();
                          onFinished();
                        },
                        child: const Text('Skip for now'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

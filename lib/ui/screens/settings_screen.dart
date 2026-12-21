import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../controllers/library_controller.dart';
import '../../controllers/playback_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../models/domain.dart';
import '../widgets/dialogs.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _diagPath;
  String? _diagOutput;
  bool _diagBusy = false;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final playback = context.read<PlaybackController>();
    final theme = context.watch<ThemeController>();
    final scheme = Theme.of(context).colorScheme;
    final scanning = library.scanProgress.isScanning;

    return Scaffold(
      appBar: widget.onBack == null
          ? null
          : AppBar(
              leading: IconButton(
                tooltip: 'Back',
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: const Text('Settings'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.onBack == null) ...[
                    Text(
                      'Settings',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 16),
                  ],
                  // Appearance
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Appearance',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<ThemePreference>(
                            segments: const [
                              ButtonSegment(
                                value: ThemePreference.dark,
                                label: Text('Warm Dark'),
                                icon: Icon(Icons.dark_mode_outlined),
                              ),
                              ButtonSegment(
                                value: ThemePreference.light,
                                label: Text('Warm Light'),
                                icon: Icon(Icons.light_mode_outlined),
                              ),
                              ButtonSegment(
                                value: ThemePreference.system,
                                label: Text('System'),
                                icon: Icon(Icons.settings_brightness_outlined),
                              ),
                            ],
                            selected: {theme.preference},
                            onSelectionChanged: (s) =>
                                theme.setPreference(s.first),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Access status & library scan
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Library access & folders',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                library.permissionStatus ==
                                        AppPermissionStatus.granted
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.warning_amber_rounded,
                                color: library.permissionStatus ==
                                        AppPermissionStatus.granted
                                    ? scheme.primary
                                    : scheme.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  Platform.isAndroid
                                      ? 'Android media permission: ${library.permissionStatus.name}'
                                      : 'Windows folder access ready (${library.folders.length} folder(s) selected)',
                                ),
                              ),
                              if (Platform.isAndroid &&
                                  library.permissionStatus !=
                                      AppPermissionStatus.granted)
                                TextButton(
                                  onPressed: library.requestPermission,
                                  child: const Text('Grant'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (Platform.isAndroid &&
                              library.androidAvailableFolders.isNotEmpty) ...[
                            Text(
                              'Filter Android folders (leave all unchecked to include every audio folder):',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            for (final f in library.androidAvailableFolders)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: library.folders.contains(f),
                                onChanged: (_) =>
                                    library.toggleAndroidFolderFilter(f),
                                title: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                          ] else if (!Platform.isAndroid) ...[
                            if (library.folders.isEmpty)
                              Text(
                                'No music folders selected yet.',
                                style: TextStyle(color: scheme.onSurfaceVariant),
                              )
                            else
                              for (final f in library.folders)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.folder_outlined),
                                  title: Text(f),
                                  trailing: IconButton(
                                    tooltip: 'Remove folder $f',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: scanning
                                        ? null
                                        : () => library.removeFolder(f),
                                  ),
                                ),
                          ],
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              if (!Platform.isAndroid)
                                OutlinedButton.icon(
                                  onPressed: scanning
                                      ? null
                                      : library.addFolderViaPicker,
                                  icon: const Icon(Icons.create_new_folder_outlined),
                                  label: const Text('Add folder'),
                                ),
                              FilledButton.icon(
                                onPressed: scanning ? null : library.startScan,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Rescan library'),
                              ),
                              if (scanning)
                                OutlinedButton.icon(
                                  onPressed: library.cancelScan,
                                  icon: const Icon(Icons.stop_rounded),
                                  label: const Text('Cancel scan'),
                                ),
                            ],
                          ),
                          if (library.lastScanSummary != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Last scan: ${library.lastScanSummary}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Phase 0 Proof of Concept Diagnostics
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Phase 0 Diagnostics',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Pick a single local audio file to verify TagLib reading, playback, background/lock-screen controls, and hardware media keys on this device.',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _diagBusy
                                    ? null
                                    : () async {
                                        final picked = await library
                                            .pickDiagnosticAudioFile();
                                        if (picked == null) return;
                                        setState(() {
                                          _diagBusy = true;
                                          _diagPath = picked;
                                        });
                                        final output = await library
                                            .runPhaseZeroTagDiagnostic(picked);
                                        if (mounted) {
                                          setState(() {
                                            _diagBusy = false;
                                            _diagOutput = output;
                                          });
                                        }
                                      },
                                icon: const Icon(Icons.analytics_outlined),
                                label: const Text('Pick file & read tags'),
                              ),
                              if (_diagPath != null)
                                FilledButton.tonalIcon(
                                  onPressed: () => playback.playDiagnosticFile(
                                    _diagPath!,
                                    title: p.basename(_diagPath!),
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Test play & media keys'),
                                ),
                              if (_diagPath != null)
                                OutlinedButton.icon(
                                  onPressed: _diagBusy
                                      ? null
                                      : () async {
                                          final target = _diagPath!;
                                          final confirmed =
                                              await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: const Text(
                                                'Run tag write test?',
                                              ),
                                              content: Text(
                                                'This writes a test Title ("MyMuse Write Test") into:\n$target\n\nUse a copy of a test audio file only.',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.of(ctx).pop(false),
                                                  child: const Text('Cancel'),
                                                ),
                                                FilledButton(
                                                  onPressed: () =>
                                                      Navigator.of(ctx).pop(true),
                                                  child: const Text('Write test'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirmed != true || !mounted) {
                                            return;
                                          }
                                          setState(() => _diagBusy = true);
                                          final writeRes = await library
                                              .runPhaseZeroTagWriteTest(
                                            pathOrUri: target,
                                            title: 'MyMuse Write Test',
                                            artist: 'MyMuse Lab',
                                            album: 'Phase Zero',
                                          );
                                          final reread = await library
                                              .runPhaseZeroTagDiagnostic(target);
                                          if (mounted) {
                                            setState(() {
                                              _diagBusy = false;
                                              _diagOutput =
                                                  '${writeRes.message}\n\n--- Re-read ---\n$reread';
                                            });
                                          }
                                        },
                                  icon: const Icon(Icons.edit_note_rounded),
                                  label: const Text('Test tag write'),
                                ),
                              if (!Platform.isAndroid)
                                TextButton.icon(
                                  onPressed: () =>
                                      showKeyboardShortcutsDialog(context),
                                  icon: const Icon(Icons.keyboard_outlined),
                                  label: const Text('Keyboard shortcuts'),
                                ),
                            ],
                          ),
                          if (_diagOutput != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: SelectableText(
                                _diagOutput!,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

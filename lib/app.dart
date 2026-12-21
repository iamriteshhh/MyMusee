import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'controllers/library_controller.dart';
import 'controllers/playback_controller.dart';
import 'controllers/theme_controller.dart';
import 'theme/mymuse_theme.dart';
import 'ui/screens/desktop_shell.dart';
import 'ui/screens/first_run_screen.dart';
import 'ui/screens/phone_shell.dart';

class MyMuseApp extends StatelessWidget {
  const MyMuseApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    return MaterialApp(
      title: 'MyMuse',
      debugShowCheckedModeBanner: false,
      themeMode: theme.themeMode,
      theme: MyMuseTheme.light(),
      darkTheme: MyMuseTheme.dark(),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final playback = context.watch<PlaybackController>();

    final notice = playback.pendingNotice;
    if (notice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        playback.clearNotice();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(notice.message)),
        );
      });
    }

    if (!library.initialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!library.firstRunComplete) {
      return FirstRunScreen(onFinished: () {});
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 680) {
          return const DesktopShell();
        }
        return const PhoneShell();
      },
    );
  }
}

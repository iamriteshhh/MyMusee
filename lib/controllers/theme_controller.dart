import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../models/domain.dart';

class ThemeController extends ChangeNotifier {
  ThemeController(this._db);

  final AppDatabase _db;
  ThemePreference _preference = ThemePreference.dark;

  ThemePreference get preference => _preference;

  ThemeMode get themeMode => switch (_preference) {
        ThemePreference.dark => ThemeMode.dark,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.system => ThemeMode.system,
      };

  Future<void> load() async {
    final saved = await _db.getStateValue('theme_mode');
    _preference = switch (saved) {
      'light' => ThemePreference.light,
      'system' => ThemePreference.system,
      _ => ThemePreference.dark,
    };
    notifyListeners();
  }

  Future<void> setPreference(ThemePreference pref) async {
    _preference = pref;
    await _db.setStateValue('theme_mode', pref.name);
    notifyListeners();
  }
}

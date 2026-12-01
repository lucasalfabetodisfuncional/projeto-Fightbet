import 'package:material_ui/material_ui.dart';

import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/app_preferences_repository.dart';
import 'package:fightbet/services/theme_service.dart';

class FakeThemeService extends ThemeService {
  FakeThemeService({ThemeMode themeMode = ThemeMode.system})
    : _mode = themeMode,
      super(AppPreferencesRepository(AppDatabase()));

  ThemeMode _mode;

  @override
  ThemeMode get themeMode => _mode;

  @override
  Future<void> load() async {}

  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
  }
}

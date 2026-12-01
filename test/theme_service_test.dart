import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/app_preferences_repository.dart';
import 'package:fightbet/services/theme_service.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_theme_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'preferences.sqlite'),
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'theme mode defaults to system and persists across service instances',
    () async {
      final service = ThemeService(AppPreferencesRepository(database));
      await service.load();

      expect(service.themeMode, ThemeMode.system);
      await service.setThemeMode(ThemeMode.light);
      await service.setThemeMode(ThemeMode.dark);
      await service.setThemeMode(ThemeMode.system);
      await service.setThemeMode(ThemeMode.light);

      await database.close();
      database = AppDatabase(
        databasePath: path.join(temporaryDirectory.path, 'preferences.sqlite'),
      );
      final restored = ThemeService(AppPreferencesRepository(database));
      await restored.load();

      expect(restored.themeMode, ThemeMode.light);
      expect(restored.isLoaded, isTrue);
    },
  );
}

import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';

class AppPreferencesRepository {
  const AppPreferencesRepository(this._appDatabase);

  static const themeModeKey = 'theme_mode';

  final AppDatabase _appDatabase;

  Future<String?> readThemeMode() async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'app_preferences',
      columns: ['preference_value'],
      where: 'preference_key = ?',
      whereArgs: [themeModeKey],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['preference_value']! as String;
  }

  Future<void> writeThemeMode(String value) async {
    final database = await _appDatabase.database;
    await database.insert('app_preferences', {
      'preference_key': themeModeKey,
      'preference_value': value,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

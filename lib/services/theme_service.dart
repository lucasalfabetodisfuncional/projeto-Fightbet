import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../data/repositories/app_preferences_repository.dart';

class ThemePreferenceException implements Exception {
  const ThemePreferenceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Carrega e salva o modo de tema local, avisando a interface quando ele muda.
class ThemeService extends ChangeNotifier {
  ThemeService(this._repository);

  final AppPreferencesRepository _repository;

  ThemeMode _themeMode = ThemeMode.system;
  bool _isLoaded = false;
  String? _loadError;

  ThemeMode get themeMode => _themeMode;
  bool get isLoaded => _isLoaded;
  String? get loadError => _loadError;

  Future<void> load() async {
    try {
      final storedValue = await _repository.readThemeMode();
      if (storedValue != null) {
        _themeMode = _decodeThemeMode(storedValue);
      }
    } on DatabaseException {
      _loadError = 'Não foi possível carregar a preferência de tema local.';
    } on FormatException {
      _loadError = 'A preferência de tema local não é válida.';
    } finally {
      _isLoaded = true;
      notifyListeners();
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    try {
      await _repository.writeThemeMode(_encodeThemeMode(mode));
    } on DatabaseException {
      throw const ThemePreferenceException(
        'Não foi possível salvar a preferência de tema.',
      );
    }
    _themeMode = mode;
    _loadError = null;
    _isLoaded = true;
    notifyListeners();
  }

  static ThemeMode _decodeThemeMode(String value) {
    // Valores explícitos mantêm o schema independente dos nomes internos do Flutter.
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => throw FormatException('Unknown theme mode: $value'),
    };
  }

  static String _encodeThemeMode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }
}

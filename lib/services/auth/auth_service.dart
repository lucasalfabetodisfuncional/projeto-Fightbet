import 'package:sqflite/sqflite.dart';

import '../../core/constants/auth_settings.dart';
import '../../data/repositories/auth_repository.dart';
import '../../models/app_user.dart';
import '../../models/stored_credentials.dart';
import '../../models/user_role.dart';
import 'auth_exception.dart';
import 'password_hasher.dart';

/// Valida credenciais locais e aplica as regras de sessão e autorização.
class AuthService {
  AuthService(
    this._repository, {
    PasswordHasher? passwordHasher,
    this.initialSimulatedCredits = AuthSettings.initialSimulatedCredits,
  }) : _passwordHasher = passwordHasher ?? PasswordHasher() {
    if (initialSimulatedCredits < 0) {
      throw ArgumentError.value(
        initialSimulatedCredits,
        'initialSimulatedCredits',
        'Must not be negative.',
      );
    }
  }

  final AuthRepository _repository;
  final PasswordHasher _passwordHasher;
  final int initialSimulatedCredits;

  // Mantém a sessão durante esta execução mesmo quando ela não será restaurada.
  AppUser? _activeUser;

  /// Cria uma conta comum e mantém a nova sessão apenas na memória.
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    final normalizedName = name.trim();
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedName.isEmpty) {
      throw AuthException.validation('Informe seu nome.');
    }
    if (!_isValidEmail(normalizedEmail)) {
      throw AuthException.validation('Informe um e-mail válido.');
    }
    if (password.length < AuthSettings.minimumPasswordLength) {
      throw AuthException.validation(
        'A senha deve ter ao menos '
        '${AuthSettings.minimumPasswordLength} caracteres.',
      );
    }
    if (password != confirmPassword) {
      throw AuthException.validation('As senhas não coincidem.');
    }

    final digest = await _passwordHasher.hash(password);
    try {
      final user = await _repository.registerUser(
        name: normalizedName,
        email: normalizedEmail,
        passwordHash: digest.hash,
        passwordSalt: digest.salt,
        passwordIterations: digest.iterations,
        initialCredits: initialSimulatedCredits,
      );
      _activeUser = user;
      return user;
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw AuthException.duplicateEmail();
      }
      throw AuthException.storageUnavailable();
    }
  }

  /// Persiste a sessão somente quando a pessoa ativa “Lembrar acesso”.
  Future<AppUser> login({
    required String email,
    required String password,
    bool rememberAccess = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (!_isValidEmail(normalizedEmail) || password.isEmpty) {
      throw AuthException.validation('Informe e-mail e senha.');
    }

    final credentials = await _readCredentials(normalizedEmail);
    if (credentials == null) throw AuthException.invalidCredentials();

    final bool passwordMatches;
    try {
      passwordMatches = await _passwordHasher.verify(
        password: password,
        expectedHash: credentials.passwordHash,
        salt: credentials.passwordSalt,
        iterations: credentials.iterations,
      );
    } on FormatException {
      throw AuthException.storageUnavailable();
    }
    if (!passwordMatches) throw AuthException.invalidCredentials();

    try {
      final user = await _repository.userById(credentials.userId);
      if (user == null) throw AuthException.invalidCredentials();
      if (!user.isActive) throw AuthException.inactiveAccount();

      if (rememberAccess) {
        await _repository.persistSession(user.id);
      } else {
        await _repository.clearSession();
      }
      _activeUser = user;
      return user;
    } on DatabaseException {
      throw AuthException.storageUnavailable();
    }
  }

  /// Usa a sessão atual ou, após reiniciar o app, tenta restaurar a salva.
  Future<AppUser?> restoreSession() async {
    try {
      final user = _activeUser == null
          ? await _repository.userInPersistedSession()
          : await _repository.userById(_activeUser!.id);
      if (user == null) {
        _activeUser = null;
        return null;
      }
      if (!user.isActive) {
        _activeUser = null;
        await _repository.clearSession();
        throw AuthException.inactiveAccount();
      }
      _activeUser = user;
      return user;
    } on DatabaseException {
      throw AuthException.storageUnavailable();
    }
  }

  Future<void> logout() async {
    try {
      await _repository.clearSession();
      _activeUser = null;
    } on DatabaseException {
      throw AuthException.storageUnavailable();
    }
  }

  /// Libera ações administrativas apenas para uma conta ativa com papel admin.
  Future<AppUser> requireAdmin() async {
    try {
      final user = await restoreSession();
      if (user == null) throw AuthException.adminRequired();
      if (user.role != UserRole.admin) {
        throw AuthException.adminRequired();
      }
      return user;
    } on DatabaseException {
      throw AuthException.storageUnavailable();
    }
  }

  Future<StoredCredentials?> _readCredentials(String email) async {
    try {
      return await _repository.credentialsForEmail(email);
    } on DatabaseException {
      throw AuthException.storageUnavailable();
    }
  }

  static bool _isValidEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  }
}

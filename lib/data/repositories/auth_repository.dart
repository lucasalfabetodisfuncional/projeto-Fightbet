import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../../models/app_user.dart';
import '../../models/stored_credentials.dart';
import '../../models/user_role.dart';

/// Persiste contas e a sessão lembrada sem conhecer a apresentação do login.
class AuthRepository {
  const AuthRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<AppUser> registerUser({
    required String name,
    required String email,
    required String passwordHash,
    required String passwordSalt,
    required int passwordIterations,
    required int initialCredits,
  }) async {
    final database = await _appDatabase.database;
    return database.transaction((transaction) async {
      final createdAt = DateTime.now().toUtc().toIso8601String();
      // O cadastro inicia uma sessão em memória; não herda um login lembrado.
      await transaction.delete('auth_session', where: 'id = 1');
      final userId = await transaction.insert('users', {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password_hash': passwordHash,
        'password_salt': passwordSalt,
        'password_iterations': passwordIterations,
        'role': UserRole.user.databaseValue,
        'is_active': 1,
        'credits': initialCredits,
        'created_at': createdAt,
      });

      await transaction.insert('credit_movements', {
        'user_id': userId,
        'type': 'initial_balance',
        'amount': initialCredits,
        'balance_after': initialCredits,
        'operation_key': 'initial-balance:$userId',
        'description': 'Saldo inicial de créditos simulados',
        'occurred_at': createdAt,
      });

      // Conta e saldo inicial nascem juntos: não há conta sem lançamento auditável.
      final rows = await transaction.query(
        'users',
        where: 'id = ?',
        whereArgs: [userId],
      );
      return AppUser.fromMap(rows.single);
    });
  }

  Future<StoredCredentials?> credentialsForEmail(String email) async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'users',
      columns: ['id', 'password_hash', 'password_salt', 'password_iterations'],
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.single;
    return StoredCredentials(
      userId: row['id']! as int,
      passwordHash: row['password_hash']! as String,
      passwordSalt: row['password_salt']! as String,
      iterations: row['password_iterations']! as int,
    );
  }

  Future<AppUser?> userById(int userId) async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    return rows.isEmpty ? null : AppUser.fromMap(rows.single);
  }

  Future<AppUser?> userInPersistedSession() async {
    final database = await _appDatabase.database;
    final rows = await database.rawQuery('''
      SELECT users.*
      FROM auth_session
      INNER JOIN users ON users.id = auth_session.user_id
      WHERE auth_session.id = 1
      LIMIT 1
    ''');
    return rows.isEmpty ? null : AppUser.fromMap(rows.single);
  }

  /// Salva a conta ativa para o próximo início do aplicativo.
  Future<void> persistSession(int userId) async {
    final database = await _appDatabase.database;
    await database.transaction((transaction) async {
      await _writeSession(transaction, userId);
    });
  }

  Future<void> clearSession() async {
    final database = await _appDatabase.database;
    await database.delete('auth_session', where: 'id = 1');
  }

  Future<void> _writeSession(Transaction transaction, int userId) async {
    await transaction.insert('auth_session', {
      'id': 1,
      'user_id': userId,
      'authenticated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

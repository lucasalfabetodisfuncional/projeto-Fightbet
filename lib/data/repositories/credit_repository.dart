import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../../models/credit_movement.dart';
import '../../models/credit_wallet.dart';

/// Atualiza saldo e ledger na mesma transação SQLite.
class CreditRepository {
  const CreditRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<CreditWallet> walletForUser(int userId) async {
    final database = await _appDatabase.database;
    return _walletForUser(database, userId);
  }

  Future<CreditWallet> recordMovement({
    required int userId,
    required CreditMovementType type,
    required int amount,
    required String operationKey,
    required String description,
    bool requireActiveAccount = true,
  }) async {
    final database = await _appDatabase.database;
    return database.transaction((transaction) async {
      await recordMovementInTransaction(
        transaction: transaction,
        userId: userId,
        type: type,
        amount: amount,
        operationKey: operationKey,
        description: description,
        requireActiveAccount: requireActiveAccount,
      );
      return _walletForUser(transaction, userId);
    });
  }

  Future<int> recordMovementInTransaction({
    required Transaction transaction,
    required int userId,
    required CreditMovementType type,
    required int amount,
    required String operationKey,
    required String description,
    bool requireActiveAccount = true,
  }) async {
    // Uma chave repetida devolve o movimento existente sem aplicar o saldo de novo.
    final existing = await transaction.query(
      'credit_movements',
      where: 'user_id = ? AND operation_key = ?',
      whereArgs: [userId, operationKey],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final movement = CreditMovement.fromMap(existing.single);
      if (movement.type != type || movement.amount != amount) {
        throw const CreditRepositoryException.idempotencyConflict();
      }
      final rows = await transaction.query(
        'users',
        columns: ['credits', 'is_active'],
        where: 'id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw const CreditRepositoryException.accountNotFound();
      }
      if (requireActiveAccount && rows.single['is_active'] != 1) {
        throw const CreditRepositoryException.inactiveAccount();
      }
      return rows.single['credits']! as int;
    }

    final userRows = await transaction.query(
      'users',
      columns: ['credits', 'is_active'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (userRows.isEmpty) {
      throw const CreditRepositoryException.accountNotFound();
    }
    if (requireActiveAccount && userRows.single['is_active'] != 1) {
      throw const CreditRepositoryException.inactiveAccount();
    }

    final currentBalance = userRows.single['credits']! as int;
    final nextBalance = currentBalance + type.direction * amount;
    // O saldo e o histórico são gravados juntos; saldo negativo aborta a transação.
    if (nextBalance < 0) {
      throw const CreditRepositoryException.insufficientBalance();
    }

    final occurredAt = DateTime.now().toUtc().toIso8601String();
    await transaction.update(
      'users',
      {'credits': nextBalance},
      where: requireActiveAccount ? 'id = ? AND is_active = 1' : 'id = ?',
      whereArgs: [userId],
    );
    await transaction.insert('credit_movements', {
      'user_id': userId,
      'type': type.databaseValue,
      'amount': amount,
      'balance_after': nextBalance,
      'operation_key': operationKey,
      'description': description.trim(),
      'occurred_at': occurredAt,
    });
    return nextBalance;
  }

  Future<CreditWallet> _walletForUser(
    DatabaseExecutor database,
    int userId,
  ) async {
    final users = await database.query(
      'users',
      columns: ['credits', 'is_active'],
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (users.isEmpty) throw const CreditRepositoryException.accountNotFound();
    if (users.single['is_active'] != 1) {
      throw const CreditRepositoryException.inactiveAccount();
    }

    final rows = await database.query(
      'credit_movements',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'occurred_at DESC, id DESC',
    );
    return CreditWallet(
      balance: users.single['credits']! as int,
      movements: rows.map(CreditMovement.fromMap).toList(growable: false),
    );
  }
}

class CreditRepositoryException implements Exception {
  const CreditRepositoryException(this.failure);

  final CreditRepositoryFailure failure;

  const CreditRepositoryException.accountNotFound()
    : this(CreditRepositoryFailure.accountNotFound);
  const CreditRepositoryException.inactiveAccount()
    : this(CreditRepositoryFailure.inactiveAccount);
  const CreditRepositoryException.insufficientBalance()
    : this(CreditRepositoryFailure.insufficientBalance);
  const CreditRepositoryException.idempotencyConflict()
    : this(CreditRepositoryFailure.idempotencyConflict);
}

enum CreditRepositoryFailure {
  accountNotFound,
  inactiveAccount,
  insufficientBalance,
  idempotencyConflict,
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/data/repositories/ranking_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/ranking_service.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthService authService;
  late LocalRankingService rankingService;
  late AppUser alpha;
  late int betaId;
  late int noResultsId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_ranking_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'ranking.sqlite'),
    );
    final authRepository = AuthRepository(database);
    authService = AuthService(authRepository);
    alpha = await authRepository.registerUser(
      name: 'Alpha',
      email: 'alpha@example.com',
      passwordHash: 'hash',
      passwordSalt: 'salt',
      passwordIterations: 1,
      initialCredits: 100,
    );
    await authRepository.persistSession(alpha.id);
    final db = await database.database;
    await db.execute('PRAGMA foreign_keys = OFF');
    betaId = await _insertUser(db, name: 'Beta', email: 'beta@example.com');
    noResultsId = await _insertUser(
      db,
      name: 'No Results',
      email: 'no-results@example.com',
    );
    final inactiveId = await _insertUser(
      db,
      name: 'Inactive',
      email: 'inactive@example.com',
      isActive: false,
    );

    await _insertBet(db, userId: alpha.id, id: 1, status: 'winner');
    await _insertBet(db, userId: alpha.id, id: 2, status: 'winner');
    await _insertBet(db, userId: alpha.id, id: 3, status: 'loser');
    await _insertBet(db, userId: alpha.id, id: 4, status: 'pending');
    await _insertBet(db, userId: alpha.id, id: 5, status: 'cancelled');
    await _insertBet(db, userId: betaId, id: 6, status: 'winner');
    await _insertBet(db, userId: betaId, id: 7, status: 'loser');
    await _insertBet(db, userId: noResultsId, id: 8, status: 'pending');
    await _insertBet(db, userId: inactiveId, id: 9, status: 'winner');
    rankingService = LocalRankingService(
      RankingRepository(database),
      authService,
    );
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test(
    'ranking orders finalized results and excludes inactive accounts',
    () async {
      final ranking = await rankingService.loadRanking();

      expect(ranking.map((entry) => entry.userName), ['Alpha', 'Beta']);
      expect(ranking.map((entry) => entry.position), [1, 2]);
      expect(ranking.first.finalizedBets, 3);
      expect(ranking.first.correctBets, 2);
      expect(ranking.first.points, 6);
      expect(ranking.first.accuracyPercent, closeTo(66.67, 0.01));
      expect(ranking.last.finalizedBets, 2);
      expect(ranking.last.accuracyPercent, 50);
    },
  );

  test(
    'public ranking remains available without a persisted session',
    () async {
      await authService.logout();

      final ranking = await rankingService.loadRanking();

      expect(ranking, hasLength(2));
      expect(ranking.first.userName, 'Alpha');
    },
  );

  test('personal stats ignore pending and cancelled bets', () async {
    final stats = await rankingService.loadPersonalStats(alpha.id);

    expect(stats.finalizedBets, 3);
    expect(stats.correctBets, 2);
    expect(stats.incorrectBets, 1);
    expect(stats.accuracyPercent, closeTo(66.67, 0.01));
    expect(stats.points, 6);
    expect(stats.position, 1);
  });

  test(
    'account without finalized bets has no fabricated rank or points',
    () async {
      final db = await database.database;
      await db.insert('auth_session', {
        'id': 1,
        'user_id': noResultsId,
        'authenticated_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      final stats = await rankingService.loadPersonalStats(noResultsId);

      expect(stats.finalizedBets, 0);
      expect(stats.correctBets, 0);
      expect(stats.points, 0);
      expect(stats.position, isNull);
    },
  );
}

Future<int> _insertUser(
  DatabaseExecutor database, {
  required String name,
  required String email,
  bool isActive = true,
}) {
  return database.insert('users', {
    'name': name,
    'email': email,
    'password_hash': 'hash',
    'password_salt': 'salt',
    'password_iterations': 1,
    'role': 'user',
    'is_active': isActive ? 1 : 0,
    'credits': 0,
    'created_at': DateTime.now().toUtc().toIso8601String(),
  });
}

Future<void> _insertBet(
  DatabaseExecutor database, {
  required int userId,
  required int id,
  required String status,
}) async {
  await database.insert('bets', {
    'user_id': userId,
    'fight_id': id,
    'market_id': id,
    'option_id': id,
    'fight_label': 'Fight $id',
    'market_title': 'Winner',
    'option_label': 'Fighter A',
    'stake_credits': 10,
    'odds': 2.0,
    'estimated_return': 20.0,
    'status': status,
    'idempotency_key': 'bet:$userId:$id',
    'created_at': DateTime.now().toUtc().toIso8601String(),
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/data/repositories/mma_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/mma_data_source.dart';
import 'package:fightbet/models/mma_status.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/services/api/mma_api_client.dart';
import 'package:fightbet/services/api/mma_data_service.dart';
import 'package:fightbet/services/auth/auth_exception.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';

void main() {
  late Directory temporaryDirectory;
  late AppDatabase database;
  late AuthRepository authRepository;
  late AuthService authService;
  late MmaRepository mmaRepository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fightbet_mma_test_',
    );
    database = AppDatabase(
      databasePath: path.join(temporaryDirectory.path, 'fightbet.sqlite'),
    );
    authRepository = AuthRepository(database);
    authService = AuthService(
      authRepository,
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    mmaRepository = MmaRepository(database);
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('schema migration creates event, fighter and fight tables', () async {
    final db = await database.database;
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((row) => row['name']).toSet();

    expect(names, containsAll(['mma_events', 'mma_fighters', 'mma_fights']));
  });

  test(
    'version 1 database upgrades and backfills opening credit entries',
    () async {
      final legacyPath = path.join(temporaryDirectory.path, 'legacy.sqlite');
      final legacy = await sqflite.openDatabase(
        legacyPath,
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE users ('
            'id INTEGER PRIMARY KEY, credits INTEGER NOT NULL, '
            'created_at TEXT NOT NULL)',
          );
          await db.insert('users', {
            'id': 42,
            'credits': 777,
            'created_at': '2025-01-01T00:00:00.000Z',
          });
        },
      );
      await legacy.close();
      database = AppDatabase(databasePath: legacyPath);

      final migrated = await database.database;
      final tables = await migrated.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = tables.map((row) => row['name']).toSet();

      expect(await migrated.getVersion(), 7);
      expect(names, contains('users'));
      expect(names, containsAll(['mma_events', 'mma_fighters', 'mma_fights']));
      expect(names, contains('credit_movements'));
      expect(names, containsAll(['bet_markets', 'bet_market_options', 'bets']));
      expect(
        names,
        containsAll([
          'fight_results',
          'fight_result_market_outcomes',
          'bet_settlements',
          'market_cancellations',
        ]),
      );
      expect(names, contains('app_preferences'));
      final openingEntries = await migrated.query('credit_movements');
      expect(openingEntries, hasLength(1));
      expect(openingEntries.single['user_id'], 42);
      expect(openingEntries.single['amount'], 777);
      expect(openingEntries.single['balance_after'], 777);
    },
  );

  test(
    'ESPN response maps available values and leaves absent statistics null',
    () async {
      final client = MmaApiClient(get: (_) async => _espnFixture);

      final feed = await client.fetchFeed();

      expect(feed.events, hasLength(1));
      expect(feed.events.single.name, 'UFC Test Card');
      expect(feed.events.single.organization, 'UFC');
      expect(feed.events.single.source, MmaDataSource.espn);
      expect(feed.events.single.venue, 'Test Arena, Las Vegas, USA');
      expect(feed.fights, hasLength(1));
      expect(feed.fights.single.rounds, 3);
      expect(feed.fights.single.weightClass, 'Lightweight');
      expect(feed.fighters.first.wins, 10);
      expect(feed.fighters.first.losses, 2);
      expect(feed.fighters.first.draws, 1);
      expect(feed.fighters.first.koTkoWins, isNull);
      expect(feed.fighters.first.heightCm, isNull);
    },
  );

  test('calendar events are listed without invented bout details', () async {
    final client = MmaApiClient(
      get: (_) async => r'''
        {
          "leagues": [{
            "abbreviation": "UFC",
            "calendar": [{
              "label": "UFC Calendar Event",
              "startDate": "2026-12-01T00:00:00Z",
              "event": {
                "$ref": "http://sports.core.api.espn.pvt/v2/events/600000001"
              }
            }]
          }],
          "events": []
        }
      ''',
    );

    final feed = await client.fetchFeed();

    expect(feed.events, hasLength(1));
    expect(feed.events.single.externalId, '600000001');
    expect(feed.events.single.name, 'UFC Calendar Event');
    expect(feed.events.single.venue, isNull);
    expect(feed.events.single.status, MmaStatus.unknown);
    expect(feed.fights, isEmpty);
    expect(feed.fighters, isEmpty);
  });

  test(
    'network failure is explicit and catalog falls back to local data',
    () async {
      final user = await _registerUser(authService);
      await _promoteToAdmin(database, user.id);
      final localService = MmaDataService(
        mmaRepository,
        authService,
        MmaApiClient(get: (_) async => '{"events":[]}'),
      );
      await localService.saveManualEvent(
        name: 'Evento local',
        organization: 'Cadastro acadêmico',
        startsAt: null,
        venue: null,
        externalId: null,
        status: MmaStatus.scheduled,
      );

      final offlineService = MmaDataService(
        mmaRepository,
        authService,
        MmaApiClient(get: (_) async => throw const SocketException('offline')),
      );
      final catalog = await offlineService.loadCatalog();

      expect(catalog.events, hasLength(1));
      expect(catalog.events.single.name, 'Evento local');
      expect(catalog.apiMessage, contains('Sem conexão'));
    },
  );

  test('manual data service requires an active admin account', () async {
    await _registerUser(authService);
    final service = MmaDataService(
      mmaRepository,
      authService,
      MmaApiClient(get: (_) async => '{"events":[]}'),
    );

    await expectLater(
      service.saveManualEvent(
        name: 'Tentativa não autorizada',
        organization: 'FightBet',
        startsAt: null,
        venue: null,
        externalId: null,
        status: MmaStatus.scheduled,
      ),
      throwsA(
        isA<AuthException>().having(
          (error) => error.failure,
          'failure',
          AuthFailure.adminRequired,
        ),
      ),
    );
    expect((await mmaRepository.loadCatalog()).events, isEmpty);
  });

  test(
    'admin can create and edit manual data; API conflicts stay identifiable',
    () async {
      final user = await _registerUser(authService);
      await _promoteToAdmin(database, user.id);
      final service = MmaDataService(
        mmaRepository,
        authService,
        MmaApiClient(get: (_) async => _espnFixture),
      );
      final manualEvent = await service.saveManualEvent(
        name: 'Manual UFC Test Card',
        organization: 'UFC',
        startsAt: DateTime.utc(2026, 12, 5, 20),
        venue: 'Local cadastrado manualmente',
        externalId: 'event-1',
        status: MmaStatus.scheduled,
      );
      final manualFighterA = await service.saveManualFighter(
        name: 'Manual Fighter A',
        externalId: 'fighter-1',
        avatarUrl: null,
        nationality: 'Brasil',
        weightClass: 'Lightweight',
        age: null,
        heightCm: null,
        reachCm: null,
        wins: 10,
        losses: 2,
        draws: 1,
        koTkoWins: null,
        submissionWins: null,
      );
      final manualFighterB = await service.saveManualFighter(
        name: 'Manual Fighter B',
        externalId: 'fighter-2',
        avatarUrl: null,
        nationality: null,
        weightClass: null,
        age: null,
        heightCm: null,
        reachCm: null,
        wins: null,
        losses: null,
        draws: null,
        koTkoWins: null,
        submissionWins: null,
      );
      final manualFight = await service.saveManualFight(
        eventId: manualEvent.id!,
        fighterAId: manualFighterA.id!,
        fighterBId: manualFighterB.id!,
        externalId: 'fight-1',
        weightClass: 'Lightweight',
        rounds: 3,
        startsAt: DateTime.utc(2026, 12, 5, 20),
        status: MmaStatus.scheduled,
      );

      await service.saveManualEvent(
        id: manualEvent.id,
        name: 'Evento manual editado',
        organization: 'UFC',
        startsAt: DateTime.utc(2026, 12, 5, 20),
        venue: 'Arena atualizada',
        externalId: 'event-1',
        status: MmaStatus.scheduled,
      );
      await service.saveManualFighter(
        id: manualFighterA.id,
        name: 'Manual Fighter A editado',
        externalId: 'fighter-1',
        avatarUrl: null,
        nationality: 'Brasil',
        weightClass: 'Lightweight',
        age: null,
        heightCm: null,
        reachCm: null,
        wins: 10,
        losses: 2,
        draws: 1,
        koTkoWins: null,
        submissionWins: null,
      );
      await service.saveManualFight(
        id: manualFight.id,
        eventId: manualEvent.id!,
        fighterAId: manualFighterA.id!,
        fighterBId: manualFighterB.id!,
        externalId: 'fight-1',
        weightClass: 'Lightweight (atualizado)',
        rounds: 3,
        startsAt: DateTime.utc(2026, 12, 5, 20),
        status: MmaStatus.scheduled,
      );
      final catalog = await service.loadCatalog();

      expect(manualFight.id, isNotNull);
      expect(
        catalog.conflicts.map((item) => item.entity),
        containsAll(['Evento', 'Lutador', 'Confronto']),
      );
      expect(
        catalog.events.any(
          (event) =>
              event.source == MmaDataSource.manual &&
              event.name == 'Evento manual editado',
        ),
        isTrue,
      );
      expect(catalog.fights, hasLength(2));
      final apiFight = catalog.fights.singleWhere(
        (fight) => fight.source == MmaDataSource.espn,
      );
      expect(apiFight.fighterAId, manualFighterA.id);
      expect(apiFight.fighterAName, 'Manual Fighter A editado');
      final savedFighter = await service.fighterById(manualFighterA.id!);
      expect(savedFighter?.koTkoWins, isNull);
      expect(savedFighter?.name, 'Manual Fighter A editado');
    },
  );
}

Future<AppUser> _registerUser(AuthService authService) {
  return authService.register(
    name: 'Teste',
    email: 'mma-test@example.com',
    password: 'senha-segura-123',
    confirmPassword: 'senha-segura-123',
  );
}

Future<void> _promoteToAdmin(AppDatabase database, int userId) async {
  final db = await database.database;
  await db.update(
    'users',
    {'role': UserRole.admin.databaseValue},
    where: 'id = ?',
    whereArgs: [userId],
  );
}

const _espnFixture = '''
{
  "events": [{
    "id": "event-1",
    "name": "UFC Test Card",
    "date": "2026-12-05T20:00:00Z",
    "competitions": [{
      "id": "fight-1",
      "date": "2026-12-05T20:00:00Z",
      "type": {"abbreviation": "Lightweight"},
      "venue": {
        "fullName": "Test Arena",
        "address": {"city": "Las Vegas", "country": "USA"}
      },
      "competitors": [
        {
          "id": "fighter-1",
          "athlete": {
            "fullName": "Fighter A",
            "flag": {"alt": "Brazil"}
          },
          "records": [{"name": "overall", "summary": "10-2-1"}],
          "winner": false
        },
        {
          "id": "fighter-2",
          "athlete": {"fullName": "Fighter B"},
          "records": [{"name": "overall", "summary": "8-1-0"}],
          "winner": false
        }
      ],
      "status": {"type": {"state": "pre", "completed": false}},
      "format": {"regulation": {"periods": 3}}
    }]
  }]
}
''';

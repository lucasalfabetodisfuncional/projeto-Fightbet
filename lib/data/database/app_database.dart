import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Mantém o schema local e aplica cada mudança de forma incremental.
class AppDatabase {
  AppDatabase({this.databasePath});

  final String? databasePath;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _opening;
    if (current != null) return current;

    final opening = _open();
    _opening = opening;
    try {
      return await opening;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _open() async {
    final pathToDatabase =
        databasePath ?? path.join(await getDatabasesPath(), 'fightbet.db');

    return openDatabase(
      pathToDatabase,
      version: 7,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL CHECK(length(trim(name)) > 0),
            email TEXT NOT NULL COLLATE NOCASE UNIQUE,
            password_hash TEXT NOT NULL,
            password_salt TEXT NOT NULL,
            password_iterations INTEGER NOT NULL CHECK(password_iterations > 0),
            role TEXT NOT NULL CHECK(role IN ('user', 'admin')),
            is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0, 1)),
            credits INTEGER NOT NULL CHECK(credits >= 0),
            created_at TEXT NOT NULL
          )
        ''');
        await database.execute('''
          CREATE TABLE auth_session (
            id INTEGER PRIMARY KEY CHECK(id = 1),
            user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            authenticated_at TEXT NOT NULL
          )
        ''');
        await _createMmaTables(database);
        await _createCreditMovementsTable(database);
        await _createBettingTables(database);
        await _createResultTables(database);
        await _createMarketCancellationTable(database);
        await _createAppPreferencesTable(database);
      },
      onUpgrade: (database, oldVersion, newVersion) async {
        // Cada bloco acrescenta só o que falta, preservando os dados anteriores.
        if (oldVersion < 2) {
          await _createMmaTables(database);
        }
        if (oldVersion < 3) {
          await _createCreditMovementsTable(database);
          await _backfillInitialCreditMovements(database);
        }
        if (oldVersion < 4) {
          await _createBettingTables(database);
        }
        if (oldVersion < 5) {
          await _createResultTables(database);
        }
        if (oldVersion < 6) {
          await _createMarketCancellationTable(database);
        }
        if (oldVersion < 7) {
          await _createAppPreferencesTable(database);
        }
      },
    );
  }

  Future<void> _createMmaTables(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE mma_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_id TEXT,
        source TEXT NOT NULL CHECK(source IN ('manual', 'espn')),
        name TEXT NOT NULL CHECK(length(trim(name)) > 0),
        organization TEXT NOT NULL CHECK(length(trim(organization)) > 0),
        starts_at TEXT,
        venue TEXT,
        status TEXT NOT NULL CHECK(status IN (
          'scheduled', 'live', 'completed', 'cancelled', 'unknown'
        )),
        last_synced_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(source, source_id)
      )
    ''');
    await database.execute('''
      CREATE TABLE mma_fighters (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_id TEXT,
        source TEXT NOT NULL CHECK(source IN ('manual', 'espn')),
        name TEXT NOT NULL CHECK(length(trim(name)) > 0),
        avatar_url TEXT,
        nationality TEXT,
        weight_class TEXT,
        age INTEGER CHECK(age IS NULL OR age > 0),
        height_cm REAL CHECK(height_cm IS NULL OR height_cm > 0),
        reach_cm REAL CHECK(reach_cm IS NULL OR reach_cm > 0),
        wins INTEGER CHECK(wins IS NULL OR wins >= 0),
        losses INTEGER CHECK(losses IS NULL OR losses >= 0),
        draws INTEGER CHECK(draws IS NULL OR draws >= 0),
        ko_tko_wins INTEGER CHECK(ko_tko_wins IS NULL OR ko_tko_wins >= 0),
        submission_wins INTEGER
          CHECK(submission_wins IS NULL OR submission_wins >= 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(source, source_id)
      )
    ''');
    await database.execute('''
      CREATE TABLE mma_fights (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_id TEXT,
        source TEXT NOT NULL CHECK(source IN ('manual', 'espn')),
        event_id INTEGER NOT NULL REFERENCES mma_events(id) ON DELETE CASCADE,
        fighter_a_id INTEGER NOT NULL REFERENCES mma_fighters(id),
        fighter_b_id INTEGER NOT NULL REFERENCES mma_fighters(id),
        weight_class TEXT,
        rounds INTEGER CHECK(rounds IS NULL OR rounds > 0),
        starts_at TEXT,
        status TEXT NOT NULL CHECK(status IN (
          'scheduled', 'live', 'completed', 'cancelled', 'unknown'
        )),
        winner_id INTEGER REFERENCES mma_fighters(id),
        result_method TEXT,
        result_round INTEGER CHECK(result_round IS NULL OR result_round > 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        CHECK(fighter_a_id != fighter_b_id),
        UNIQUE(source, source_id)
      )
    ''');
    await database.execute(
      'CREATE INDEX mma_events_starts_at_idx ON mma_events(starts_at)',
    );
    await database.execute(
      'CREATE INDEX mma_fights_event_id_idx ON mma_fights(event_id)',
    );
    await database.execute(
      'CREATE INDEX mma_fights_fighter_a_idx ON mma_fights(fighter_a_id)',
    );
    await database.execute(
      'CREATE INDEX mma_fights_fighter_b_idx ON mma_fights(fighter_b_id)',
    );
  }

  Future<void> _createCreditMovementsTable(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE credit_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        type TEXT NOT NULL CHECK(type IN (
          'initial_balance',
          'stake_reservation',
          'winning_return',
          'cancellation_refund'
        )),
        amount INTEGER NOT NULL CHECK(amount >= 0),
        balance_after INTEGER NOT NULL CHECK(balance_after >= 0),
        operation_key TEXT NOT NULL CHECK(length(trim(operation_key)) > 0),
        description TEXT NOT NULL CHECK(length(trim(description)) > 0),
        occurred_at TEXT NOT NULL,
        CHECK(type = 'initial_balance' OR amount > 0),
        UNIQUE(user_id, operation_key)
      )
    ''');
    await database.execute(
      'CREATE INDEX credit_movements_user_time_idx '
      'ON credit_movements(user_id, occurred_at DESC, id DESC)',
    );
  }

  Future<void> _backfillInitialCreditMovements(
    DatabaseExecutor database,
  ) async {
    await database.rawInsert('''
      INSERT OR IGNORE INTO credit_movements (
        user_id, type, amount, balance_after, operation_key,
        description, occurred_at
      )
      SELECT
        id,
        'initial_balance',
        credits,
        credits,
        'initial-balance:' || id,
        'Saldo inicial de créditos simulados',
        created_at
      FROM users
    ''');
  }

  Future<void> _createBettingTables(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE bet_markets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        fight_id INTEGER NOT NULL REFERENCES mma_fights(id) ON DELETE CASCADE,
        market_type TEXT NOT NULL CHECK(market_type IN (
          'fight_winner',
          'victory_method',
          'fight_duration',
          'submission_round'
        )),
        title TEXT NOT NULL CHECK(length(trim(title)) > 0),
        status TEXT NOT NULL CHECK(status IN ('open', 'closed')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(fight_id, market_type)
      )
    ''');
    await database.execute('''
      CREATE TABLE bet_market_options (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        market_id INTEGER NOT NULL REFERENCES bet_markets(id)
          ON DELETE CASCADE,
        label TEXT NOT NULL CHECK(length(trim(label)) > 0),
        odds REAL CHECK(odds IS NULL OR odds > 1.0),
        sort_order INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN (0, 1)),
        UNIQUE(market_id, label)
      )
    ''');
    await database.execute('''
      CREATE TABLE bets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id INTEGER NOT NULL REFERENCES users(id),
        fight_id INTEGER NOT NULL REFERENCES mma_fights(id),
        market_id INTEGER NOT NULL REFERENCES bet_markets(id),
        option_id INTEGER NOT NULL REFERENCES bet_market_options(id),
        fight_label TEXT NOT NULL,
        market_title TEXT NOT NULL,
        option_label TEXT NOT NULL,
        stake_credits INTEGER NOT NULL CHECK(stake_credits > 0),
        odds REAL NOT NULL CHECK(odds > 1.0),
        estimated_return REAL NOT NULL CHECK(estimated_return > 0),
        status TEXT NOT NULL CHECK(status IN (
          'pending', 'winner', 'loser', 'cancelled'
        )),
        idempotency_key TEXT NOT NULL CHECK(length(trim(idempotency_key)) > 0),
        created_at TEXT NOT NULL,
        UNIQUE(user_id, market_id),
        UNIQUE(user_id, idempotency_key)
      )
    ''');
    await database.execute(
      'CREATE INDEX bet_markets_fight_idx ON bet_markets(fight_id, status)',
    );
    await database.execute(
      'CREATE INDEX bets_user_created_idx ON bets(user_id, created_at DESC)',
    );
    await database.execute(
      'CREATE INDEX bets_fight_status_idx ON bets(fight_id, status)',
    );
  }

  Future<void> _createResultTables(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE fight_results (
        fight_id INTEGER PRIMARY KEY REFERENCES mma_fights(id) ON DELETE CASCADE,
        status TEXT NOT NULL CHECK(status IN (
          'scheduled', 'completed', 'postponed', 'cancelled', 'no_result'
        )),
        winner_id INTEGER REFERENCES mma_fighters(id),
        result_method TEXT,
        result_round INTEGER CHECK(result_round IS NULL OR result_round > 0),
        duration_seconds INTEGER
          CHECK(duration_seconds IS NULL OR duration_seconds > 0),
        recorded_by INTEGER NOT NULL REFERENCES users(id),
        recorded_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await database.execute('''
      CREATE TABLE fight_result_market_outcomes (
        fight_id INTEGER NOT NULL REFERENCES fight_results(fight_id)
          ON DELETE CASCADE,
        market_id INTEGER NOT NULL REFERENCES bet_markets(id)
          ON DELETE CASCADE,
        winning_option_id INTEGER NOT NULL REFERENCES bet_market_options(id),
        PRIMARY KEY(fight_id, market_id)
      )
    ''');
    await database.execute('''
      CREATE TABLE bet_settlements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bet_id INTEGER NOT NULL UNIQUE REFERENCES bets(id) ON DELETE CASCADE,
        fight_id INTEGER NOT NULL REFERENCES mma_fights(id) ON DELETE CASCADE,
        outcome TEXT NOT NULL CHECK(outcome IN ('winner', 'loser', 'cancelled')),
        credits INTEGER NOT NULL CHECK(credits >= 0),
        winning_option_id INTEGER REFERENCES bet_market_options(id),
        operation_key TEXT NOT NULL UNIQUE,
        settled_at TEXT NOT NULL
      )
    ''');
    await database.execute(
      'CREATE INDEX bet_settlements_fight_idx '
      'ON bet_settlements(fight_id, settled_at)',
    );
  }

  Future<void> _createMarketCancellationTable(DatabaseExecutor database) async {
    await database.execute('''
      CREATE TABLE market_cancellations (
        market_id INTEGER PRIMARY KEY REFERENCES bet_markets(id)
          ON DELETE CASCADE,
        fight_id INTEGER NOT NULL REFERENCES mma_fights(id)
          ON DELETE CASCADE,
        admin_user_id INTEGER NOT NULL REFERENCES users(id),
        cancelled_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createAppPreferencesTable(DatabaseExecutor database) async {
    // Preferências pequenas, como o tema, não precisam de tabelas específicas.
    await database.execute('''
      CREATE TABLE app_preferences (
        preference_key TEXT PRIMARY KEY NOT NULL,
        preference_value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    final opening = _opening;
    if (opening == null) return;

    final database = await opening;
    await database.close();
    _opening = null;
  }
}

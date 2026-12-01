import 'package:sqflite/sqflite.dart';

import '../../models/mma_catalog.dart';
import '../../models/mma_data_conflict.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_feed.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../database/app_database.dart';

/// Guarda o cache da ESPN e os cadastros manuais no mesmo catálogo local.
class MmaRepository {
  const MmaRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<MmaCatalog> loadCatalog({String? apiMessage}) async {
    final database = await _appDatabase.database;
    final eventRows = await database.query(
      'mma_events',
      orderBy: 'CASE WHEN starts_at IS NULL THEN 1 ELSE 0 END, starts_at',
    );
    final fighterRows = await database.query(
      'mma_fighters',
      orderBy: 'name COLLATE NOCASE',
    );
    // Prefere os nomes manuais quando a ESPN e o cadastro compartilham um ID.
    final fightRows = await database.rawQuery('''
      SELECT f.*, f.fighter_a_id AS fight_fighter_a_id,
             f.fighter_b_id AS fight_fighter_b_id,
             e.source_id AS event_source_id,
             r.status AS result_status,
             r.duration_seconds AS result_duration_seconds,
             COALESCE(r.winner_id, f.winner_id) AS display_winner_id,
             COALESCE(r.result_method, f.result_method) AS display_result_method,
             COALESCE(r.result_round, f.result_round) AS display_result_round,
             COALESCE(manual_a.id, a.id) AS display_fighter_a_id,
             COALESCE(manual_a.source_id, a.source_id)
               AS display_fighter_a_source_id,
             COALESCE(manual_a.name, a.name) AS display_fighter_a_name,
             COALESCE(manual_b.id, b.id) AS display_fighter_b_id,
             COALESCE(manual_b.source_id, b.source_id)
               AS display_fighter_b_source_id,
             COALESCE(manual_b.name, b.name) AS display_fighter_b_name,
             w.source_id AS winner_source_id
      FROM mma_fights f
      INNER JOIN mma_events e ON e.id = f.event_id
      INNER JOIN mma_fighters a ON a.id = f.fighter_a_id
      INNER JOIN mma_fighters b ON b.id = f.fighter_b_id
      LEFT JOIN mma_fighters manual_a
        ON manual_a.source = 'manual' AND manual_a.source_id = a.source_id
      LEFT JOIN mma_fighters manual_b
        ON manual_b.source = 'manual' AND manual_b.source_id = b.source_id
      LEFT JOIN fight_results r ON r.fight_id = f.id
      LEFT JOIN mma_fighters w ON w.id = COALESCE(r.winner_id, f.winner_id)
      ORDER BY CASE WHEN f.starts_at IS NULL THEN 1 ELSE 0 END, f.starts_at
    ''');
    final conflicts = await _dataConflicts(database);
    return MmaCatalog(
      events: eventRows.map(MmaEvent.fromMap).toList(growable: false),
      fights: fightRows.map(MmaFight.fromMap).toList(growable: false),
      fighters: fighterRows.map(MmaFighter.fromMap).toList(growable: false),
      conflicts: conflicts,
      apiMessage: apiMessage,
    );
  }

  Future<MmaEvent?> eventById(int id) async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'mma_events',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : MmaEvent.fromMap(rows.single);
  }

  Future<MmaFight?> fightById(int id) async {
    final database = await _appDatabase.database;
    final rows = await database.rawQuery(
      '''
      SELECT f.*, f.fighter_a_id AS fight_fighter_a_id,
             f.fighter_b_id AS fight_fighter_b_id,
             e.source_id AS event_source_id,
             r.status AS result_status,
             r.duration_seconds AS result_duration_seconds,
             COALESCE(r.winner_id, f.winner_id) AS display_winner_id,
             COALESCE(r.result_method, f.result_method) AS display_result_method,
             COALESCE(r.result_round, f.result_round) AS display_result_round,
             COALESCE(manual_a.id, a.id) AS display_fighter_a_id,
             COALESCE(manual_a.source_id, a.source_id)
               AS display_fighter_a_source_id,
             COALESCE(manual_a.name, a.name) AS display_fighter_a_name,
             COALESCE(manual_b.id, b.id) AS display_fighter_b_id,
             COALESCE(manual_b.source_id, b.source_id)
               AS display_fighter_b_source_id,
             COALESCE(manual_b.name, b.name) AS display_fighter_b_name,
             w.source_id AS winner_source_id
      FROM mma_fights f
      INNER JOIN mma_events e ON e.id = f.event_id
      INNER JOIN mma_fighters a ON a.id = f.fighter_a_id
      INNER JOIN mma_fighters b ON b.id = f.fighter_b_id
      LEFT JOIN mma_fighters manual_a
        ON manual_a.source = 'manual' AND manual_a.source_id = a.source_id
      LEFT JOIN mma_fighters manual_b
        ON manual_b.source = 'manual' AND manual_b.source_id = b.source_id
      LEFT JOIN fight_results r ON r.fight_id = f.id
      LEFT JOIN mma_fighters w ON w.id = COALESCE(r.winner_id, f.winner_id)
      WHERE f.id = ?
      LIMIT 1
    ''',
      [id],
    );
    return rows.isEmpty ? null : MmaFight.fromMap(rows.single);
  }

  Future<MmaFighter?> fighterById(int id) async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'mma_fighters',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : MmaFighter.fromMap(rows.single);
  }

  Future<List<MmaFighter>> fighters() async {
    final database = await _appDatabase.database;
    final rows = await database.query(
      'mma_fighters',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(MmaFighter.fromMap).toList(growable: false);
  }

  Future<List<MmaFight>> fightsForFighter(int fighterId) async {
    final database = await _appDatabase.database;
    final rows = await database.rawQuery(
      '''
      SELECT f.*, f.fighter_a_id AS fight_fighter_a_id,
             f.fighter_b_id AS fight_fighter_b_id,
             e.source_id AS event_source_id,
             r.status AS result_status,
             r.duration_seconds AS result_duration_seconds,
             COALESCE(r.winner_id, f.winner_id) AS display_winner_id,
             COALESCE(r.result_method, f.result_method) AS display_result_method,
             COALESCE(r.result_round, f.result_round) AS display_result_round,
             COALESCE(manual_a.id, a.id) AS display_fighter_a_id,
             COALESCE(manual_a.source_id, a.source_id)
               AS display_fighter_a_source_id,
             COALESCE(manual_a.name, a.name) AS display_fighter_a_name,
             COALESCE(manual_b.id, b.id) AS display_fighter_b_id,
             COALESCE(manual_b.source_id, b.source_id)
               AS display_fighter_b_source_id,
             COALESCE(manual_b.name, b.name) AS display_fighter_b_name,
             w.source_id AS winner_source_id
      FROM mma_fights f
      INNER JOIN mma_events e ON e.id = f.event_id
      INNER JOIN mma_fighters a ON a.id = f.fighter_a_id
      INNER JOIN mma_fighters b ON b.id = f.fighter_b_id
      LEFT JOIN mma_fighters manual_a
        ON manual_a.source = 'manual' AND manual_a.source_id = a.source_id
      LEFT JOIN mma_fighters manual_b
        ON manual_b.source = 'manual' AND manual_b.source_id = b.source_id
      LEFT JOIN fight_results r ON r.fight_id = f.id
      LEFT JOIN mma_fighters w ON w.id = COALESCE(r.winner_id, f.winner_id)
      WHERE f.fighter_a_id IN (
        SELECT id FROM mma_fighters
        WHERE id = ? OR (
          source_id IS NOT NULL AND
          source_id = (SELECT source_id FROM mma_fighters WHERE id = ?)
        )
      ) OR f.fighter_b_id IN (
        SELECT id FROM mma_fighters
        WHERE id = ? OR (
          source_id IS NOT NULL AND
          source_id = (SELECT source_id FROM mma_fighters WHERE id = ?)
        )
      )
      ORDER BY CASE WHEN f.starts_at IS NULL THEN 1 ELSE 0 END, f.starts_at DESC
    ''',
      [fighterId, fighterId, fighterId, fighterId],
    );
    return rows.map(MmaFight.fromMap).toList(growable: false);
  }

  Future<MmaEvent> saveManualEvent(MmaEvent event) async {
    final database = await _appDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final values = <String, Object?>{
      'source_id': _clean(event.externalId),
      'source': MmaDataSource.manual.databaseValue,
      'name': event.name.trim(),
      'organization': event.organization.trim(),
      'starts_at': event.startsAt?.toUtc().toIso8601String(),
      'venue': _clean(event.venue),
      'status': event.status.databaseValue,
      'last_synced_at': null,
      'updated_at': now,
    };
    final id = await database.transaction((transaction) async {
      if (event.id == null) {
        return transaction.insert('mma_events', {...values, 'created_at': now});
      }
      final changed = await transaction.update(
        'mma_events',
        values,
        where: 'id = ? AND source = ?',
        whereArgs: [event.id, MmaDataSource.manual.databaseValue],
      );
      if (changed != 1) {
        throw StateError('Cadastro manual de evento não encontrado.');
      }
      return event.id!;
    });
    return (await eventById(id))!;
  }

  Future<MmaFighter> saveManualFighter(MmaFighter fighter) async {
    final database = await _appDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final values = <String, Object?>{
      'source_id': _clean(fighter.externalId),
      'source': MmaDataSource.manual.databaseValue,
      'name': fighter.name.trim(),
      'avatar_url': _clean(fighter.avatarUrl),
      'nationality': _clean(fighter.nationality),
      'weight_class': _clean(fighter.weightClass),
      'age': fighter.age,
      'height_cm': fighter.heightCm,
      'reach_cm': fighter.reachCm,
      'wins': fighter.wins,
      'losses': fighter.losses,
      'draws': fighter.draws,
      'ko_tko_wins': fighter.koTkoWins,
      'submission_wins': fighter.submissionWins,
      'updated_at': now,
    };
    final id = await database.transaction((transaction) async {
      if (fighter.id == null) {
        return transaction.insert('mma_fighters', {
          ...values,
          'created_at': now,
        });
      }
      final changed = await transaction.update(
        'mma_fighters',
        values,
        where: 'id = ? AND source = ?',
        whereArgs: [fighter.id, MmaDataSource.manual.databaseValue],
      );
      if (changed != 1) {
        throw StateError('Cadastro manual de lutador não encontrado.');
      }
      return fighter.id!;
    });
    return (await fighterById(id))!;
  }

  Future<MmaFight> saveManualFight(MmaFight fight) async {
    if (fight.eventId == null ||
        fight.fighterAId == null ||
        fight.fighterBId == null ||
        fight.fighterAId == fight.fighterBId) {
      throw ArgumentError(
        'Evento e dois lutadores diferentes são obrigatórios.',
      );
    }

    final database = await _appDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final values = <String, Object?>{
      'source_id': _clean(fight.externalId),
      'source': MmaDataSource.manual.databaseValue,
      'event_id': fight.eventId,
      'fighter_a_id': fight.fighterAId,
      'fighter_b_id': fight.fighterBId,
      'weight_class': _clean(fight.weightClass),
      'rounds': fight.rounds,
      'starts_at': fight.startsAt?.toUtc().toIso8601String(),
      'status': fight.status.databaseValue,
      'winner_id': fight.winnerId,
      'result_method': _clean(fight.resultMethod),
      'result_round': fight.resultRound,
      'updated_at': now,
    };
    final id = await database.transaction((transaction) async {
      if (fight.id == null) {
        return transaction.insert('mma_fights', {...values, 'created_at': now});
      }
      final changed = await transaction.update(
        'mma_fights',
        values,
        where: 'id = ? AND source = ?',
        whereArgs: [fight.id, MmaDataSource.manual.databaseValue],
      );
      if (changed != 1) {
        throw StateError('Cadastro manual de confronto não encontrado.');
      }
      return fight.id!;
    });
    return (await fightById(id))!;
  }

  Future<void> saveFeed(MmaFeed feed) async {
    final database = await _appDatabase.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await database.transaction((transaction) async {
      final eventIds = <String, int>{};
      for (final event in feed.events) {
        final externalId = event.externalId;
        if (externalId == null || externalId.isEmpty) continue;
        eventIds[externalId] = await _upsert(
          transaction,
          'mma_events',
          externalId,
          {
            'name': event.name,
            'organization': event.organization,
            'starts_at': event.startsAt?.toUtc().toIso8601String(),
            'venue': event.venue,
            'status': event.status.databaseValue,
            'last_synced_at': now,
            'updated_at': now,
          },
        );
      }

      final fighterIds = <String, int>{};
      for (final fighter in feed.fighters) {
        final externalId = fighter.externalId;
        if (externalId == null || externalId.isEmpty) continue;
        fighterIds[externalId] = await _upsert(
          transaction,
          'mma_fighters',
          externalId,
          {
            'name': fighter.name,
            'avatar_url': fighter.avatarUrl,
            'nationality': fighter.nationality,
            'weight_class': fighter.weightClass,
            'age': fighter.age,
            'height_cm': fighter.heightCm,
            'reach_cm': fighter.reachCm,
            'wins': fighter.wins,
            'losses': fighter.losses,
            'draws': fighter.draws,
            'ko_tko_wins': fighter.koTkoWins,
            'submission_wins': fighter.submissionWins,
            'updated_at': now,
          },
        );
      }

      for (final fight in feed.fights) {
        final fightExternalId = fight.externalId;
        final eventExternalId = fight.eventExternalId;
        final fighterAExternalId = fight.fighterAExternalId;
        final fighterBExternalId = fight.fighterBExternalId;
        if (fightExternalId == null ||
            eventExternalId == null ||
            fighterAExternalId == null ||
            fighterBExternalId == null) {
          continue;
        }
        final eventId = eventIds[eventExternalId];
        final fighterAId = fighterIds[fighterAExternalId];
        final fighterBId = fighterIds[fighterBExternalId];
        if (eventId == null || fighterAId == null || fighterBId == null) {
          continue;
        }
        await _upsert(transaction, 'mma_fights', fightExternalId, {
          'event_id': eventId,
          'fighter_a_id': fighterAId,
          'fighter_b_id': fighterBId,
          'weight_class': fight.weightClass,
          'rounds': fight.rounds,
          'starts_at': fight.startsAt?.toUtc().toIso8601String(),
          'status': fight.status.databaseValue,
          'winner_id': fighterIds[fight.winnerExternalId],
          'result_method': fight.resultMethod,
          'result_round': fight.resultRound,
          'updated_at': now,
        });
      }
    });
  }

  Future<int> _upsert(
    Transaction transaction,
    String table,
    String externalId,
    Map<String, Object?> values,
  ) async {
    final rows = await transaction.query(
      table,
      columns: ['id'],
      where: 'source = ? AND source_id = ?',
      whereArgs: [MmaDataSource.espn.databaseValue, externalId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return transaction.insert(table, {
        ...values,
        'source': MmaDataSource.espn.databaseValue,
        'source_id': externalId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    final id = rows.single['id']! as int;
    await transaction.update(table, values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<List<MmaDataConflict>> _dataConflicts(
    DatabaseExecutor database,
  ) async {
    // Mantém a divergência visível para revisão, mesmo com a preferência manual.
    final conflicts = <MmaDataConflict>[];
    final eventRows = await database.rawQuery('''
      SELECT m.source_id, m.name AS manual_name, a.name AS api_name,
             m.name AS m_name, a.name AS a_name,
             m.organization AS m_organization, a.organization AS a_organization,
             m.starts_at AS m_starts_at, a.starts_at AS a_starts_at,
             m.venue AS m_venue, a.venue AS a_venue,
             m.status AS m_status, a.status AS a_status
      FROM mma_events m
      INNER JOIN mma_events a ON a.source_id = m.source_id
      WHERE m.source = 'manual' AND a.source = 'espn'
        AND m.source_id IS NOT NULL
    ''');
    conflicts.addAll(
      _buildConflicts(eventRows, 'Evento', const {
        'Nome': ('m_name', 'a_name'),
        'Organização': ('m_organization', 'a_organization'),
        'Data e hora': ('m_starts_at', 'a_starts_at'),
        'Local': ('m_venue', 'a_venue'),
        'Situação': ('m_status', 'a_status'),
      }),
    );

    final fighterRows = await database.rawQuery('''
      SELECT m.source_id, m.name AS manual_name, a.name AS api_name,
             m.name AS m_name, a.name AS a_name,
             m.nationality AS m_nationality, a.nationality AS a_nationality,
             m.weight_class AS m_weight, a.weight_class AS a_weight,
             m.age AS m_age, a.age AS a_age,
             m.height_cm AS m_height, a.height_cm AS a_height,
             m.reach_cm AS m_reach, a.reach_cm AS a_reach,
             m.wins AS m_wins, a.wins AS a_wins,
             m.losses AS m_losses, a.losses AS a_losses,
             m.draws AS m_draws, a.draws AS a_draws
      FROM mma_fighters m
      INNER JOIN mma_fighters a ON a.source_id = m.source_id
      WHERE m.source = 'manual' AND a.source = 'espn'
        AND m.source_id IS NOT NULL
    ''');
    conflicts.addAll(
      _buildConflicts(fighterRows, 'Lutador', const {
        'Nome': ('m_name', 'a_name'),
        'Nacionalidade': ('m_nationality', 'a_nationality'),
        'Categoria': ('m_weight', 'a_weight'),
        'Idade': ('m_age', 'a_age'),
        'Altura': ('m_height', 'a_height'),
        'Envergadura': ('m_reach', 'a_reach'),
        'Vitórias': ('m_wins', 'a_wins'),
        'Derrotas': ('m_losses', 'a_losses'),
        'Empates': ('m_draws', 'a_draws'),
      }),
    );

    final fightRows = await database.rawQuery('''
      SELECT m.source_id, ma.name || ' vs. ' || mb.name AS manual_name,
             aa.name || ' vs. ' || ab.name AS api_name,
             ma.name AS m_fighter_a, aa.name AS a_fighter_a,
             mb.name AS m_fighter_b, ab.name AS a_fighter_b,
             m.weight_class AS m_weight, a.weight_class AS a_weight,
             m.rounds AS m_rounds, a.rounds AS a_rounds,
             m.starts_at AS m_starts_at, a.starts_at AS a_starts_at,
             m.status AS m_status, a.status AS a_status
      FROM mma_fights m
      INNER JOIN mma_fights a ON a.source_id = m.source_id
      INNER JOIN mma_fighters ma ON ma.id = m.fighter_a_id
      INNER JOIN mma_fighters mb ON mb.id = m.fighter_b_id
      INNER JOIN mma_fighters aa ON aa.id = a.fighter_a_id
      INNER JOIN mma_fighters ab ON ab.id = a.fighter_b_id
      WHERE m.source = 'manual' AND a.source = 'espn'
        AND m.source_id IS NOT NULL
    ''');
    conflicts.addAll(
      _buildConflicts(fightRows, 'Confronto', const {
        'Lutador A': ('m_fighter_a', 'a_fighter_a'),
        'Lutador B': ('m_fighter_b', 'a_fighter_b'),
        'Categoria': ('m_weight', 'a_weight'),
        'Rounds': ('m_rounds', 'a_rounds'),
        'Data e hora': ('m_starts_at', 'a_starts_at'),
        'Situação': ('m_status', 'a_status'),
      }),
    );
    return conflicts;
  }

  List<MmaDataConflict> _buildConflicts(
    List<Map<String, Object?>> rows,
    String entity,
    Map<String, (String, String)> fieldColumns,
  ) {
    final conflicts = <MmaDataConflict>[];
    for (final row in rows) {
      final differingFields = fieldColumns.entries
          .where((entry) => row[entry.value.$1] != row[entry.value.$2])
          .map((entry) => entry.key)
          .toList(growable: false);
      if (differingFields.isEmpty) continue;
      conflicts.add(
        MmaDataConflict(
          entity: entity,
          externalId: row['source_id']! as String,
          manualName: row['manual_name']! as String,
          apiName: row['api_name']! as String,
          fields: differingFields,
        ),
      );
    }
    return conflicts;
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}

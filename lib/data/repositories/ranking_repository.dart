import '../database/app_database.dart';
import '../../models/ranking_entry.dart';

/// Consolida estatísticas apenas dos palpites já encerrados.
class RankingRepository {
  const RankingRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<List<RankingEntry>> activeUserStatistics() async {
    final database = await _appDatabase.database;
    // Pendentes e cancelados ficam fora do total e do aproveitamento.
    final rows = await database.rawQuery('''
      SELECT
        users.id AS user_id,
        users.name AS user_name,
        COUNT(bets.id) AS finalized_bets,
        COALESCE(
          SUM(CASE WHEN bets.status = 'winner' THEN 1 ELSE 0 END),
          0
        ) AS correct_bets
      FROM users
      LEFT JOIN bets
        ON bets.user_id = users.id
        AND bets.status IN ('winner', 'loser')
      WHERE users.is_active = 1
      GROUP BY users.id, users.name
    ''');
    return rows.map(RankingEntry.fromMap).toList(growable: false);
  }
}

import 'package:fightbet/models/ranking_entry.dart';
import 'package:fightbet/services/ranking_service.dart';

class FakeRankingService implements RankingService {
  const FakeRankingService({this.entries = const []});

  final List<RankingEntry> entries;

  @override
  Future<List<RankingEntry>> loadRanking() async => entries;

  @override
  Future<RankingEntry> loadPersonalStats(int userId) async {
    return entries.where((entry) => entry.userId == userId).firstOrNull ??
        RankingEntry(
          userId: userId,
          userName: 'Conta local',
          finalizedBets: 0,
          correctBets: 0,
        );
  }
}

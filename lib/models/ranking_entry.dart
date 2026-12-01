import '../core/constants/ranking_settings.dart';

class RankingEntry {
  const RankingEntry({
    required this.userId,
    required this.userName,
    required this.finalizedBets,
    required this.correctBets,
    this.position,
  });

  final int? position;
  final int userId;
  final String userName;
  final int finalizedBets;
  final int correctBets;

  /// Pontua apenas os acertos; palpites perdedores não acrescentam pontos.
  int get points => correctBets * RankingSettings.pointsPerCorrectBet;

  int get incorrectBets => finalizedBets - correctBets;

  double get accuracyPercent =>
      finalizedBets == 0 ? 0 : correctBets * 100 / finalizedBets;

  RankingEntry withPosition(int value) => RankingEntry(
    position: value,
    userId: userId,
    userName: userName,
    finalizedBets: finalizedBets,
    correctBets: correctBets,
  );

  factory RankingEntry.fromMap(Map<String, Object?> map) {
    return RankingEntry(
      userId: map['user_id']! as int,
      userName: map['user_name']! as String,
      finalizedBets: map['finalized_bets']! as int,
      correctBets: map['correct_bets']! as int,
    );
  }
}

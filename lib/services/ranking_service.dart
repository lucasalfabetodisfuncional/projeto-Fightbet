import 'package:sqflite/sqflite.dart';

import '../data/repositories/ranking_repository.dart';
import '../models/ranking_entry.dart';
import 'auth/auth_exception.dart';
import 'auth/auth_service.dart';

abstract interface class RankingService {
  Future<List<RankingEntry>> loadRanking();

  Future<RankingEntry> loadPersonalStats(int userId);
}

class LocalRankingService implements RankingService {
  const LocalRankingService(this._repository, this._authService);

  final RankingRepository _repository;
  final AuthService _authService;

  @override
  Future<List<RankingEntry>> loadRanking() async {
    try {
      final entries = await _repository.activeUserStatistics();
      return _rank(entries);
    } on DatabaseException {
      throw RankingException.storageUnavailable();
    }
  }

  @override
  Future<RankingEntry> loadPersonalStats(int userId) async {
    try {
      final sessionUser = await _authService.restoreSession();
      if (sessionUser == null || sessionUser.id != userId) {
        throw RankingException.unauthenticated();
      }

      final entries = await _repository.activeUserStatistics();
      final personalEntry = entries
          .where((entry) => entry.userId == userId)
          .firstOrNull;
      if (personalEntry == null) throw RankingException.accountUnavailable();

      final rankedEntries = _rank(entries);
      return rankedEntries.firstWhere(
        (entry) => entry.userId == userId,
        orElse: () => personalEntry,
      );
    } on AuthException catch (error) {
      if (error.failure == AuthFailure.inactiveAccount) {
        throw RankingException.inactiveAccount();
      }
      if (error.failure == AuthFailure.storageUnavailable) {
        throw RankingException.storageUnavailable();
      }
      throw RankingException.unauthenticated();
    } on DatabaseException {
      throw RankingException.storageUnavailable();
    }
  }

  List<RankingEntry> _rank(List<RankingEntry> entries) {
    // Pontos lideram; aproveitamento, volume e nome resolvem os empates.
    final eligible =
        entries.where((entry) => entry.finalizedBets > 0).toList(growable: true)
          ..sort((first, second) {
            final pointsOrder = second.points.compareTo(first.points);
            if (pointsOrder != 0) return pointsOrder;
            final accuracyOrder = second.accuracyPercent.compareTo(
              first.accuracyPercent,
            );
            if (accuracyOrder != 0) return accuracyOrder;
            final volumeOrder = second.finalizedBets.compareTo(
              first.finalizedBets,
            );
            if (volumeOrder != 0) return volumeOrder;
            return first.userName.toLowerCase().compareTo(
              second.userName.toLowerCase(),
            );
          });

    return List.unmodifiable([
      for (var index = 0; index < eligible.length; index++)
        eligible[index].withPosition(index + 1),
    ]);
  }
}

enum RankingFailure {
  unauthenticated,
  inactiveAccount,
  accountUnavailable,
  storageUnavailable,
}

class RankingException implements Exception {
  const RankingException(this.failure, this.message);

  const RankingException.unauthenticated()
    : this(
        RankingFailure.unauthenticated,
        'Entre na sua conta para ver suas estatísticas pessoais.',
      );
  const RankingException.inactiveAccount()
    : this(
        RankingFailure.inactiveAccount,
        'A conta está inativa; não é possível carregar as estatísticas.',
      );
  const RankingException.accountUnavailable()
    : this(
        RankingFailure.accountUnavailable,
        'Não foi possível localizar as estatísticas desta conta.',
      );
  const RankingException.storageUnavailable()
    : this(
        RankingFailure.storageUnavailable,
        'Não foi possível consultar os dados locais do ranking.',
      );

  final RankingFailure failure;
  final String message;
}

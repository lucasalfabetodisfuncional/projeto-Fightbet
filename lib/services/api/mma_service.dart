import '../../models/mma_catalog.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';

abstract interface class MmaService {
  Future<MmaCatalog> loadCatalog();
  Future<MmaEvent?> eventById(int id);
  Future<MmaFight?> fightById(int id);
  Future<MmaFighter?> fighterById(int id);
  Future<List<MmaFighter>> fighters();
  Future<List<MmaFight>> fightsForFighter(int fighterId);
  Future<MmaEvent> saveManualEvent({
    int? id,
    required String name,
    required String organization,
    required DateTime? startsAt,
    required String? venue,
    required String? externalId,
    required MmaStatus status,
  });
  Future<MmaFighter> saveManualFighter({
    int? id,
    required String name,
    required String? externalId,
    required String? avatarUrl,
    required String? nationality,
    required String? weightClass,
    required int? age,
    required double? heightCm,
    required double? reachCm,
    required int? wins,
    required int? losses,
    required int? draws,
    required int? koTkoWins,
    required int? submissionWins,
  });
  Future<MmaFight> saveManualFight({
    int? id,
    required int eventId,
    required int fighterAId,
    required int fighterBId,
    required String? externalId,
    required String? weightClass,
    required int? rounds,
    required DateTime? startsAt,
    required MmaStatus status,
  });
}

class MmaServiceException implements Exception {
  const MmaServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

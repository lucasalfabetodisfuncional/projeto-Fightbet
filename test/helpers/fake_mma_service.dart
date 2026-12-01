import 'package:fightbet/models/mma_catalog.dart';
import 'package:fightbet/models/mma_event.dart';
import 'package:fightbet/models/mma_fight.dart';
import 'package:fightbet/models/mma_fighter.dart';
import 'package:fightbet/models/mma_status.dart';
import 'package:fightbet/services/api/mma_service.dart';

class FakeMmaService implements MmaService {
  FakeMmaService({this.catalog = const MmaCatalog.empty()});

  final MmaCatalog catalog;

  @override
  Future<MmaCatalog> loadCatalog() async => catalog;

  @override
  Future<MmaEvent?> eventById(int id) async {
    for (final event in catalog.events) {
      if (event.id == id) return event;
    }
    return null;
  }

  @override
  Future<MmaFight?> fightById(int id) async {
    for (final fight in catalog.fights) {
      if (fight.id == id) return fight;
    }
    return null;
  }

  @override
  Future<MmaFighter?> fighterById(int id) async {
    for (final fighter in catalog.fighters) {
      if (fighter.id == id) return fighter;
    }
    return null;
  }

  @override
  Future<List<MmaFighter>> fighters() async => catalog.fighters;

  @override
  Future<List<MmaFight>> fightsForFighter(int fighterId) async {
    return catalog.fights
        .where(
          (fight) =>
              fight.fighterAId == fighterId || fight.fighterBId == fighterId,
        )
        .toList(growable: false);
  }

  @override
  Future<MmaEvent> saveManualEvent({
    int? id,
    required String name,
    required String organization,
    required DateTime? startsAt,
    required String? venue,
    required String? externalId,
    required MmaStatus status,
  }) {
    throw UnsupportedError('Fake service is read-only in widget tests.');
  }

  @override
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
  }) {
    throw UnsupportedError('Fake service is read-only in widget tests.');
  }

  @override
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
  }) {
    throw UnsupportedError('Fake service is read-only in widget tests.');
  }
}

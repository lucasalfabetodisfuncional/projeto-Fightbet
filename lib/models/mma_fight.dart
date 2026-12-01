import 'mma_data_source.dart';
import 'fight_result.dart';
import 'mma_status.dart';

class MmaFight {
  const MmaFight({
    this.id,
    this.externalId,
    this.eventId,
    this.eventExternalId,
    this.fighterAId,
    this.canonicalFighterAId,
    this.fighterAExternalId,
    required this.fighterAName,
    this.fighterBId,
    this.canonicalFighterBId,
    this.fighterBExternalId,
    required this.fighterBName,
    this.weightClass,
    this.rounds,
    this.startsAt,
    required this.status,
    required this.source,
    this.winnerId,
    this.winnerExternalId,
    this.resultMethod,
    this.resultRound,
    this.resultDurationSeconds,
    this.resultStatus,
  });

  final int? id;
  final String? externalId;
  final int? eventId;
  final String? eventExternalId;
  final int? fighterAId;
  final int? canonicalFighterAId;
  final String? fighterAExternalId;
  final String fighterAName;
  final int? fighterBId;
  final int? canonicalFighterBId;
  final String? fighterBExternalId;
  final String fighterBName;
  final String? weightClass;
  final int? rounds;
  final DateTime? startsAt;
  final MmaStatus status;
  final MmaDataSource source;
  final int? winnerId;
  final String? winnerExternalId;
  final String? resultMethod;
  final int? resultRound;
  final int? resultDurationSeconds;
  final FightResultStatus? resultStatus;

  factory MmaFight.fromMap(Map<String, Object?> map) {
    return MmaFight(
      id: map['id'] as int?,
      externalId: map['source_id'] as String?,
      eventId: map['event_id'] as int?,
      eventExternalId: map['event_source_id'] as String?,
      fighterAId: (map['display_fighter_a_id'] ?? map['fighter_a_id']) as int?,
      canonicalFighterAId:
          (map['fight_fighter_a_id'] ?? map['fighter_a_id']) as int?,
      fighterAExternalId:
          (map['display_fighter_a_source_id'] ?? map['fighter_a_source_id'])
              as String?,
      fighterAName:
          (map['display_fighter_a_name'] ??
                  map['fighter_a_name'] ??
                  'Lutador indisponível')
              as String,
      fighterBId: (map['display_fighter_b_id'] ?? map['fighter_b_id']) as int?,
      canonicalFighterBId:
          (map['fight_fighter_b_id'] ?? map['fighter_b_id']) as int?,
      fighterBExternalId:
          (map['display_fighter_b_source_id'] ?? map['fighter_b_source_id'])
              as String?,
      fighterBName:
          (map['display_fighter_b_name'] ??
                  map['fighter_b_name'] ??
                  'Lutador indisponível')
              as String,
      weightClass: map['weight_class'] as String?,
      rounds: map['rounds'] as int?,
      startsAt: _dateTime(map['starts_at']),
      status: MmaStatus.fromDatabase(map['status']! as String),
      source: MmaDataSource.fromDatabase(map['source']! as String),
      winnerId: (map['display_winner_id'] ?? map['winner_id']) as int?,
      winnerExternalId: map['winner_source_id'] as String?,
      resultMethod:
          (map['display_result_method'] ?? map['result_method']) as String?,
      resultRound: (map['display_result_round'] ?? map['result_round']) as int?,
      resultDurationSeconds: map['result_duration_seconds'] as int?,
      resultStatus: map['result_status'] == null
          ? null
          : FightResultStatus.fromDatabase(map['result_status']! as String),
    );
  }
}

DateTime? _dateTime(Object? value) {
  if (value is! String) return null;
  return DateTime.tryParse(value);
}

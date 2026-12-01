import 'mma_data_source.dart';

class MmaFighter {
  const MmaFighter({
    this.id,
    this.externalId,
    required this.name,
    this.avatarUrl,
    this.nationality,
    this.weightClass,
    this.age,
    this.heightCm,
    this.reachCm,
    this.wins,
    this.losses,
    this.draws,
    this.koTkoWins,
    this.submissionWins,
    required this.source,
  });

  final int? id;
  final String? externalId;
  final String name;
  final String? avatarUrl;
  final String? nationality;
  final String? weightClass;
  final int? age;
  final double? heightCm;
  final double? reachCm;
  final int? wins;
  final int? losses;
  final int? draws;
  final int? koTkoWins;
  final int? submissionWins;
  final MmaDataSource source;

  String get record {
    if (wins == null || losses == null || draws == null) {
      return 'Não informado pela fonte';
    }
    return '$wins-$losses-$draws';
  }

  factory MmaFighter.fromMap(Map<String, Object?> map) {
    return MmaFighter(
      id: map['id'] as int?,
      externalId: map['source_id'] as String?,
      name: map['name']! as String,
      avatarUrl: map['avatar_url'] as String?,
      nationality: map['nationality'] as String?,
      weightClass: map['weight_class'] as String?,
      age: map['age'] as int?,
      heightCm: (map['height_cm'] as num?)?.toDouble(),
      reachCm: (map['reach_cm'] as num?)?.toDouble(),
      wins: map['wins'] as int?,
      losses: map['losses'] as int?,
      draws: map['draws'] as int?,
      koTkoWins: map['ko_tko_wins'] as int?,
      submissionWins: map['submission_wins'] as int?,
      source: MmaDataSource.fromDatabase(map['source']! as String),
    );
  }
}

import '../../models/mma_status.dart';
import '../../models/fight_result.dart';
import '../../models/mma_fight.dart';
import '../indicators/app_status_badge.dart';

AppStatus appStatusForMma(MmaStatus status) {
  return switch (status) {
    MmaStatus.scheduled => AppStatus.pending,
    MmaStatus.live => AppStatus.live,
    MmaStatus.completed => AppStatus.completed,
    MmaStatus.cancelled => AppStatus.cancelled,
    MmaStatus.unknown => AppStatus.unknown,
  };
}

AppStatus appStatusForFight(MmaFight fight) {
  final resultStatus = fight.resultStatus;
  if (resultStatus == null) return appStatusForMma(fight.status);
  return switch (resultStatus) {
    FightResultStatus.scheduled => AppStatus.pending,
    FightResultStatus.completed => AppStatus.completed,
    FightResultStatus.postponed => AppStatus.postponed,
    FightResultStatus.cancelled => AppStatus.cancelled,
    FightResultStatus.noResult => AppStatus.noResult,
  };
}

String displayMmaDate(DateTime? date) {
  if (date == null) return 'Data e horário não informados pela fonte.';
  final local = date.toLocal();
  final datePart =
      '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/${local.year}';
  final timePart =
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
  return '$datePart às $timePart';
}

String unavailableMmaValue(Object? value) {
  if (value == null) return 'Não informado pela fonte';
  if (value is String && value.trim().isEmpty) {
    return 'Não informado pela fonte';
  }
  return value.toString();
}

String mmaFighterAvatarUrl({
  required String name,
  String? externalId,
  String? avatarUrl,
}) {
  if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
    return avatarUrl.trim();
  }

  const knownAthletes = <String, String>{
    'robert bryczek':
        'https://a.espncdn.com/i/headshots/mma/players/full/4341572.png',
    'anvarbek daniyalbekov':
        'https://a.espncdn.com/i/headshots/mma/players/full/5212599.png',
    'junyong park':
        'https://a.espncdn.com/i/headshots/mma/players/full/4275043.png',
    'jun yong park':
        'https://a.espncdn.com/i/headshots/mma/players/full/4275043.png',
    'marco tulio':
        'https://a.espncdn.com/i/headshots/mma/players/full/5138111.png',
  };

  final normalizedName = name
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final knownUrl = knownAthletes[normalizedName];
  if (knownUrl != null) return knownUrl;

  final id = externalId?.trim();
  if (id != null && RegExp(r'^\d+$').hasMatch(id)) {
    return 'https://a.espncdn.com/i/headshots/mma/players/full/$id.png';
  }
  return '';
}

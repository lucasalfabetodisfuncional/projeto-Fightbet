import 'mma_data_source.dart';
import 'mma_status.dart';

class MmaEvent {
  const MmaEvent({
    this.id,
    this.externalId,
    required this.name,
    required this.organization,
    this.startsAt,
    this.venue,
    required this.status,
    required this.source,
    this.lastSyncedAt,
  });

  final int? id;
  final String? externalId;
  final String name;
  final String organization;
  final DateTime? startsAt;
  final String? venue;
  final MmaStatus status;
  final MmaDataSource source;
  final DateTime? lastSyncedAt;

  factory MmaEvent.fromMap(Map<String, Object?> map) {
    return MmaEvent(
      id: map['id'] as int?,
      externalId: map['source_id'] as String?,
      name: map['name']! as String,
      organization: map['organization']! as String,
      startsAt: _dateTime(map['starts_at']),
      venue: map['venue'] as String?,
      status: MmaStatus.fromDatabase(map['status']! as String),
      source: MmaDataSource.fromDatabase(map['source']! as String),
      lastSyncedAt: _dateTime(map['last_synced_at']),
    );
  }
}

DateTime? _dateTime(Object? value) {
  if (value is! String) return null;
  return DateTime.tryParse(value);
}

enum MmaStatus {
  scheduled('scheduled', 'Agendado'),
  live('live', 'Em andamento'),
  completed('completed', 'Concluído'),
  cancelled('cancelled', 'Cancelado'),
  unknown('unknown', 'Indisponível');

  const MmaStatus(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static MmaStatus fromDatabase(String value) {
    return switch (value) {
      'scheduled' => MmaStatus.scheduled,
      'live' => MmaStatus.live,
      'completed' => MmaStatus.completed,
      'cancelled' => MmaStatus.cancelled,
      _ => MmaStatus.unknown,
    };
  }
}

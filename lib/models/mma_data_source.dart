enum MmaDataSource {
  manual('manual', 'Cadastro manual'),
  espn('espn', 'API ESPN');

  const MmaDataSource(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static MmaDataSource fromDatabase(String value) {
    return switch (value) {
      'manual' => MmaDataSource.manual,
      'espn' => MmaDataSource.espn,
      _ => throw FormatException('Unknown MMA data source: $value'),
    };
  }
}

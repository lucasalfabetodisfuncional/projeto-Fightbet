class MmaDataConflict {
  const MmaDataConflict({
    required this.entity,
    required this.externalId,
    required this.manualName,
    required this.apiName,
    required this.fields,
  });

  final String entity;
  final String externalId;
  final String manualName;
  final String apiName;
  final List<String> fields;
}

import 'package:sqflite/sqflite.dart';

import '../../data/repositories/mma_repository.dart';
import '../../models/mma_catalog.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../auth/auth_service.dart';
import 'mma_api_client.dart';
import 'mma_service.dart';

/// Combina atualização da ESPN com os cadastros manuais mantidos no aparelho.
class MmaDataService implements MmaService {
  MmaDataService(this._repository, this._authService, this._apiClient);

  final MmaRepository _repository;
  final AuthService _authService;
  final MmaApiClient _apiClient;
  Future<String?>? _refreshing;

  @override
  Future<MmaCatalog> loadCatalog() async {
    final apiMessage = await _refreshFromApi();
    try {
      return await _repository.loadCatalog(apiMessage: apiMessage);
    } on DatabaseException {
      throw const MmaServiceException(
        'Não foi possível ler os eventos locais. Tente novamente.',
      );
    }
  }

  Future<String?> _refreshFromApi() async {
    final current = _refreshing;
    if (current != null) return current;
    // Telas abertas juntas compartilham a mesma consulta à API.
    final operation = _fetchAndCache();
    _refreshing = operation;
    try {
      return await operation;
    } finally {
      if (identical(_refreshing, operation)) _refreshing = null;
    }
  }

  Future<String?> _fetchAndCache() async {
    try {
      final feed = await _apiClient.fetchFeed();
      await _repository.saveFeed(feed);
      if (feed.events.isEmpty) {
        return 'A API respondeu, mas não há eventos disponíveis no momento.';
      }
      return null;
    } on MmaApiException catch (error) {
      return error.message;
    } on DatabaseException {
      throw const MmaServiceException(
        'A resposta chegou, mas não foi possível atualizar o banco local.',
      );
    }
  }

  @override
  Future<MmaEvent?> eventById(int id) => _repository.eventById(id);

  @override
  Future<MmaFight?> fightById(int id) => _repository.fightById(id);

  @override
  Future<MmaFighter?> fighterById(int id) => _repository.fighterById(id);

  @override
  Future<List<MmaFighter>> fighters() => _repository.fighters();

  @override
  Future<List<MmaFight>> fightsForFighter(int fighterId) =>
      _repository.fightsForFighter(fighterId);

  @override
  Future<MmaEvent> saveManualEvent({
    int? id,
    required String name,
    required String organization,
    required DateTime? startsAt,
    required String? venue,
    required String? externalId,
    required MmaStatus status,
  }) async {
    await _requireAdmin();
    if (name.trim().isEmpty || organization.trim().isEmpty) {
      throw const MmaServiceException('Nome e organização são obrigatórios.');
    }
    try {
      return await _repository.saveManualEvent(
        MmaEvent(
          id: id,
          externalId: externalId,
          name: name,
          organization: organization,
          startsAt: startsAt,
          venue: venue,
          status: status,
          source: MmaDataSource.manual,
        ),
      );
    } on DatabaseException {
      throw const MmaServiceException(
        'Não foi possível salvar o evento no banco local.',
      );
    } on StateError catch (error) {
      throw MmaServiceException(error.message.toString());
    }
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
  }) async {
    await _requireAdmin();
    if (name.trim().isEmpty) {
      throw const MmaServiceException('O nome do lutador é obrigatório.');
    }
    if (age != null && age <= 0 ||
        heightCm != null && heightCm <= 0 ||
        reachCm != null && reachCm <= 0 ||
        wins != null && wins < 0 ||
        losses != null && losses < 0 ||
        draws != null && draws < 0 ||
        koTkoWins != null && koTkoWins < 0 ||
        submissionWins != null && submissionWins < 0) {
      throw const MmaServiceException(
        'Idade, medidas e estatísticas devem ser valores válidos.',
      );
    }
    if (wins != null && ((koTkoWins ?? 0) + (submissionWins ?? 0) > wins)) {
      throw const MmaServiceException(
        'Vitórias por KO/TKO e finalização não podem superar o total de vitórias.',
      );
    }
    try {
      return await _repository.saveManualFighter(
        MmaFighter(
          id: id,
          externalId: externalId,
          name: name,
          avatarUrl: avatarUrl,
          nationality: nationality,
          weightClass: weightClass,
          age: age,
          heightCm: heightCm,
          reachCm: reachCm,
          wins: wins,
          losses: losses,
          draws: draws,
          koTkoWins: koTkoWins,
          submissionWins: submissionWins,
          source: MmaDataSource.manual,
        ),
      );
    } on DatabaseException {
      throw const MmaServiceException(
        'Não foi possível salvar o lutador no banco local.',
      );
    } on StateError catch (error) {
      throw MmaServiceException(error.message.toString());
    }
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
  }) async {
    await _requireAdmin();
    if (fighterAId == fighterBId) {
      throw const MmaServiceException(
        'Um confronto exige dois lutadores diferentes.',
      );
    }
    if (rounds != null && rounds <= 0) {
      throw const MmaServiceException('O número de rounds deve ser positivo.');
    }
    try {
      final event = await _repository.eventById(eventId);
      final fighterA = await _repository.fighterById(fighterAId);
      final fighterB = await _repository.fighterById(fighterBId);
      if (event == null || fighterA == null || fighterB == null) {
        throw const MmaServiceException(
          'Selecione um evento e dois lutadores existentes.',
        );
      }
      return await _repository.saveManualFight(
        MmaFight(
          id: id,
          eventId: eventId,
          fighterAId: fighterAId,
          fighterAName: fighterA.name,
          fighterBId: fighterBId,
          fighterBName: fighterB.name,
          externalId: externalId,
          weightClass: weightClass,
          rounds: rounds,
          startsAt: startsAt,
          status: status,
          source: MmaDataSource.manual,
        ),
      );
    } on DatabaseException {
      throw const MmaServiceException(
        'Não foi possível salvar o confronto no banco local.',
      );
    } on StateError catch (error) {
      throw MmaServiceException(error.message.toString());
    }
  }

  Future<void> _requireAdmin() async {
    await _authService.requireAdmin();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_feed.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';

typedef MmaApiGet = Future<String> Function(Uri uri);

class MmaApiException implements Exception {
  const MmaApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Consulta o placar da ESPN e converte a resposta parcial para modelos locais.
class MmaApiClient {
  MmaApiClient({
    Uri? endpoint,
    MmaApiGet? get,
    this.timeout = const Duration(seconds: 12),
  }) : endpoint =
           endpoint ??
           Uri.parse(
             'https://site.api.espn.com/apis/site/v2/sports/mma/ufc/scoreboard',
           ),
       _get = get ?? _httpGet;

  final Uri endpoint;
  final MmaApiGet _get;
  final Duration timeout;

  Future<MmaFeed> fetchFeed() async {
    try {
      final body = await _get(endpoint).timeout(timeout);
      return _parseFeed(jsonDecode(body));
    } on SocketException {
      throw const MmaApiException(
        'Sem conexão com a API de MMA. Exibindo dados locais disponíveis.',
      );
    } on HttpException {
      throw const MmaApiException(
        'A API de MMA está indisponível. Exibindo dados locais disponíveis.',
      );
    } on TimeoutException {
      throw const MmaApiException(
        'A API de MMA demorou para responder. Exibindo dados locais disponíveis.',
      );
    } on FormatException {
      // Uma resposta inesperada não deve apagar o catálogo que já está no SQLite.
      throw const MmaApiException(
        'A resposta da API de MMA é inválida. Exibindo dados locais disponíveis.',
      );
    }
  }

  MmaFeed _parseFeed(Object? decoded) {
    final root = _asMap(decoded);
    final rawEvents = root['events'];
    if (rawEvents is! List) {
      throw const FormatException('API response has no events list.');
    }

    final eventsById = <String, MmaEvent>{};
    final fighters = <String, MmaFighter>{};
    final fights = <MmaFight>[];

    // O calendário da ESPN também traz eventos sem confrontos confirmados.
    final leagues = root['leagues'];
    if (leagues is List) {
      for (final rawLeague in leagues) {
        final league = _asMapOrNull(rawLeague);
        final rawCalendar = league?['calendar'];
        if (rawCalendar is! List) continue;
        final organization = _string(league?['abbreviation']) ?? 'UFC';
        for (final rawEntry in rawCalendar) {
          final entry = _asMap(rawEntry);
          final reference = _string(_asMapOrNull(entry['event'])?['\$ref']);
          final id = reference == null
              ? null
              : RegExp(r'/events/(\d+)').firstMatch(reference)?.group(1);
          final name = _string(entry['label']);
          if (id == null || name == null) continue;
          eventsById[id] = MmaEvent(
            externalId: id,
            name: name,
            organization: organization,
            startsAt: _date(entry['startDate']),
            status: MmaStatus.unknown,
            source: MmaDataSource.espn,
            lastSyncedAt: DateTime.now().toUtc(),
          );
        }
      }
    }

    for (final rawEvent in rawEvents) {
      final eventMap = _asMap(rawEvent);
      final eventId = _string(eventMap['id']);
      final eventName = _string(eventMap['name']);
      if (eventId == null || eventName == null) continue;

      final rawCompetitions = eventMap['competitions'];
      final competitions = rawCompetitions is List ? rawCompetitions : const [];
      final firstCompetition = competitions.isEmpty
          ? null
          : _asMap(competitions.first);
      final venue = firstCompetition == null
          ? null
          : _venue(_asMapOrNull(firstCompetition['venue']));
      final eventDate = _date(eventMap['date']);
      final eventStatus = firstCompetition == null
          ? MmaStatus.unknown
          : _status(firstCompetition['status']);

      eventsById[eventId] = MmaEvent(
        externalId: eventId,
        name: eventName,
        organization: 'UFC',
        startsAt: eventDate,
        venue: venue,
        status: eventStatus,
        source: MmaDataSource.espn,
        lastSyncedAt: DateTime.now().toUtc(),
      );

      for (final rawCompetition in competitions) {
        final competition = _asMap(rawCompetition);
        final competitionId = _string(competition['id']);
        final rawCompetitors = competition['competitors'];
        if (competitionId == null || rawCompetitors is! List) continue;

        final parsedCompetitors = rawCompetitors
            .map(_parseCompetitor)
            .whereType<_ParsedCompetitor>()
            .toList(growable: false);
        if (parsedCompetitors.length != 2) continue;

        final first = parsedCompetitors[0];
        final second = parsedCompetitors[1];
        fighters[first.fighter.externalId!] = first.fighter;
        fighters[second.fighter.externalId!] = second.fighter;
        final winners = parsedCompetitors.where((item) => item.winner);
        final winner = winners.isEmpty ? null : winners.first;
        final format = _asMapOrNull(competition['format']);
        final regulation = _asMapOrNull(format?['regulation']);
        final rounds = _integer(regulation?['periods']);
        final fightDate = _date(competition['date']);

        fights.add(
          MmaFight(
            externalId: competitionId,
            eventExternalId: eventId,
            fighterAExternalId: first.fighter.externalId,
            fighterAName: first.fighter.name,
            fighterBExternalId: second.fighter.externalId,
            fighterBName: second.fighter.name,
            weightClass: _string(
              _asMapOrNull(competition['type'])?['abbreviation'],
            ),
            rounds: rounds,
            startsAt: fightDate ?? eventDate,
            status: _status(competition['status']),
            source: MmaDataSource.espn,
            winnerExternalId: winner?.fighter.externalId,
          ),
        );
      }
    }

    return MmaFeed(
      events: eventsById.values.toList(growable: false),
      fighters: fighters.values.toList(growable: false),
      fights: fights,
    );
  }

  _ParsedCompetitor? _parseCompetitor(Object? raw) {
    final competitor = _asMap(raw);
    final athlete = _asMapOrNull(competitor['athlete']);
    final id = _string(athlete?['id']) ?? _string(competitor['id']);
    final name =
        _string(athlete?['fullName']) ?? _string(athlete?['displayName']);
    if (id == null || name == null) return null;

    final flag = _asMapOrNull(athlete?['flag']);
    final record = _overallRecord(competitor['records']);
    return _ParsedCompetitor(
      fighter: MmaFighter(
        externalId: id,
        name: name,
        avatarUrl: _string(_asMapOrNull(athlete?['headshot'])?['href']),
        nationality: _string(flag?['alt']),
        weightClass:
            _string(athlete?['weightClass']) ??
            _string(_asMapOrNull(athlete?['position'])?['name']),
        age: _age(athlete?['dateOfBirth']),
        heightCm: _measurementCm(athlete?['height']),
        reachCm: _measurementCm(athlete?['reach']),
        wins: record?.$1,
        losses: record?.$2,
        draws: record?.$3,
        koTkoWins: _statInt(competitor['stats'], const [
          'ko',
          'knockouts',
          'knockout',
        ]),
        submissionWins: _statInt(competitor['stats'], const [
          'submission',
          'submissions',
        ]),
        source: MmaDataSource.espn,
      ),
      winner: competitor['winner'] == true,
    );
  }

  (int, int, int)? _overallRecord(Object? rawRecords) {
    if (rawRecords is! List) return null;
    for (final rawRecord in rawRecords) {
      final record = _asMap(rawRecord);
      if (record['name'] != 'overall') continue;
      final summary = _string(record['summary']);
      final match = summary == null
          ? null
          : RegExp(r'^(\d+)-(\d+)-(\d+)$').firstMatch(summary);
      if (match == null) return null;
      return (
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    return null;
  }

  static Future<String> _httpGet(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }

  static MmaStatus _status(Object? raw) {
    final status = _asMapOrNull(raw);
    final type = _asMapOrNull(status?['type']);
    final state = _string(type?['state'])?.toLowerCase();
    final descriptor = [
      _string(type?['name']),
      _string(type?['description']),
      _string(type?['detail']),
    ].whereType<String>().join(' ').toLowerCase();
    if (descriptor.contains('cancel')) return MmaStatus.cancelled;
    if (type?['completed'] == true || state == 'post') {
      return MmaStatus.completed;
    }
    if (state == 'in') return MmaStatus.live;
    if (state == 'pre') return MmaStatus.scheduled;
    return MmaStatus.unknown;
  }

  static String? _venue(Map<String, Object?>? venue) {
    if (venue == null) return null;
    final name = _string(venue['fullName']);
    final address = _asMapOrNull(venue['address']);
    final city = _string(address?['city']);
    final country = _string(address?['country']);
    final locality = [city, country].whereType<String>().join(', ');
    if (name == null) return locality.isEmpty ? null : locality;
    return locality.isEmpty ? name : '$name, $locality';
  }

  static DateTime? _date(Object? raw) {
    final value = _string(raw);
    return value == null ? null : DateTime.tryParse(value);
  }

  static String? _string(Object? value) {
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  static int? _integer(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  static Map<String, Object?> _asMap(Object? value) {
    final map = _asMapOrNull(value);
    if (map == null) throw const FormatException('Invalid API object.');
    return map;
  }

  static Map<String, Object?>? _asMapOrNull(Object? value) {
    if (value is! Map) return null;
    return value.map((key, value) => MapEntry(key.toString(), value));
  }

  static int? _age(Object? rawBirthDate) {
    final value = _string(rawBirthDate);
    if (value == null) return null;
    final birth = DateTime.tryParse(value);
    if (birth == null) return null;
    final now = DateTime.now().toUtc();
    var age = now.year - birth.year;
    if (now.month < birth.month ||
        (now.month == birth.month && now.day < birth.day)) {
      age--;
    }
    return age > 0 ? age : null;
  }

  static double? _measurementCm(Object? raw) {
    if (raw is num) return raw.toDouble() * 2.54;
    final map = _asMapOrNull(raw);
    if (map != null) {
      final value = map['value'];
      if (value is num) return value.toDouble() * 2.54;
      final display = _string(map['displayValue']) ?? _string(map['text']);
      if (display != null) {
        final feetInches = RegExp(r"(\d+)\s*['’]\s*(\d+(?:\.\d+)?)")
            .firstMatch(display);
        if (feetInches != null) {
          final feet = int.parse(feetInches.group(1)!);
          final inches = double.parse(feetInches.group(2)!);
          return (feet * 12 + inches) * 2.54;
        }
        final cmMatch = RegExp(r'(\d+(?:\.\d+)?)\s*cm').firstMatch(display);
        if (cmMatch != null) return double.parse(cmMatch.group(1)!);
      }
    }
    final display = _string(raw);
    if (display == null) return null;
    final cmMatch = RegExp(r'(\d+(?:\.\d+)?)\s*cm').firstMatch(display);
    if (cmMatch != null) return double.parse(cmMatch.group(1)!);
    return null;
  }

  static int? _statInt(Object? rawStats, List<String> aliases) {
    if (rawStats is List) {
      for (final rawStat in rawStats) {
        final stat = _asMapOrNull(rawStat);
        if (stat == null) continue;
        final name = _string(stat['name'])?.toLowerCase();
        final abbreviation = _string(stat['abbreviation'])?.toLowerCase();
        if (name == null && abbreviation == null) continue;
        if (aliases.any((alias) => alias == name || alias == abbreviation)) {
          final value =
              stat['value'] ?? stat['displayValue'] ?? stat['summary'];
          if (value is int) return value;
          if (value is num) return value.toInt();
          final match = value is String
              ? RegExp(r'\d+').firstMatch(value)
              : null;
          if (match != null) return int.tryParse(match.group(0)!);
        }
      }
    }
    final stats = _asMapOrNull(rawStats);
    if (stats == null) return null;
    for (final alias in aliases) {
      final value = stats[alias];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is String) {
        final match = RegExp(r'\d+').firstMatch(value);
        if (match != null) return int.tryParse(match.group(0)!);
      }
    }
    return null;
  }
}

class _ParsedCompetitor {
  const _ParsedCompetitor({required this.fighter, required this.winner});

  final MmaFighter fighter;
  final bool winner;
}

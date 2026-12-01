import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/bet_market.dart';
import '../../models/fight_result.dart';
import '../../models/mma_catalog.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../../models/user_role.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../widgets/cards/matchup_card.dart';
import '../../widgets/indicators/app_status_badge.dart';
import '../../widgets/indicators/odds_badge.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../../widgets/mma/mma_presentation.dart';
import '../events/manual_mma_editor_dialog.dart';
import '../events/fight_result_editor_screen.dart';
import '../bets/bet_placement_screen.dart';
import '../bets/market_management_screen.dart';
import '../fighter_profile/fighter_profile_screen.dart';

/// Apresenta o confronto, seus mercados e o resultado já registrado.
class FightDetailsScreen extends StatefulWidget {
  const FightDetailsScreen({
    required this.fightId,
    required this.service,
    required this.bettingService,
    required this.creditService,
    required this.user,
    required this.catalog,
    this.fightResultService,
    super.key,
  });

  final int fightId;
  final MmaService service;
  final BettingService bettingService;
  final CreditService creditService;
  final AppUser user;
  final MmaCatalog catalog;
  final FightResultService? fightResultService;

  @override
  State<FightDetailsScreen> createState() => _FightDetailsScreenState();
}

class _FightDetailsScreenState extends State<FightDetailsScreen> {
  late Future<_FightDetails?> _details;
  late Future<List<BetMarket>> _markets;

  @override
  void initState() {
    super.initState();
    _details = _loadDetails();
    _markets = widget.bettingService.marketsForFight(widget.fightId);
  }

  Future<_FightDetails?> _loadDetails() async {
    final fight = await widget.service.fightById(widget.fightId);
    if (fight == null) return null;
    final eventFuture = fight.eventId == null
        ? Future<MmaEvent?>.value(null)
        : widget.service.eventById(fight.eventId!);
    final fighterAFuture = fight.fighterAId == null
        ? Future<MmaFighter?>.value(null)
        : widget.service.fighterById(fight.fighterAId!);
    final fighterBFuture = fight.fighterBId == null
        ? Future<MmaFighter?>.value(null)
        : widget.service.fighterById(fight.fighterBId!);
    final values = await Future.wait<Object?>([
      eventFuture,
      fighterAFuture,
      fighterBFuture,
    ]);
    final apiEvent = values[0] as MmaEvent?;
    final apiFighterA = values[1] as MmaFighter?;
    final apiFighterB = values[2] as MmaFighter?;
    return _FightDetails(
      fight: fight,
      event: _manualEventOverride(apiEvent),
      fighterA: _manualFighterOverride(apiFighterA),
      fighterB: _manualFighterOverride(apiFighterB),
    );
  }

  MmaEvent? _manualEventOverride(MmaEvent? event) {
    if (event?.externalId == null) return event;
    for (final candidate in widget.catalog.events) {
      if (candidate.source == MmaDataSource.manual &&
          candidate.externalId == event!.externalId) {
        return candidate;
      }
    }
    return event;
  }

  MmaFighter? _manualFighterOverride(MmaFighter? fighter) {
    if (fighter?.externalId == null) return fighter;
    for (final candidate in widget.catalog.fighters) {
      if (candidate.source == MmaDataSource.manual &&
          candidate.externalId == fighter!.externalId) {
        return candidate;
      }
    }
    return fighter;
  }

  Future<void> _edit(MmaFight fight) async {
    final saved = await ManualMmaEditorDialog.open(
      context,
      kind: MmaEditorKind.fight,
      service: widget.service,
      catalog: widget.catalog,
      fight: fight,
    );
    if (saved && mounted) setState(() => _details = _loadDetails());
  }

  Future<void> _manageMarkets(MmaFight fight) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MarketManagementScreen(
          fightId: widget.fightId,
          fightLabel: '${fight.fighterAName} x ${fight.fighterBName}',
          service: widget.bettingService,
          fightResultService: widget.fightResultService,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _markets = widget.bettingService.marketsForFight(widget.fightId);
      });
    }
  }

  Future<void> _recordResult(MmaFight fight) async {
    final service = widget.fightResultService;
    if (service == null || fight.id == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => FightResultEditorScreen(
          fight: fight,
          service: service,
          bettingService: widget.bettingService,
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _details = _loadDetails();
        _markets = widget.bettingService.marketsForFight(widget.fightId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalhes da luta'),
        actions: [
          if (widget.user.role == UserRole.admin)
            if (widget.fightResultService != null)
              FutureBuilder<_FightDetails?>(
                future: _details,
                builder: (context, snapshot) {
                  final fight = snapshot.data?.fight;
                  if (fight == null) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: 'Registrar/atualizar resultado',
                    onPressed: () => _recordResult(fight),
                    icon: const Icon(Icons.fact_check_outlined),
                  );
                },
              ),
          if (widget.user.role == UserRole.admin)
            FutureBuilder<_FightDetails?>(
              future: _details,
              builder: (context, snapshot) {
                final fight = snapshot.data?.fight;
                if (fight == null) return const SizedBox.shrink();
                return IconButton(
                  tooltip: 'Gerenciar mercados',
                  onPressed: () => _manageMarkets(fight),
                  icon: const Icon(Icons.tune),
                );
              },
            ),
          if (widget.user.role == UserRole.admin)
            FutureBuilder<_FightDetails?>(
              future: _details,
              builder: (context, snapshot) {
                final fight = snapshot.data?.fight;
                if (fight == null || fight.source != MmaDataSource.manual) {
                  return const SizedBox.shrink();
                }
                return IconButton(
                  tooltip: 'Editar confronto manual',
                  onPressed: () => _edit(fight),
                  icon: const Icon(Icons.edit_outlined),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: AppResponsiveContent(
          child: FutureBuilder<_FightDetails?>(
            future: _details,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Não foi possível carregar os detalhes locais.'),
                );
              }
              final details = snapshot.data;
              if (details == null) {
                return const Center(child: Text('Luta não encontrada.'));
              }
              return _content(details);
            },
          ),
        ),
      ),
    );
  }

  Widget _content(_FightDetails details) {
    final fight = details.fight;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
      children: [
        if (details.event != null) ...[
          Text(
            details.event!.name,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.small),
        ],
        MatchupCard(
          firstFighter: fight.fighterAName,
          secondFighter: fight.fighterBName,
          firstFighterImageUrl: mmaFighterAvatarUrl(
            name: fight.fighterAName,
            externalId: details.fighterA?.externalId,
            avatarUrl: details.fighterA?.avatarUrl,
          ),
          secondFighterImageUrl: mmaFighterAvatarUrl(
            name: fight.fighterBName,
            externalId: details.fighterB?.externalId,
            avatarUrl: details.fighterB?.avatarUrl,
          ),
          firstFighterRecord: details.fighterA?.record,
          secondFighterRecord: details.fighterB?.record,
          division: fight.weightClass ?? 'Categoria não informada pela fonte',
          status: appStatusForFight(fight),
        ),
        const SizedBox(height: AppSpacing.medium),
        if (details.fighterA?.id != null)
          _fighterLink(
            details.fighterA!,
            'Ver perfil de ${fight.fighterAName}',
          ),
        if (details.fighterB?.id != null)
          _fighterLink(
            details.fighterB!,
            'Ver perfil de ${fight.fighterBName}',
          ),
        const SizedBox(height: AppSpacing.medium),
        _marketSection(fight),
        const SizedBox(height: AppSpacing.medium),
        _detail('Organização', details.event?.organization),
        _detail('Data e hora', displayMmaDate(fight.startsAt)),
        _detail('Local', details.event?.venue),
        _detail('Rounds', fight.rounds),
        _detail('Origem', fight.source.label),
        if (fight.resultStatus != null) _resultSummary(fight),
        const SizedBox(height: AppSpacing.medium),
        _fighterRecords(details.fighterA, details.fighterB),
      ],
    );
  }

  Widget _resultSummary(MmaFight fight) {
    final winnerId = fight.winnerId;
    final winnerName = winnerId == fight.canonicalFighterAId
        ? fight.fighterAName
        : winnerId == fight.canonicalFighterBId
        ? fight.fighterBName
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Resultado da luta')),
                AppStatusBadge(status: appStatusForFight(fight)),
              ],
            ),
            if (fight.resultStatus == FightResultStatus.completed) ...[
              if (winnerName != null) Text('Vencedor: $winnerName'),
              if (fight.resultMethod != null)
                Text('Método: ${fight.resultMethod}'),
              if (fight.resultRound != null)
                Text('Round: ${fight.resultRound}'),
              if (fight.resultDurationSeconds != null)
                Text(
                  'Duração: ${fight.resultDurationSeconds! ~/ 60}:'
                  '${(fight.resultDurationSeconds! % 60).toString().padLeft(2, '0')}',
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _marketSection(MmaFight fight) {
    return FutureBuilder<List<BetMarket>>(
      future: _markets,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final message = error is BettingException
              ? error.message
              : 'Não foi possível carregar os mercados locais.';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Text(message),
            ),
          );
        }
        final markets = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mercados de palpite',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.small),
            const Text(
              'Mercados e cotações são demonstrativos e cadastrados '
              'manualmente; não são cotações oficiais de API.',
            ),
            const SizedBox(height: AppSpacing.medium),
            if (markets.isEmpty)
              const Text('Nenhum mercado cadastrado para esta luta.')
            else
              ...markets.map((market) => _marketCard(fight, market)),
          ],
        );
      },
    );
  }

  Widget _marketCard(MmaFight fight, BetMarket market) {
    final started =
        fight.status != MmaStatus.scheduled ||
        (fight.resultStatus != null &&
            fight.resultStatus != FightResultStatus.scheduled) ||
        fight.startsAt == null ||
        !fight.startsAt!.isAfter(DateTime.now());
    final isOpen = market.status == BetMarketStatus.open && !started;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    market.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                AppStatusBadge(
                  status: market.status == BetMarketStatus.cancelled
                      ? AppStatus.cancelled
                      : isOpen
                      ? AppStatus.open
                      : AppStatus.locked,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.small),
            Text(market.type.label),
            const SizedBox(height: AppSpacing.small),
            for (final option in market.options)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xSmall,
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(option.label)),
                    if (option.odds == null)
                      const Text('Odd indisponível')
                    else
                      OddsBadge(value: option.odds!.toStringAsFixed(2)),
                    IconButton(
                      tooltip: isOpen && option.isActive
                          ? 'Selecionar opção'
                          : 'Mercado indisponível',
                      onPressed:
                          isOpen && option.isActive && option.odds != null
                          ? () => _openBetPlacement(fight, market, option)
                          : null,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ],
                ),
              ),
            if (started)
              const Text(
                'Palpites bloqueados: a luta começou ou não está '
                'agendada.',
              ),
            if (market.status == BetMarketStatus.closed && !started)
              const Text('Este mercado foi fechado pelo Administrador.'),
            if (market.status == BetMarketStatus.cancelled)
              const Text(
                'Este mercado foi cancelado; os palpites foram cancelados e '
                'os créditos simulados devolvidos.',
              ),
          ],
        ),
      ),
    );
  }

  void _openBetPlacement(
    MmaFight fight,
    BetMarket market,
    BetMarketOption option,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BetPlacementScreen(
          user: widget.user,
          fight: fight,
          market: market,
          option: option,
          bettingService: widget.bettingService,
          creditService: widget.creditService,
        ),
      ),
    );
  }

  Widget _fighterLink(MmaFighter fighter, String label) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.small),
      child: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FighterProfileScreen(
              fighterId: fighter.id!,
              service: widget.service,
              user: widget.user,
            ),
          ),
        ),
        icon: const Icon(Icons.person_outline),
        label: Text(label),
      ),
    );
  }

  Widget _detail(String label, Object? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xSmall),
      child: Text('$label: ${unavailableMmaValue(value)}'),
    );
  }

  Widget _fighterRecords(MmaFighter? fighterA, MmaFighter? fighterB) {
    Widget fighterDetails(MmaFighter? fighter) {
      if (fighter == null) return const SizedBox.shrink();
      return Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fighter.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xSmall),
                Text('Cartel: ${fighter.record}'),
                _detail('Categoria', fighter.weightClass),
                _detail('Idade', fighter.age),
                _detail(
                  'Altura',
                  fighter.heightCm == null
                      ? null
                      : '${fighter.heightCm!.toStringAsFixed(1)} cm',
                ),
                _detail(
                  'Envergadura',
                  fighter.reachCm == null
                      ? null
                      : '${fighter.reachCm!.toStringAsFixed(1)} cm',
                ),
                _detail('Vitórias por KO/TKO', fighter.koTkoWins),
                _detail('Vitórias por finalização', fighter.submissionWins),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Detalhes dos lutadores',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            fighterDetails(fighterA),
            const SizedBox(width: AppSpacing.small),
            fighterDetails(fighterB),
          ],
        ),
      ],
    );
  }
}

class _FightDetails {
  const _FightDetails({
    required this.fight,
    required this.event,
    required this.fighterA,
    required this.fighterB,
  });

  final MmaFight fight;
  final MmaEvent? event;
  final MmaFighter? fighterA;
  final MmaFighter? fighterB;
}

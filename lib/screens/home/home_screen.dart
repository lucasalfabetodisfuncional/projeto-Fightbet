import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/mma_catalog.dart';
import '../../models/fight_result.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../../models/credit_wallet.dart';
import '../../services/betting/credit_exception.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../services/api/mma_service.dart';
import '../../widgets/cards/credits_summary_card.dart';
import '../../widgets/cards/event_card.dart';
import '../../widgets/cards/matchup_card.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../../widgets/mma/mma_presentation.dart';
import '../fight_details/fight_details_screen.dart';
import '../events/event_fight_card_screen.dart';

/// Resume a carteira e destaca eventos e confrontos próximos.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.user,
    required this.service,
    required this.creditService,
    required this.bettingService,
    this.fightResultService,
    super.key,
  });

  final AppUser user;
  final MmaService service;
  final CreditService creditService;
  final BettingService bettingService;
  final FightResultService? fightResultService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<MmaCatalog> _catalog;
  Future<CreditWallet>? _wallet;

  @override
  void initState() {
    super.initState();
    _catalog = widget.service.loadCatalog();
    _wallet = widget.creditService.loadWallet(widget.user.id);
    widget.creditService.addListener(_refreshWallet);
  }

  @override
  void dispose() {
    widget.creditService.removeListener(_refreshWallet);
    super.dispose();
  }

  void _refreshWallet() {
    if (!mounted) return;
    setState(() {
      _wallet = widget.creditService.loadWallet(widget.user.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AppResponsiveContent(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
          children: [
            Text(
              'Olá, ${widget.user.name}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Agenda e confrontos da fonte externa, com cadastros '
              'manuais identificados.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.large),
            FutureBuilder<CreditWallet>(
              future: _wallet,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final error = snapshot.error;
                  final message = error is CreditException
                      ? error.message
                      : 'Não foi possível carregar a carteira local.';
                  return Text(message);
                }
                return CreditsSummaryCard(credits: snapshot.data!.balance);
              },
            ),
            const SizedBox(height: AppSpacing.large),
            FutureBuilder<MmaCatalog>(
              future: _catalog,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  final message = snapshot.error is MmaServiceException
                      ? (snapshot.error! as MmaServiceException).message
                      : 'Não foi possível carregar os dados locais.';
                  return Center(
                    child: Text(message, textAlign: TextAlign.center),
                  );
                }
                return _content(snapshot.data!);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(MmaCatalog catalog) {
    final visibleEvents = _preferManualEvents(catalog);
    final upcomingEvents = visibleEvents
        .where(
          (event) =>
              event.startsAt?.isAfter(DateTime.now()) == true &&
              (event.status == MmaStatus.scheduled ||
                  event.status == MmaStatus.unknown),
        )
        .take(3)
        .toList(growable: false);
    final upcomingFights = _preferManualFights(catalog)
        .where(
          (fight) =>
              fight.startsAt?.isAfter(DateTime.now()) == true &&
              fight.status == MmaStatus.scheduled &&
              (fight.resultStatus == null ||
                  fight.resultStatus == FightResultStatus.scheduled),
        )
        .take(3)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Destaques de eventos',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        if (upcomingEvents.isEmpty)
          Text(
            catalog.apiMessage ??
                'Nenhum próximo evento está disponível na fonte no momento.',
          )
        else
          ...upcomingEvents.map(
            (event) => EventCard(
              title: event.name,
              subtitle:
                  '${event.organization} · ${event.source.label}'
                  '${event.venue == null ? '' : ' · ${event.venue}'}',
              date: displayMmaDate(event.startsAt),
              status: appStatusForMma(event.status),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EventFightCardScreen(
                    event: event,
                    catalog: catalog,
                    service: widget.service,
                    bettingService: widget.bettingService,
                    fightResultService: widget.fightResultService,
                    creditService: widget.creditService,
                    user: widget.user,
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.large),
        Text(
          'Próximos confrontos',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        if (upcomingFights.isEmpty)
          const Text('Não há confrontos futuros disponíveis pela fonte.')
        else
          ...upcomingFights.map((fight) => _fightCard(fight, catalog)),
        if (catalog.conflicts.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.large),
          Text(
            '${catalog.conflicts.length} divergência(s) entre dados da API '
            'e cadastros manuais; o registro manual prevalece na exibição.',
          ),
        ],
        if (catalog.apiMessage != null) ...[
          const SizedBox(height: AppSpacing.medium),
          Text(catalog.apiMessage!),
        ],
      ],
    );
  }

  Widget _fightCard(MmaFight fight, MmaCatalog catalog) {
    final fighterA = _fighterFor(
      fight.fighterAId,
      fight.canonicalFighterAId,
      fight.fighterAExternalId,
      fight.fighterAName,
      catalog,
    );
    final fighterB = _fighterFor(
      fight.fighterBId,
      fight.canonicalFighterBId,
      fight.fighterBExternalId,
      fight.fighterBName,
      catalog,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.small),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: fight.id == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FightDetailsScreen(
                    fightId: fight.id!,
                    service: widget.service,
                    bettingService: widget.bettingService,
                    fightResultService: widget.fightResultService,
                    creditService: widget.creditService,
                    user: widget.user,
                    catalog: catalog,
                  ),
                ),
              ),
        child: MatchupCard(
          firstFighter: fight.fighterAName,
          secondFighter: fight.fighterBName,
          firstFighterImageUrl: mmaFighterAvatarUrl(
            name: fight.fighterAName,
            externalId: fighterA?.externalId,
            avatarUrl: fighterA?.avatarUrl,
          ),
          secondFighterImageUrl: mmaFighterAvatarUrl(
            name: fight.fighterBName,
            externalId: fighterB?.externalId,
            avatarUrl: fighterB?.avatarUrl,
          ),
          firstFighterRecord: fighterA?.record,
          secondFighterRecord: fighterB?.record,
          division: fight.weightClass ?? 'Categoria não informada',
          status: appStatusForFight(fight),
        ),
      ),
    );
  }

  MmaFighter? _fighterFor(
    int? id,
    int? canonicalId,
    String? externalId,
    String name,
    MmaCatalog catalog,
  ) {
    for (final fighter in catalog.fighters) {
      if (id != null && fighter.id == id) return fighter;
      if (canonicalId != null && fighter.id == canonicalId) return fighter;
      if (externalId != null && fighter.externalId == externalId) {
        return fighter;
      }
    }
    for (final fighter in catalog.fighters) {
      if (fighter.name.toLowerCase() == name.toLowerCase()) return fighter;
    }
    return null;
  }

  List<MmaEvent> _preferManualEvents(MmaCatalog catalog) {
    final manualIds = catalog.events
        .where(
          (event) =>
              event.source == MmaDataSource.manual && event.externalId != null,
        )
        .map((event) => event.externalId)
        .toSet();
    return catalog.events
        .where(
          (event) =>
              !(event.source == MmaDataSource.espn &&
                  manualIds.contains(event.externalId)),
        )
        .toList(growable: false);
  }

  List<MmaFight> _preferManualFights(MmaCatalog catalog) {
    final manualIds = catalog.fights
        .where(
          (fight) =>
              fight.source == MmaDataSource.manual && fight.externalId != null,
        )
        .map((fight) => fight.externalId)
        .toSet();
    return catalog.fights
        .where(
          (fight) =>
              !(fight.source == MmaDataSource.espn &&
                  manualIds.contains(fight.externalId)),
        )
        .toList(growable: false);
  }
}

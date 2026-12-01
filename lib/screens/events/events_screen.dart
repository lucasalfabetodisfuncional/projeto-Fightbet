import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/mma_catalog.dart';
import '../../models/mma_data_conflict.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../../models/user_role.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../widgets/cards/event_card.dart';
import '../../widgets/cards/matchup_card.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../../widgets/mma/mma_presentation.dart';
import '../fight_details/fight_details_screen.dart';
import 'manual_mma_editor_dialog.dart';

/// Lista eventos e lutas, destacando divergências e ações administrativas.
class EventsScreen extends StatefulWidget {
  const EventsScreen({
    required this.service,
    required this.bettingService,
    required this.creditService,
    required this.user,
    this.fightResultService,
    super.key,
  });

  final MmaService service;
  final BettingService bettingService;
  final CreditService creditService;
  final AppUser user;
  final FightResultService? fightResultService;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  late Future<MmaCatalog> _catalog;
  MmaStatus? _statusFilter;
  int? _expandedEventId;

  @override
  void initState() {
    super.initState();
    _catalog = widget.service.loadCatalog();
  }

  Future<void> _refresh() async {
    final catalog = widget.service.loadCatalog();
    setState(() => _catalog = catalog);
    try {
      await catalog;
    } on MmaServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _edit(
    MmaCatalog catalog, {
    required MmaEditorKind kind,
    MmaEvent? event,
    MmaFighter? fighter,
    MmaFight? fight,
  }) async {
    if (kind == MmaEditorKind.fight &&
        (catalog.events.isEmpty || catalog.fighters.length < 2)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cadastre ou sincronize um evento e dois lutadores antes.',
          ),
        ),
      );
      return;
    }
    final saved = await ManualMmaEditorDialog.open(
      context,
      kind: kind,
      service: widget.service,
      catalog: catalog,
      event: event,
      fighter: fighter,
      fight: fight,
    );
    if (saved && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: AppResponsiveContent(
          child: FutureBuilder<MmaCatalog>(
            future: _catalog,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _loadError(snapshot.error);
              }

              final catalog = snapshot.data!;
              final manualEventIds = catalog.events
                  .where(
                    (event) =>
                        event.source == MmaDataSource.manual &&
                        event.externalId != null,
                  )
                  .map((event) => event.externalId)
                  .toSet();
              final visibleEvents = catalog.events
                  .where((event) {
                    final shadowedByManual =
                        event.source == MmaDataSource.espn &&
                        manualEventIds.contains(event.externalId);
                    return !shadowedByManual &&
                        (_statusFilter == null ||
                            event.status == _statusFilter);
                  })
                  .toList(growable: false);
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.large,
                  ),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Eventos e confrontos',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Atualizar dados',
                          onPressed: () {
                            setState(
                              () => _catalog = widget.service.loadCatalog(),
                            );
                          },
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.small),
                    Text(
                      '${catalog.apiMessage ?? 'Fonte externa: ESPN.'} '
                      'Dados disponíveis para contas autenticadas. '
                      'Cadastros manuais ficam identificados separadamente.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    _filterDropdown(),
                    const SizedBox(height: AppSpacing.medium),
                    _pendingEventsSection(catalog),
                    if (widget.user.role == UserRole.admin) ...[
                      const SizedBox(height: AppSpacing.medium),
                      _adminActions(catalog),
                      const SizedBox(height: AppSpacing.medium),
                      _manualFighterList(catalog),
                    ],
                    if (catalog.conflicts.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.medium),
                      _conflictSummary(catalog),
                    ],
                    const SizedBox(height: AppSpacing.medium),
                    if (visibleEvents.isEmpty)
                      _emptyState(catalog)
                    else
                      ...visibleEvents.map(
                        (event) => _eventSection(event, catalog),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _filterDropdown() {
    return DropdownButtonFormField<MmaStatus?>(
      initialValue: _statusFilter,
      decoration: const InputDecoration(labelText: 'Filtrar por situação'),
      items: [
        const DropdownMenuItem<MmaStatus?>(
          value: null,
          child: Text('Todas as situações'),
        ),
        ...MmaStatus.values.map(
          (status) => DropdownMenuItem<MmaStatus?>(
            value: status,
            child: Text(status.label),
          ),
        ),
      ],
      onChanged: (value) => setState(() => _statusFilter = value),
    );
  }

  Widget _adminActions(MmaCatalog catalog) {
    return Wrap(
      spacing: AppSpacing.small,
      runSpacing: AppSpacing.small,
      children: [
        OutlinedButton.icon(
          onPressed: () => _edit(catalog, kind: MmaEditorKind.event),
          icon: const Icon(Icons.add),
          label: const Text('Evento'),
        ),
        OutlinedButton.icon(
          onPressed: () => _edit(catalog, kind: MmaEditorKind.fighter),
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Lutador'),
        ),
        OutlinedButton.icon(
          onPressed: () => _edit(catalog, kind: MmaEditorKind.fight),
          icon: const Icon(Icons.sports_mma),
          label: const Text('Confronto'),
        ),
      ],
    );
  }

  Widget _manualFighterList(MmaCatalog catalog) {
    final fighters = catalog.fighters
        .where((fighter) => fighter.source == MmaDataSource.manual)
        .toList(growable: false);
    if (fighters.isEmpty) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lutadores cadastrados manualmente',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final fighter in fighters)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(fighter.name),
                subtitle: Text(
                  fighter.weightClass ?? 'Categoria não informada',
                ),
                trailing: IconButton(
                  tooltip: 'Editar lutador',
                  onPressed: () => _edit(
                    catalog,
                    kind: MmaEditorKind.fighter,
                    fighter: fighter,
                  ),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _eventSection(MmaEvent event, MmaCatalog catalog) {
    final eventId = event.id;
    final expanded = eventId != null && _expandedEventId == eventId;
    final groupedEventIds = catalog.events
        .where(
          (candidate) =>
              candidate.id != null &&
              (candidate.id == eventId ||
                  (event.externalId != null &&
                      candidate.externalId == event.externalId)),
        )
        .map((candidate) => candidate.id!)
        .toSet();
    final eventFights = catalog.fights.where(
      (fight) => groupedEventIds.contains(fight.eventId),
    );
    final manualFightIds = eventFights
        .where(
          (fight) =>
              fight.source == MmaDataSource.manual && fight.externalId != null,
        )
        .map((fight) => fight.externalId)
        .toSet();
    final visibleFights = eventFights
        .where(
          (fight) =>
              !(fight.source == MmaDataSource.espn &&
                  manualFightIds.contains(fight.externalId)),
        )
        .toList(growable: false);
    final eventConflicts = catalog.conflicts
        .where(
          (conflict) =>
              conflict.entity == 'Evento' &&
              conflict.externalId == event.externalId,
        )
        .toList(growable: false);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.medium),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: EventCard(
                  title: event.name,
                  subtitle:
                      '${event.organization} · ${event.source.label}'
                      '${event.venue == null ? '' : ' · ${event.venue}'}',
                  date: displayMmaDate(event.startsAt),
                  status: appStatusForMma(event.status),
                  onTap: eventId == null
                      ? null
                      : () => setState(
                          () => _expandedEventId = expanded ? null : eventId,
                        ),
                ),
              ),
              if (event.source == MmaDataSource.manual &&
                  widget.user.role == UserRole.admin)
                IconButton(
                  tooltip: 'Editar evento manual',
                  onPressed: () =>
                      _edit(catalog, kind: MmaEditorKind.event, event: event),
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          if (eventConflicts.isNotEmpty) _eventConflict(eventConflicts),
          if (expanded) ...[
            const SizedBox(height: AppSpacing.small),
            ...visibleFights.map((fight) => _fightRow(fight, catalog)),
            if (visibleFights.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.medium),
                child: Text('Confrontos não informados pela fonte.'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _fightRow(MmaFight fight, MmaCatalog catalog) {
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
      child: Row(
        children: [
          Expanded(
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
          ),
          if (fight.source == MmaDataSource.manual &&
              widget.user.role == UserRole.admin)
            IconButton(
              tooltip: 'Editar confronto manual',
              onPressed: () =>
                  _edit(catalog, kind: MmaEditorKind.fight, fight: fight),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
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

  Widget _eventConflict(List<MmaDataConflict> conflicts) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Divergência entre API e cadastro manual. '
              'O registro manual é mantido como referência local.',
            ),
            for (final conflict in conflicts)
              Text('Campos divergentes: ${conflict.fields.join(', ')}'),
          ],
        ),
      ),
    );
  }

  Widget _conflictSummary(MmaCatalog catalog) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${catalog.conflicts.length} divergência(s) entre registros '
              'manuais e API. O cadastro manual prevalece localmente; '
              'os dados da API permanecem armazenados separadamente.',
            ),
            for (final conflict in catalog.conflicts)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${conflict.entity}: ${conflict.manualName}'),
                subtitle: Text(
                  'API: ${conflict.apiName}\n'
                  'Campos: ${conflict.fields.join(', ')}',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(MmaCatalog catalog) {
    final message = catalog.apiMessage == null
        ? 'Nenhum evento foi retornado pela fonte no momento.'
        : '${catalog.apiMessage}\nNão há eventos armazenados localmente.';
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Text(message, textAlign: TextAlign.center),
    );
  }

  Widget _loadError(Object? error) {
    final message = error is MmaServiceException
        ? error.message
        : 'Não foi possível carregar eventos do armazenamento local.';
    return Center(child: Text(message, textAlign: TextAlign.center));
  }

  Widget _pendingEventsSection(MmaCatalog catalog) {
    final pendingEvents =
        catalog.events
            .where(
              (event) =>
                  event.startsAt?.isAfter(DateTime.now()) == true &&
                  (event.status == MmaStatus.scheduled ||
                      event.status == MmaStatus.unknown),
            )
            .toList(growable: false)
          ..sort((a, b) => a.startsAt!.compareTo(b.startsAt!));
    final highlighted = pendingEvents.take(3).toList(growable: false);
    if (highlighted.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.event_available_outlined),
                const SizedBox(width: AppSpacing.small),
                Text(
                  'Destaques pendentes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.small),
            for (final event in highlighted)
              EventCard(
                title: event.name,
                subtitle:
                    '${event.organization} · ${event.source.label}'
                    '${event.venue == null ? '' : ' · ${event.venue}'}',
                date: displayMmaDate(event.startsAt),
                status: appStatusForMma(event.status),
              ),
          ],
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/mma_catalog.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../../widgets/mma/mma_presentation.dart';
import '../fight_details/fight_details_screen.dart';

class EventFightCardScreen extends StatelessWidget {
  const EventFightCardScreen({
    required this.event,
    required this.catalog,
    required this.service,
    required this.bettingService,
    required this.creditService,
    required this.user,
    this.fightResultService,
    super.key,
  });

  final MmaEvent event;
  final MmaCatalog catalog;
  final MmaService service;
  final BettingService bettingService;
  final CreditService creditService;
  final AppUser user;
  final FightResultService? fightResultService;

  @override
  Widget build(BuildContext context) {
    final fights = _fightsForEvent();

    return Scaffold(
      appBar: AppBar(title: const Text('Fight Card')),
      body: SafeArea(
        child: AppResponsiveContent(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
            children: [
              _eventHeader(context),
              const SizedBox(height: AppSpacing.large),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Card completo',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.medium,
                      vertical: AppSpacing.xSmall,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${fights.length} luta${fights.length == 1 ? '' : 's'}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.medium),
              if (fights.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.large),
                    child: Text('Nenhuma luta foi informada para este evento.'),
                  ),
                )
              else
                for (var index = 0; index < fights.length; index++) ...[
                  _fightCard(context, fights[index], index),
                  if (index != fights.length - 1)
                    const SizedBox(height: AppSpacing.medium),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _eventHeader(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primary, scheme.primaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            event.organization,
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.xSmall),
          Text(event.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.medium),
          Text(displayMmaDate(event.startsAt)),
          if (event.venue != null) ...[
            const SizedBox(height: AppSpacing.xSmall),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 18),
                const SizedBox(width: AppSpacing.xSmall),
                Expanded(child: Text(event.venue!)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _fightCard(BuildContext context, MmaFight fight, int index) {
    final fighterA = _fighterFor(
      fight.fighterAId,
      fight.canonicalFighterAId,
      fight.fighterAExternalId,
      fight.fighterAName,
    );
    final fighterB = _fighterFor(
      fight.fighterBId,
      fight.canonicalFighterBId,
      fight.fighterBExternalId,
      fight.fighterBName,
    );
    final cardLabel = index == 0 ? 'Main Event' : 'Fight ${index + 1}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: fight.id == null
            ? null
            : () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FightDetailsScreen(
                      fightId: fight.id!,
                      service: service,
                      bettingService: bettingService,
                      fightResultService: fightResultService,
                      creditService: creditService,
                      user: user,
                      catalog: catalog,
                    ),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.small,
                      vertical: AppSpacing.xSmall,
                    ),
                    decoration: BoxDecoration(
                      color: index == 0
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      cardLabel,
                      style: TextStyle(
                        color: index == 0
                            ? Theme.of(context).colorScheme.onError
                            : Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    fight.weightClass ?? 'Peso não informado',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.medium),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _fighter(
                      context,
                      fight.fighterAName,
                      fighterA,
                      mmaFighterAvatarUrl(
                        name: fight.fighterAName,
                        externalId: fighterA?.externalId,
                        avatarUrl: fighterA?.avatarUrl,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.small,
                      vertical: 42,
                    ),
                    child: Text(
                      'VS',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                  ),
                  Expanded(
                    child: _fighter(
                      context,
                      fight.fighterBName,
                      fighterB,
                      mmaFighterAvatarUrl(
                        name: fight.fighterBName,
                        externalId: fighterB?.externalId,
                        avatarUrl: fighterB?.avatarUrl,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.small),
              Text(
                '${fight.rounds ?? 3} rounds · ${fight.status.label}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fighter(
    BuildContext context,
    String name,
    MmaFighter? fighter,
    String imageUrl,
  ) {
    return Column(
      children: [
        CircleAvatar(
          radius: 44,
          child: ClipOval(
            child: imageUrl.isEmpty
                ? const Icon(Icons.person, size: 54)
                : Image.network(
                    imageUrl,
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const Icon(Icons.person, size: 54),
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.small),
        Text(
          name,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xSmall),
        Text(
          fighter == null
              ? 'Cartel não informado'
              : 'Cartel: ${fighter.record}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  List<MmaFight> _fightsForEvent() {
    final groupedEventIds = catalog.events
        .where(
          (candidate) =>
              candidate.id != null &&
              (candidate.id == event.id ||
                  (event.externalId != null &&
                      candidate.externalId == event.externalId)),
        )
        .map((candidate) => candidate.id!)
        .toSet();

    final eventFights = catalog.fights
        .where((fight) {
          if (fight.eventId != null &&
              groupedEventIds.contains(fight.eventId)) {
            return true;
          }
          return event.externalId != null &&
              fight.eventExternalId == event.externalId;
        })
        .toList(growable: false);

    final manualIds = eventFights
        .where(
          (fight) =>
              fight.source == MmaDataSource.manual && fight.externalId != null,
        )
        .map((fight) => fight.externalId)
        .toSet();

    return eventFights
        .where(
          (fight) =>
              !(fight.source == MmaDataSource.espn &&
                  manualIds.contains(fight.externalId)),
        )
        .toList(growable: false);
  }

  MmaFighter? _fighterFor(
    int? id,
    int? canonicalId,
    String? externalId,
    String name,
  ) {
    for (final fighter in catalog.fighters) {
      if (id != null && fighter.id == id) return fighter;
      if (canonicalId != null && fighter.id == canonicalId) return fighter;
      if (externalId != null && fighter.externalId == externalId) {
        return fighter;
      }
    }
    for (final fighter in catalog.fighters) {
      if (fighter.name.toLowerCase().trim() == name.toLowerCase().trim()) {
        return fighter;
      }
    }
    return null;
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/mma_catalog.dart';
import '../../models/mma_data_source.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../../models/user_role.dart';
import '../../services/api/mma_service.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../../widgets/mma/mma_presentation.dart';
import '../events/manual_mma_editor_dialog.dart';

/// Mostra os dados disponíveis do lutador e seus confrontos cadastrados.
class FighterProfileScreen extends StatefulWidget {
  const FighterProfileScreen({
    required this.fighterId,
    required this.service,
    required this.user,
    super.key,
  });

  final int fighterId;
  final MmaService service;
  final AppUser? user;

  @override
  State<FighterProfileScreen> createState() => _FighterProfileScreenState();
}

class _FighterProfileScreenState extends State<FighterProfileScreen> {
  late Future<_FighterDetails> _details;

  @override
  void initState() {
    super.initState();
    _details = _loadDetails();
  }

  Future<_FighterDetails> _loadDetails() async {
    final fighter = await widget.service.fighterById(widget.fighterId);
    if (fighter == null) {
      return const _FighterDetails(fighter: null, fights: []);
    }
    final fights = await widget.service.fightsForFighter(fighter.id!);
    return _FighterDetails(fighter: fighter, fights: fights);
  }

  Future<void> _edit(MmaFighter fighter) async {
    final saved = await ManualMmaEditorDialog.open(
      context,
      kind: MmaEditorKind.fighter,
      service: widget.service,
      catalog: const MmaCatalog.empty(),
      fighter: fighter,
    );
    if (saved && mounted) setState(() => _details = _loadDetails());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil do lutador'),
        actions: [
          if (widget.user?.role == UserRole.admin)
            FutureBuilder<_FighterDetails>(
              future: _details,
              builder: (context, snapshot) {
                final fighter = snapshot.data?.fighter;
                if (fighter == null || fighter.source != MmaDataSource.manual) {
                  return const SizedBox.shrink();
                }
                return IconButton(
                  tooltip: 'Editar lutador manual',
                  onPressed: () => _edit(fighter),
                  icon: const Icon(Icons.edit_outlined),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: AppResponsiveContent(
          child: FutureBuilder<_FighterDetails>(
            future: _details,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return const Center(
                  child: Text('Não foi possível carregar o perfil local.'),
                );
              }
              final fighter = snapshot.data!.fighter;
              if (fighter == null) {
                return const Center(child: Text('Lutador não encontrado.'));
              }
              return _content(
                fighter,
                snapshot.data!.fights
                    .where((fight) => fight.status == MmaStatus.completed)
                    .toList(growable: false),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _content(MmaFighter fighter, List<MmaFight> fights) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
      children: [
        if (fighter.avatarUrl != null)
          Center(
            child: CircleAvatar(
              radius: 48,
              child: ClipOval(
                child: Image.network(
                  fighter.avatarUrl!,
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.person, size: 56),
                ),
              ),
            ),
          )
        else
          const Center(child: Icon(Icons.person, size: 72)),
        const SizedBox(height: AppSpacing.medium),
        Text(fighter.name, style: Theme.of(context).textTheme.headlineSmall),
        Text('Origem: ${fighter.source.label}'),
        const SizedBox(height: AppSpacing.medium),
        _detail('Nacionalidade', fighter.nationality),
        _detail('Categoria de peso', fighter.weightClass),
        _detail('Idade', fighter.age),
        _detail('Altura', _centimeters(fighter.heightCm)),
        _detail('Envergadura', _centimeters(fighter.reachCm)),
        _detail('Cartel (V-D-E)', fighter.record),
        _detail('Vitórias por KO/TKO', fighter.koTkoWins),
        _detail('Vitórias por finalização', fighter.submissionWins),
        const SizedBox(height: AppSpacing.large),
        Text(
          'Histórico de lutas',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.small),
        if (fights.isEmpty)
          const Text('Histórico não informado pela fonte.')
        else
          ...fights.map((fight) => _historyEntry(fight, fighter)),
      ],
    );
  }

  Widget _historyEntry(MmaFight fight, MmaFighter fighter) {
    final isFighterA =
        fight.fighterAId == fighter.id ||
        (fighter.externalId != null &&
            fight.fighterAExternalId == fighter.externalId);
    final isWinner =
        fight.winnerId == fighter.id ||
        (fighter.externalId != null &&
            fight.winnerExternalId == fighter.externalId);
    final outcome = fight.winnerId == null
        ? 'Resultado não informado'
        : isWinner
        ? 'Vitória'
        : 'Derrota';
    final opponent = isFighterA ? fight.fighterBName : fight.fighterAName;
    return Card(
      child: ListTile(
        title: Text('vs. $opponent'),
        subtitle: Text(
          '$outcome · ${displayMmaDate(fight.startsAt)} · ${fight.source.label}',
        ),
        trailing: Text(unavailableMmaValue(fight.resultMethod)),
      ),
    );
  }

  Widget _detail(String label, Object? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xSmall),
      child: Text('$label: ${unavailableMmaValue(value)}'),
    );
  }

  String? _centimeters(double? value) {
    return value == null ? null : '${value.toStringAsFixed(1)} cm';
  }
}

class _FighterDetails {
  const _FighterDetails({required this.fighter, required this.fights});

  final MmaFighter? fighter;
  final List<MmaFight> fights;
}

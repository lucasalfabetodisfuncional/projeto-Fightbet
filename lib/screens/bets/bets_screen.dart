import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/bet_record.dart';
import '../../models/credit_wallet.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_exception.dart';
import '../../services/betting/credit_service.dart';
import '../../widgets/cards/credits_summary_card.dart';
import '../../widgets/indicators/app_status_badge.dart';
import '../../widgets/indicators/odds_badge.dart';
import '../../widgets/layout/app_responsive_content.dart';

/// Exibe o histórico da conta, com filtros e saldo atualizado.
class BetsScreen extends StatefulWidget {
  const BetsScreen({
    required this.user,
    required this.bettingService,
    required this.creditService,
    super.key,
  });

  final AppUser user;
  final BettingService bettingService;
  final CreditService creditService;

  @override
  State<BetsScreen> createState() => _BetsScreenState();
}

class _BetsScreenState extends State<BetsScreen> {
  BetStatus? _filter;
  late Future<List<BetRecord>> _bets;
  late Future<CreditWallet> _wallet;

  @override
  void initState() {
    super.initState();
    _bets = widget.bettingService.betsForUser(widget.user.id);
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

  Future<void> _refreshBets() async {
    final request = widget.bettingService.betsForUser(
      widget.user.id,
      status: _filter,
    );
    setState(() {
      _bets = request;
      _wallet = widget.creditService.loadWallet(widget.user.id);
    });
    await request;
  }

  void _selectFilter(BetStatus? status) {
    setState(() {
      _filter = status;
      _bets = widget.bettingService.betsForUser(widget.user.id, status: status);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AppResponsiveContent(
        child: FutureBuilder<List<BetRecord>>(
          future: _bets,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final message = error is BettingException
                  ? error.message
                  : 'Não foi possível carregar o histórico local.';
              return Center(child: Text(message, textAlign: TextAlign.center));
            }
            return RefreshIndicator(
              onRefresh: _refreshBets,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
                children: [
                  Text(
                    'Seus palpites',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  FutureBuilder<CreditWallet>(
                    future: _wallet,
                    builder: (context, walletSnapshot) {
                      if (walletSnapshot.connectionState !=
                          ConnectionState.done) {
                        return const LinearProgressIndicator();
                      }
                      if (walletSnapshot.hasError) {
                        final error = walletSnapshot.error;
                        final message = error is CreditException
                            ? error.message
                            : 'Não foi possível carregar o saldo local.';
                        return Text(message);
                      }
                      return CreditsSummaryCard(
                        credits: walletSnapshot.data!.balance,
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Wrap(
                    spacing: AppSpacing.small,
                    runSpacing: AppSpacing.small,
                    children: [
                      _filterChip(label: 'Todos', status: null),
                      for (final status in BetStatus.values)
                        _filterChip(label: status.label, status: status),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  if (snapshot.data!.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.large),
                      child: Text('Nenhum palpite encontrado neste filtro.'),
                    )
                  else
                    ...snapshot.data!.map(_betCard),
                  const SizedBox(height: AppSpacing.medium),
                  _demoOddsScenario(),
                  const SizedBox(height: AppSpacing.medium),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _filterChip({required String label, required BetStatus? status}) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == status,
      onSelected: (_) => _selectFilter(status),
    );
  }

  Widget _betCard(BetRecord bet) {
    final appStatus = switch (bet.status) {
      BetStatus.pending => AppStatus.pending,
      BetStatus.winner => AppStatus.winner,
      BetStatus.loser => AppStatus.loser,
      BetStatus.cancelled => AppStatus.cancelled,
    };
    final createdAt = bet.createdAt.toLocal().toString();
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
                    bet.fightLabel,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                AppStatusBadge(status: appStatus),
              ],
            ),
            const SizedBox(height: AppSpacing.small),
            Text('${bet.marketTitle} · ${bet.optionLabel}'),
            const SizedBox(height: AppSpacing.small),
            Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${bet.stakeCredits} créditos usados'),
                OddsBadge(value: bet.odds.toStringAsFixed(2)),
              ],
            ),
            const SizedBox(height: AppSpacing.small),
            switch (bet.status) {
              BetStatus.pending => Text(
                'Retorno estimado: '
                '${bet.estimatedReturn.toStringAsFixed(2)} créditos',
              ),
              BetStatus.winner => Text(
                'Retorno creditado: ${bet.settledCredits ?? 0} créditos '
                'simulados.',
              ),
              BetStatus.loser => const Text(
                'Palpite perdedor: nenhum retorno foi creditado.',
              ),
              BetStatus.cancelled => Text(
                'Créditos devolvidos: '
                '${bet.settledCredits ?? bet.stakeCredits} créditos '
                'simulados.',
              ),
            },
            if (bet.settledAt != null)
              Text(
                'Liquidado em '
                '${bet.settledAt!.toLocal().toString().substring(0, 16)}',
              ),
            Text('Registrado em ${createdAt.substring(0, 16)}'),
          ],
        ),
      ),
    );
  }

  Widget _demoOddsScenario() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics_outlined),
                const SizedBox(width: AppSpacing.small),
                Expanded(
                  child: Text(
                    'Cenário de odds fictícias',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.small),
            const Text('Exemplo visual — valores simulados para apresentação.'),
            const SizedBox(height: AppSpacing.medium),
            Text(
              'Luta principal em destaque',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Alex Pereira vs Magomed Ankalaev',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            const Wrap(
              spacing: AppSpacing.small,
              runSpacing: AppSpacing.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OddsBadge(value: '1.85'),
                Text('Pereira'),
                OddsBadge(value: '2.05'),
                Text('Ankalaev'),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            const Text('Método fictício: Pereira por nocaute no 2º round'),
            const SizedBox(height: AppSpacing.xSmall),
            const Text(
              'Retorno ilustrativo: 185 créditos para cada 100 usados',
            ),
          ],
        ),
      ),
    );
  }
}

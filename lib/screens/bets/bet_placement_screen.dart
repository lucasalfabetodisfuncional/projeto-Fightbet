import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/constants/betting_settings.dart';
import '../../models/app_user.dart';
import '../../models/bet_market.dart';
import '../../models/credit_wallet.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_status.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_exception.dart';
import '../../services/betting/credit_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/cards/credits_summary_card.dart';
import '../../widgets/inputs/app_text_field.dart';
import 'bet_confirmation_screen.dart';

/// Reúne o valor do palpite e atualiza o retorno estimado antes da confirmação.
class BetPlacementScreen extends StatefulWidget {
  const BetPlacementScreen({
    required this.user,
    required this.fight,
    required this.market,
    required this.option,
    required this.bettingService,
    required this.creditService,
    super.key,
  });

  final AppUser user;
  final MmaFight fight;
  final BetMarket market;
  final BetMarketOption option;
  final BettingService bettingService;
  final CreditService creditService;

  @override
  State<BetPlacementScreen> createState() => _BetPlacementScreenState();
}

class _BetPlacementScreenState extends State<BetPlacementScreen> {
  final _stakeController = TextEditingController(
    text: '${BettingSettings.minimumStakeCredits}',
  );
  late Future<CreditWallet> _wallet;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _wallet = widget.creditService.loadWallet(widget.user.id);
    widget.creditService.addListener(_reloadWallet);
  }

  @override
  void dispose() {
    widget.creditService.removeListener(_reloadWallet);
    _stakeController.dispose();
    super.dispose();
  }

  void _reloadWallet() {
    if (!mounted) return;
    setState(() {
      _wallet = widget.creditService.loadWallet(widget.user.id);
    });
  }

  int? get _stake => int.tryParse(_stakeController.text.trim());

  double? get _estimatedReturn {
    final stake = _stake;
    final odds = widget.option.odds;
    if (stake == null || stake <= 0 || odds == null) return null;
    return (stake * odds * 100).round() / 100;
  }

  bool get _fightIsAcceptingBets {
    final startsAt = widget.fight.startsAt;
    return widget.market.status == BetMarketStatus.open &&
        widget.option.isActive &&
        widget.fight.status == MmaStatus.scheduled &&
        startsAt != null &&
        startsAt.isAfter(DateTime.now()) &&
        widget.option.odds != null;
  }

  Future<void> _continue(CreditWallet wallet) async {
    final stake = _stake;
    if (stake == null) {
      setState(() => _errorMessage = 'Informe um valor inteiro de créditos.');
      return;
    }

    try {
      widget.creditService.validateBetStake(stake);
    } on CreditException catch (error) {
      setState(() => _errorMessage = error.message);
      return;
    }
    if (stake > wallet.balance) {
      setState(() {
        _errorMessage =
            'Saldo insuficiente. Disponível: ${wallet.balance} créditos '
            'simulados.';
      });
      return;
    }
    if (!_fightIsAcceptingBets) {
      setState(() {
        _errorMessage =
            'Este mercado não está disponível. Confira se a luta ainda não '
            'começou e se o mercado continua aberto.';
      });
      return;
    }

    setState(() => _errorMessage = null);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BetConfirmationScreen(
          user: widget.user,
          fight: widget.fight,
          market: widget.market,
          option: widget.option,
          stakeCredits: stake,
          bettingService: widget.bettingService,
          creditService: widget.creditService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Realizar palpite')),
      body: SafeArea(
        child: FutureBuilder<CreditWallet>(
          future: _wallet,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final message = error is CreditException
                  ? error.message
                  : 'Não foi possível carregar o saldo local.';
              return Center(child: Text(message, textAlign: TextAlign.center));
            }
            final wallet = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.large),
              children: [
                CreditsSummaryCard(credits: wallet.balance),
                const SizedBox(height: AppSpacing.medium),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.medium),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.fight.fighterAName} x '
                          '${widget.fight.fighterBName}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.small),
                        Text(widget.market.title),
                        const SizedBox(height: AppSpacing.small),
                        Text('Opção: ${widget.option.label}'),
                        const SizedBox(height: AppSpacing.small),
                        Text(
                          'Odd demonstrativa: '
                          '${widget.option.odds!.toStringAsFixed(2)}',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.medium),
                AppTextField(
                  label: 'Créditos simulados',
                  hint:
                      '${BettingSettings.minimumStakeCredits} a '
                      '${BettingSettings.maximumStakeCredits}',
                  controller: _stakeController,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() => _errorMessage = null),
                ),
                const SizedBox(height: AppSpacing.medium),
                Text(
                  'Retorno estimado: '
                  '${_estimatedReturn?.toStringAsFixed(2) ?? '—'} créditos',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.small),
                Text(
                  'Estimativa calculada com a cotação atual; não é garantia '
                  'de resultado nem possui valor monetário.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.small),
                const Text(
                  'Simulação acadêmica: créditos fictícios, sem dinheiro real.',
                ),
                if (!_fightIsAcceptingBets) ...[
                  const SizedBox(height: AppSpacing.medium),
                  const Text('Este mercado está fechado ou a luta já começou.'),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.medium),
                  Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.large),
                AppPrimaryButton(
                  label: 'Revisar palpite',
                  onPressed: _fightIsAcceptingBets
                      ? () => _continue(wallet)
                      : null,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

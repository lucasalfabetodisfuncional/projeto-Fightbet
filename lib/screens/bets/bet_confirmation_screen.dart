import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/bet_market.dart';
import '../../models/bet_record.dart';
import '../../models/mma_fight.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/credit_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/buttons/app_secondary_button.dart';
import '../../widgets/indicators/odds_badge.dart';
import 'bets_screen.dart';

/// Confirma o palpite uma única vez e exibe o resultado persistido da operação.
class BetConfirmationScreen extends StatefulWidget {
  const BetConfirmationScreen({
    required this.user,
    required this.fight,
    required this.market,
    required this.option,
    required this.stakeCredits,
    required this.bettingService,
    required this.creditService,
    super.key,
  });

  final AppUser user;
  final MmaFight fight;
  final BetMarket market;
  final BetMarketOption option;
  final int stakeCredits;
  final BettingService bettingService;
  final CreditService creditService;

  @override
  State<BetConfirmationScreen> createState() => _BetConfirmationScreenState();
}

class _BetConfirmationScreenState extends State<BetConfirmationScreen> {
  bool _confirming = false;
  String? _errorMessage;
  BetRecord? _confirmedBet;

  Future<void> _confirm() async {
    setState(() {
      _confirming = true;
      _errorMessage = null;
    });
    try {
      final bet = await widget.bettingService.placeBet(
        userId: widget.user.id,
        fightId: widget.fight.id!,
        marketId: widget.market.id,
        optionId: widget.option.id,
        stakeCredits: widget.stakeCredits,
      );
      if (mounted) setState(() => _confirmedBet = bet);
    } on BettingException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _openHistory() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Palpites')),
          body: BetsScreen(
            user: widget.user,
            bettingService: widget.bettingService,
            creditService: widget.creditService,
          ),
        ),
      ),
    );
  }

  void _returnToFightBet() {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final bet = _confirmedBet;
    final estimatedReturn =
        (widget.stakeCredits * widget.option.odds! * 100).round() / 100;
    return Scaffold(
      appBar: AppBar(
        title: Text(bet == null ? 'Confirmar palpite' : 'Palpite registrado'),
        automaticallyImplyLeading: bet == null,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.large),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.large),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.fight.fighterAName} x '
                      '${widget.fight.fighterBName}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    Text(widget.market.title),
                    Text('Opção: ${widget.option.label}'),
                    const SizedBox(height: AppSpacing.small),
                    OddsBadge(value: widget.option.odds!.toStringAsFixed(2)),
                    const SizedBox(height: AppSpacing.medium),
                    Text('Créditos simulados: ${widget.stakeCredits}'),
                    Text(
                      'Retorno estimado: '
                      '${estimatedReturn.toStringAsFixed(2)} créditos',
                    ),
                    const SizedBox(height: AppSpacing.medium),
                    const Text(
                      'Confirmação de simulação acadêmica. Não envolve '
                      'dinheiro real e os créditos não têm valor monetário.',
                    ),
                  ],
                ),
              ),
            ),
            if (bet == null && _errorMessage != null) ...[
              const SizedBox(height: AppSpacing.medium),
              Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: AppSpacing.large),
            if (bet == null)
              AppPrimaryButton(
                label: _confirming ? 'Confirmando...' : 'Confirmar palpite',
                onPressed: _confirming ? null : _confirm,
              )
            else ...[
              const Text(
                'Palpite salvo localmente com status Pendente. '
                'A liquidação ocorre após o registro do resultado por um '
                'administrador; saldo e histórico são atualizados localmente.',
              ),
              const SizedBox(height: AppSpacing.medium),
              AppPrimaryButton(
                label: 'Ver meus palpites',
                onPressed: _openHistory,
              ),
              const SizedBox(height: AppSpacing.small),
              AppSecondaryButton(
                label: 'Voltar ao FightBet',
                onPressed: _returnToFightBet,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

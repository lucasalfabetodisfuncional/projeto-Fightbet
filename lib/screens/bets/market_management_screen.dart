import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/bet_market.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_exception.dart';
import '../../services/betting/fight_result_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/indicators/app_status_badge.dart';
import '../../widgets/indicators/odds_badge.dart';
import '../../widgets/layout/app_responsive_content.dart';
import 'market_editor_screen.dart';

/// Permite ao administrador consultar, abrir, fechar ou cancelar mercados.
class MarketManagementScreen extends StatefulWidget {
  const MarketManagementScreen({
    required this.fightId,
    required this.fightLabel,
    required this.service,
    this.fightResultService,
    super.key,
  });

  final int fightId;
  final String fightLabel;
  final BettingService service;
  final FightResultService? fightResultService;

  @override
  State<MarketManagementScreen> createState() => _MarketManagementScreenState();
}

class _MarketManagementScreenState extends State<MarketManagementScreen> {
  late Future<List<BetMarket>> _markets;
  bool _savingStatus = false;

  @override
  void initState() {
    super.initState();
    _markets = widget.service.marketsForFight(widget.fightId);
  }

  Future<void> _reload() async {
    final request = widget.service.marketsForFight(widget.fightId);
    setState(() => _markets = request);
    await request;
  }

  Future<void> _openEditor([BetMarket? market]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => MarketEditorScreen(
          fightId: widget.fightId,
          service: widget.service,
          market: market,
        ),
      ),
    );
    if (saved == true && mounted) await _reload();
  }

  Future<void> _toggleMarket(BetMarket market) async {
    setState(() => _savingStatus = true);
    try {
      await widget.service.setMarketOpen(
        marketId: market.id,
        isOpen: market.status != BetMarketStatus.open,
      );
      await _reload();
    } on BettingException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _savingStatus = false);
    }
  }

  Future<void> _cancelMarket(BetMarket market) async {
    final service = widget.fightResultService;
    if (service == null || market.status == BetMarketStatus.cancelled) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar mercado?'),
        content: const Text(
          'Os palpites pendentes deste mercado serão cancelados e os '
          'créditos simulados utilizados serão devolvidos. Essa ação não '
          'pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Voltar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Confirmar cancelamento'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _savingStatus = true);
    try {
      final summary = await service.cancelMarket(market.id);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Mercado cancelado. ${summary.cancelledBets} palpite(s) '
              'cancelado(s); ${summary.refundedCredits} créditos devolvidos.',
            ),
          ),
        );
      }
    } on FightResultException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _savingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Gerenciar mercados')),
      body: SafeArea(
        child: AppResponsiveContent(
          child: FutureBuilder<List<BetMarket>>(
            future: _markets,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                final message = snapshot.error is BettingException
                    ? (snapshot.error! as BettingException).message
                    : 'Não foi possível carregar os mercados locais.';
                return Center(
                  child: Text(message, textAlign: TextAlign.center),
                );
              }
              return ListView(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
                children: [
                  Text(
                    widget.fightLabel,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.small),
                  const Text(
                    'Mercados e cotações são cadastros demonstrativos '
                    'manuais, não dados oficiais de API.',
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  AppPrimaryButton(
                    label: 'Adicionar mercado',
                    onPressed: _savingStatus ? null : () => _openEditor(),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  if (snapshot.data!.isEmpty)
                    const Text('Nenhum mercado cadastrado para esta luta.')
                  else
                    ...snapshot.data!.map(_marketCard),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _marketCard(BetMarket market) {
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
                  status: switch (market.status) {
                    BetMarketStatus.open => AppStatus.open,
                    BetMarketStatus.closed => AppStatus.locked,
                    BetMarketStatus.cancelled => AppStatus.cancelled,
                  },
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xSmall),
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
                      const Text('Odd não cadastrada')
                    else
                      OddsBadge(value: option.odds!.toStringAsFixed(2)),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.small),
            Wrap(
              spacing: AppSpacing.small,
              children: [
                if (market.status != BetMarketStatus.cancelled) ...[
                  TextButton.icon(
                    onPressed: _savingStatus ? null : () => _openEditor(market),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar'),
                  ),
                  TextButton.icon(
                    onPressed: _savingStatus
                        ? null
                        : () => _toggleMarket(market),
                    icon: Icon(
                      market.status == BetMarketStatus.open
                          ? Icons.lock_outline
                          : Icons.lock_open_outlined,
                    ),
                    label: Text(
                      market.status == BetMarketStatus.open
                          ? 'Fechar'
                          : 'Abrir',
                    ),
                  ),
                  if (widget.fightResultService != null)
                    TextButton.icon(
                      onPressed: _savingStatus
                          ? null
                          : () => _cancelMarket(market),
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text('Cancelar mercado'),
                    ),
                ] else
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.small),
                    child: Text('Cancelado; não pode ser reaberto.'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

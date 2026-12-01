import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/bet_market.dart';
import '../../models/fight_result.dart';
import '../../models/mma_fight.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_exception.dart';
import '../../services/betting/fight_result_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/layout/app_responsive_content.dart';

/// Registra o resultado e as opções vencedoras que serão usadas na liquidação.
class FightResultEditorScreen extends StatefulWidget {
  const FightResultEditorScreen({
    required this.fight,
    required this.service,
    required this.bettingService,
    super.key,
  });

  final MmaFight fight;
  final FightResultService service;
  final BettingService bettingService;

  @override
  State<FightResultEditorScreen> createState() =>
      _FightResultEditorScreenState();
}

class _FightResultEditorScreenState extends State<FightResultEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _methodController = TextEditingController();
  final _roundController = TextEditingController();
  final _durationController = TextEditingController();
  late Future<_ResultEditorData> _data;
  FightResultStatus _status = FightResultStatus.scheduled;
  int? _winnerId;
  final Map<int, int?> _winningOptions = {};
  bool _initialized = false;
  bool _saving = false;
  String? _errorMessage;
  FightSettlementSummary? _summary;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  @override
  void dispose() {
    _methodController.dispose();
    _roundController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<_ResultEditorData> _load() async {
    final values = await Future.wait<Object?>([
      widget.bettingService.marketsForFight(widget.fight.id!),
      widget.service.resultForFight(widget.fight.id!),
    ]);
    return _ResultEditorData(
      markets: values[0]! as List<BetMarket>,
      result: values[1] as FightResult?,
    );
  }

  void _initialize(FightResult? result, List<BetMarket> markets) {
    if (_initialized) return;
    _initialized = true;
    if (result != null) {
      _status = result.status;
      _winnerId = result.winnerId;
      _methodController.text = result.method ?? '';
      _roundController.text = result.round?.toString() ?? '';
      _durationController.text = result.durationSeconds?.toString() ?? '';
    }
    for (final market in markets) {
      _winningOptions[market.id] = result?.winningOptionsByMarket[market.id];
    }
  }

  Future<void> _save(
    List<BetMarket> markets,
    FightResult? currentResult,
  ) async {
    if (!_formKey.currentState!.validate()) return;
    if (currentResult?.isSettled == true) return;

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final isCompleted = _status == FightResultStatus.completed;
      final outcomes = <int, int>{
        if (isCompleted)
          for (final market in markets)
            if (_winningOptions[market.id] != null)
              market.id: _winningOptions[market.id]!,
      };
      final summary = await widget.service.recordResult(
        FightResultDraft(
          fightId: widget.fight.id!,
          status: _status,
          winnerId: isCompleted ? _winnerId : null,
          method: isCompleted ? _methodController.text.trim() : null,
          round: isCompleted
              ? int.tryParse(_roundController.text.trim())
              : null,
          durationSeconds: isCompleted
              ? int.tryParse(_durationController.text.trim())
              : null,
          winningOptionsByMarketId: outcomes,
        ),
      );
      if (mounted) setState(() => _summary = summary);
    } on FightResultException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on BettingException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Resultado e liquidação')),
      body: SafeArea(
        child: AppResponsiveContent(
          child: FutureBuilder<_ResultEditorData>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                final error = snapshot.error;
                final message = error is FightResultException
                    ? error.message
                    : error is BettingException
                    ? error.message
                    : 'Não foi possível carregar os dados do resultado.';
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.large),
                    child: Text(message, textAlign: TextAlign.center),
                  ),
                );
              }
              final data = snapshot.data!;
              _initialize(data.result, data.markets);
              return _form(data);
            },
          ),
        ),
      ),
    );
  }

  Widget _form(_ResultEditorData data) {
    final locked = data.result?.isSettled == true || _summary != null;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.large),
        children: [
          Text(
            '${widget.fight.fighterAName} x ${widget.fight.fighterBName}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.small),
          const Text(
            'Registro manual de Administrador. Mercados e palpites são '
            'acadêmicos; não há dinheiro real.',
          ),
          const SizedBox(height: AppSpacing.medium),
          DropdownButtonFormField<FightResultStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Situação da luta'),
            items: FightResultStatus.values
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(status.label),
                  ),
                )
                .toList(growable: false),
            onChanged: locked || _saving
                ? null
                : (status) {
                    if (status != null) setState(() => _status = status);
                  },
          ),
          if (_status == FightResultStatus.completed) ...[
            const SizedBox(height: AppSpacing.medium),
            DropdownButtonFormField<int>(
              initialValue: _winnerId,
              decoration: const InputDecoration(labelText: 'Vencedor'),
              items: [
                DropdownMenuItem(
                  value:
                      widget.fight.canonicalFighterAId ??
                      widget.fight.fighterAId,
                  child: Text(widget.fight.fighterAName),
                ),
                DropdownMenuItem(
                  value:
                      widget.fight.canonicalFighterBId ??
                      widget.fight.fighterBId,
                  child: Text(widget.fight.fighterBName),
                ),
              ],
              validator: (value) => value == null
                  ? 'Selecione o vencedor deste confronto.'
                  : null,
              onChanged: locked || _saving
                  ? null
                  : (value) => setState(() => _winnerId = value),
            ),
            const SizedBox(height: AppSpacing.medium),
            TextFormField(
              controller: _methodController,
              enabled: !locked && !_saving,
              decoration: const InputDecoration(
                labelText: 'Método do resultado (opcional)',
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            TextFormField(
              controller: _roundController,
              enabled: !locked && !_saving,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Round do encerramento (opcional)',
              ),
              validator: (value) => _positiveIntegerOrEmpty(
                value,
                'O round deve ser um inteiro positivo.',
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            TextFormField(
              controller: _durationController,
              enabled: !locked && !_saving,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Duração em segundos (opcional)',
              ),
              validator: (value) => _positiveIntegerOrEmpty(
                value,
                'A duração deve ser um inteiro positivo em segundos.',
              ),
            ),
            if (data.markets.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.large),
              Text(
                'Apuração dos mercados',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xSmall),
              const Text(
                'Selecione a opção vencedora de cada mercado. A liquidação '
                'compara essa apuração com cada palpite pendente.',
              ),
              for (final market in data.markets)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.medium),
                  child: DropdownButtonFormField<int?>(
                    initialValue: _winningOptions[market.id],
                    decoration: InputDecoration(labelText: market.title),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Selecione a opção vencedora'),
                      ),
                      ...market.options.map(
                        (option) => DropdownMenuItem<int?>(
                          value: option.id,
                          child: Text(option.label),
                        ),
                      ),
                    ],
                    validator: (value) =>
                        value == null && _status == FightResultStatus.completed
                        ? 'Selecione o resultado deste mercado.'
                        : null,
                    onChanged: locked || _saving
                        ? null
                        : (value) => setState(
                            () => _winningOptions[market.id] = value,
                          ),
                  ),
                ),
            ],
          ],
          if (_status == FightResultStatus.postponed ||
              _status == FightResultStatus.noResult)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.medium),
              child: Text(
                'Os palpites continuarão pendentes e os mercados ficarão '
                'fechados até uma nova apuração.',
              ),
            ),
          if (_status == FightResultStatus.cancelled)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.medium),
              child: Text(
                'Os palpites pendentes serão cancelados e os créditos '
                'simulados utilizados serão devolvidos.',
              ),
            ),
          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpacing.medium),
            Text(
              _errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (_summary != null) ...[
            const SizedBox(height: AppSpacing.medium),
            _summaryCard(_summary!),
          ] else if (data.result?.isSettled == true) ...[
            const SizedBox(height: AppSpacing.medium),
            const Text(
              'Este resultado já foi liquidado e está bloqueado para edição.',
            ),
          ],
          const SizedBox(height: AppSpacing.large),
          if (locked)
            AppPrimaryButton(
              label: 'Voltar aos detalhes da luta',
              onPressed: () => Navigator.of(context).pop(true),
            )
          else
            AppPrimaryButton(
              label: _saving ? 'Processando...' : 'Salvar resultado e liquidar',
              onPressed: _saving
                  ? null
                  : () => _save(data.markets, data.result),
            ),
        ],
      ),
    );
  }

  Widget _summaryCard(FightSettlementSummary summary) {
    final wasAlreadyProcessed = summary.wasAlreadyProcessed;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              wasAlreadyProcessed
                  ? 'Este resultado já havia sido processado.'
                  : 'Resultado salvo e liquidação concluída.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('Palpites processados: ${summary.processedBets}'),
            Text('Vencedores: ${summary.winningBets}'),
            Text('Perdedores: ${summary.losingBets}'),
            Text('Cancelados: ${summary.cancelledBets}'),
            Text('Retornos creditados: ${summary.returnedCredits} créditos'),
            Text('Devoluções: ${summary.refundedCredits} créditos'),
          ],
        ),
      ),
    );
  }

  String? _positiveIntegerOrEmpty(String? value, String error) {
    final input = value?.trim() ?? '';
    if (input.isEmpty) return null;
    final number = int.tryParse(input);
    return number == null || number <= 0 ? error : null;
  }
}

class _ResultEditorData {
  const _ResultEditorData({required this.markets, required this.result});

  final List<BetMarket> markets;
  final FightResult? result;
}

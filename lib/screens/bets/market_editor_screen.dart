import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/bet_market.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/inputs/app_text_field.dart';

/// Cadastra ou ajusta opções e cotações demonstrativas de um mercado.
class MarketEditorScreen extends StatefulWidget {
  const MarketEditorScreen({
    required this.fightId,
    required this.service,
    this.market,
    super.key,
  });

  final int fightId;
  final BettingService service;
  final BetMarket? market;

  @override
  State<MarketEditorScreen> createState() => _MarketEditorScreenState();
}

class _MarketEditorScreenState extends State<MarketEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late BetMarketType _type;
  late BetMarketStatus _status;
  final List<_OptionFields> _options = [];
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final market = widget.market;
    _titleController = TextEditingController(text: market?.title ?? '');
    _type = market?.type ?? BetMarketType.fightWinner;
    _status = market == null || market.status == BetMarketStatus.cancelled
        ? BetMarketStatus.open
        : market.status;
    if (market == null) {
      _options.addAll([_OptionFields(), _OptionFields()]);
    } else {
      _options.addAll(
        market.options.map(
          (option) =>
              _OptionFields(label: option.label, odds: option.odds?.toString()),
        ),
      );
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final option in _options) {
      option.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      final options = _options
          .map(
            (fields) => BetMarketOptionDraft(
              label: fields.label.text.trim(),
              odds: fields.odds.text.trim().isEmpty
                  ? null
                  : double.parse(fields.odds.text.trim()),
            ),
          )
          .toList(growable: false);
      await widget.service.saveMarket(
        BetMarketDraft(
          id: widget.market?.id,
          fightId: widget.fightId,
          type: _type,
          title: _titleController.text.trim(),
          status: _status,
          options: options,
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on BettingException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _addOption() {
    setState(() => _options.add(_OptionFields()));
  }

  void _removeOption(_OptionFields option) {
    if (_options.length <= 2) return;
    setState(() {
      _options.remove(option);
      option.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.market == null ? 'Novo mercado' : 'Editar mercado'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.large),
            children: [
              const Text(
                'Cotações demonstrativas inseridas manualmente; não são '
                'cotações oficiais de uma API.',
              ),
              const SizedBox(height: AppSpacing.medium),
              AppTextField(
                label: 'Título do mercado',
                controller: _titleController,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Informe o título do mercado.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.medium),
              DropdownButtonFormField<BetMarketType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: BetMarketType.values
                    .map(
                      (type) => DropdownMenuItem(
                        value: type,
                        child: Text(type.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _type = value);
                      },
              ),
              const SizedBox(height: AppSpacing.medium),
              DropdownButtonFormField<BetMarketStatus>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: BetMarketStatus.values
                    .where((status) => status != BetMarketStatus.cancelled)
                    .map(
                      (status) => DropdownMenuItem(
                        value: status,
                        child: Text(status.label),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _status = value);
                      },
              ),
              const SizedBox(height: AppSpacing.large),
              Text('Opções', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.small),
              for (var index = 0; index < _options.length; index++)
                _optionFields(_options[index], index),
              TextButton.icon(
                onPressed: _saving ? null : _addOption,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar opção'),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: AppSpacing.medium),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: AppSpacing.large),
              AppPrimaryButton(
                label: _saving ? 'Salvando...' : 'Salvar mercado',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _optionFields(_OptionFields option, int index) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Opção ${index + 1}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Remover opção',
                  onPressed: _saving || _options.length <= 2
                      ? null
                      : () => _removeOption(option),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
            AppTextField(
              label: 'Descrição da opção',
              controller: option.label,
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Informe a opção.'
                  : null,
            ),
            const SizedBox(height: AppSpacing.small),
            AppTextField(
              label: 'Odd demonstrativa (opcional)',
              hint: 'Ex.: 1.85',
              controller: option.odds,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return null;
                final odds = double.tryParse(text);
                if (odds == null || !odds.isFinite || odds <= 1) {
                  return 'Informe uma odd maior que 1 ou deixe vazia.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionFields {
  _OptionFields({String label = '', String? odds})
    : label = TextEditingController(text: label),
      odds = TextEditingController(text: odds ?? '');

  final TextEditingController label;
  final TextEditingController odds;

  void dispose() {
    label.dispose();
    odds.dispose();
  }
}

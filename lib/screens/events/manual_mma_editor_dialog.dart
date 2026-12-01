import 'package:material_ui/material_ui.dart';

import '../../models/mma_catalog.dart';
import '../../models/mma_event.dart';
import '../../models/mma_fight.dart';
import '../../models/mma_fighter.dart';
import '../../models/mma_status.dart';
import '../../services/auth/auth_exception.dart';
import '../../services/api/mma_service.dart';

enum MmaEditorKind { event, fighter, fight }

/// Reúne os formulários administrativos de evento, lutador e confronto.
class ManualMmaEditorDialog extends StatefulWidget {
  const ManualMmaEditorDialog({
    required this.kind,
    required this.service,
    required this.catalog,
    this.event,
    this.fighter,
    this.fight,
    super.key,
  });

  final MmaEditorKind kind;
  final MmaService service;
  final MmaCatalog catalog;
  final MmaEvent? event;
  final MmaFighter? fighter;
  final MmaFight? fight;

  /// Abre o formulário e retorna `true` apenas quando houve salvamento.
  static Future<bool> open(
    BuildContext context, {
    required MmaEditorKind kind,
    required MmaService service,
    required MmaCatalog catalog,
    MmaEvent? event,
    MmaFighter? fighter,
    MmaFight? fight,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => ManualMmaEditorDialog(
            kind: kind,
            service: service,
            catalog: catalog,
            event: event,
            fighter: fighter,
            fight: fight,
          ),
        ) ??
        false;
  }

  @override
  State<ManualMmaEditorDialog> createState() => _ManualMmaEditorDialogState();
}

class _ManualMmaEditorDialogState extends State<ManualMmaEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  MmaStatus _status = MmaStatus.scheduled;
  int? _eventId;
  int? _fighterAId;
  int? _fighterBId;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    final fighter = widget.fighter;
    final fight = widget.fight;
    _status = event?.status ?? fight?.status ?? MmaStatus.scheduled;
    _eventId = fight?.eventId;
    _fighterAId = fight?.fighterAId;
    _fighterBId = fight?.fighterBId;
    final values = <String, String>{
      'name': event?.name ?? fighter?.name ?? '',
      'organization': event?.organization ?? '',
      'externalId':
          event?.externalId ?? fighter?.externalId ?? fight?.externalId ?? '',
      'startsAt': _date(event?.startsAt ?? fight?.startsAt),
      'venue': event?.venue ?? '',
      'avatarUrl': fighter?.avatarUrl ?? '',
      'nationality': fighter?.nationality ?? '',
      'weightClass': fighter?.weightClass ?? fight?.weightClass ?? '',
      'age': _number(fighter?.age),
      'heightCm': _number(fighter?.heightCm),
      'reachCm': _number(fighter?.reachCm),
      'wins': _number(fighter?.wins),
      'losses': _number(fighter?.losses),
      'draws': _number(fighter?.draws),
      'koTkoWins': _number(fighter?.koTkoWins),
      'submissionWins': _number(fighter?.submissionWins),
      'rounds': _number(fight?.rounds),
    };
    for (final entry in values.entries) {
      _controllers[entry.key] = TextEditingController(text: entry.value);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String get _title => switch (widget.kind) {
    MmaEditorKind.event =>
      widget.event == null ? 'Cadastrar evento' : 'Editar evento',
    MmaEditorKind.fighter =>
      widget.fighter == null ? 'Cadastrar lutador' : 'Editar lutador',
    MmaEditorKind.fight =>
      widget.fight == null ? 'Cadastrar confronto' : 'Editar confronto',
  };

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });

    try {
      switch (widget.kind) {
        case MmaEditorKind.event:
          await widget.service.saveManualEvent(
            id: widget.event?.id,
            name: _value('name'),
            organization: _value('organization'),
            startsAt: _dateValue('startsAt'),
            venue: _value('venue'),
            externalId: _value('externalId'),
            status: _status,
          );
          break;
        case MmaEditorKind.fighter:
          await widget.service.saveManualFighter(
            id: widget.fighter?.id,
            name: _value('name'),
            externalId: _value('externalId'),
            avatarUrl: _value('avatarUrl'),
            nationality: _value('nationality'),
            weightClass: _value('weightClass'),
            age: _intValue('age'),
            heightCm: _doubleValue('heightCm'),
            reachCm: _doubleValue('reachCm'),
            wins: _intValue('wins'),
            losses: _intValue('losses'),
            draws: _intValue('draws'),
            koTkoWins: _intValue('koTkoWins'),
            submissionWins: _intValue('submissionWins'),
          );
          break;
        case MmaEditorKind.fight:
          await widget.service.saveManualFight(
            id: widget.fight?.id,
            eventId: _eventId!,
            fighterAId: _fighterAId!,
            fighterBId: _fighterBId!,
            externalId: _value('externalId'),
            weightClass: _value('weightClass'),
            rounds: _intValue('rounds'),
            startsAt: _dateValue('startsAt'),
            status: _status,
          );
          break;
      }
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on MmaServiceException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_title),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ..._fields(),
                if (widget.kind == MmaEditorKind.fight) ...[
                  _eventDropdown(),
                  _fighterDropdown(first: true),
                  _fighterDropdown(first: false),
                ],
                if (widget.kind != MmaEditorKind.fighter) _statusDropdown(),
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Salvando...' : 'Salvar'),
        ),
      ],
    );
  }

  List<Widget> _fields() {
    switch (widget.kind) {
      case MmaEditorKind.event:
        return [
          _textField('name', 'Nome do evento', required: true),
          _textField('organization', 'Organização', required: true),
          _textField('externalId', 'ID correspondente na API (opcional)'),
          _textField('startsAt', 'Data/hora ISO 8601 (opcional)'),
          _textField('venue', 'Local (opcional)'),
        ];
      case MmaEditorKind.fighter:
        return [
          _textField('name', 'Nome', required: true),
          _textField('externalId', 'ID correspondente na API (opcional)'),
          _textField('avatarUrl', 'URL da foto (opcional)'),
          _textField('nationality', 'Nacionalidade (opcional)'),
          _textField('weightClass', 'Categoria de peso (opcional)'),
          _textField('age', 'Idade (opcional)', numeric: true),
          _textField('heightCm', 'Altura em cm (opcional)', numeric: true),
          _textField('reachCm', 'Envergadura em cm (opcional)', numeric: true),
          _textField('wins', 'Vitórias (opcional)', numeric: true),
          _textField('losses', 'Derrotas (opcional)', numeric: true),
          _textField('draws', 'Empates (opcional)', numeric: true),
          _textField(
            'koTkoWins',
            'Vitórias por KO/TKO (opcional)',
            numeric: true,
          ),
          _textField(
            'submissionWins',
            'Vitórias por finalização (opcional)',
            numeric: true,
          ),
        ];
      case MmaEditorKind.fight:
        return [
          _textField('externalId', 'ID correspondente na API (opcional)'),
          _textField('weightClass', 'Categoria de peso (opcional)'),
          _textField('rounds', 'Número de rounds (opcional)', numeric: true),
          _textField('startsAt', 'Data/hora ISO 8601 (opcional)'),
        ];
    }
  }

  Widget _textField(
    String key,
    String label, {
    bool required = false,
    bool numeric = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: _controllers[key],
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label),
        validator: required
            ? (value) => value == null || value.trim().isEmpty
                  ? 'Este campo é obrigatório.'
                  : null
            : null,
      ),
    );
  }

  Widget _statusDropdown() {
    return DropdownButtonFormField<MmaStatus>(
      initialValue: _status,
      decoration: const InputDecoration(labelText: 'Situação'),
      items: MmaStatus.values
          .where((status) => status != MmaStatus.unknown)
          .map(
            (status) =>
                DropdownMenuItem(value: status, child: Text(status.label)),
          )
          .toList(growable: false),
      onChanged: _saving ? null : (value) => setState(() => _status = value!),
    );
  }

  Widget _eventDropdown() {
    final events = widget.catalog.events
        .where((event) => event.id != null)
        .toList(growable: false);
    return DropdownButtonFormField<int>(
      initialValue: events.any((event) => event.id == _eventId)
          ? _eventId
          : null,
      decoration: const InputDecoration(labelText: 'Evento'),
      items: events
          .map(
            (event) => DropdownMenuItem(
              value: event.id,
              child: Text(event.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(growable: false),
      validator: (value) => value == null ? 'Selecione um evento.' : null,
      onChanged: _saving ? null : (value) => setState(() => _eventId = value),
    );
  }

  Widget _fighterDropdown({required bool first}) {
    final fighters = widget.catalog.fighters
        .where((fighter) => fighter.id != null)
        .toList(growable: false);
    final selectedId = first ? _fighterAId : _fighterBId;
    return DropdownButtonFormField<int>(
      initialValue: fighters.any((fighter) => fighter.id == selectedId)
          ? selectedId
          : null,
      decoration: InputDecoration(labelText: first ? 'Lutador A' : 'Lutador B'),
      items: fighters
          .map(
            (fighter) => DropdownMenuItem(
              value: fighter.id,
              child: Text(fighter.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(growable: false),
      validator: (value) => value == null ? 'Selecione um lutador.' : null,
      onChanged: _saving
          ? null
          : (value) => setState(() {
              if (first) {
                _fighterAId = value;
              } else {
                _fighterBId = value;
              }
            }),
    );
  }

  String _value(String key) => _controllers[key]!.text.trim();

  int? _intValue(String key) {
    final value = _value(key);
    if (value.isEmpty) return null;
    final number = int.tryParse(value);
    if (number == null) throw FormatException('Valor inteiro inválido: $value');
    return number;
  }

  double? _doubleValue(String key) {
    final value = _value(key);
    if (value.isEmpty) return null;
    final number = double.tryParse(value.replaceAll(',', '.'));
    if (number == null) throw FormatException('Medida inválida: $value');
    return number;
  }

  DateTime? _dateValue(String key) {
    final value = _value(key);
    if (value.isEmpty) return null;
    final date = DateTime.tryParse(value);
    if (date == null) {
      throw const FormatException(
        'Use data/hora ISO 8601, por exemplo 2026-12-05T20:00:00Z.',
      );
    }
    return date;
  }

  static String _date(DateTime? date) => date?.toIso8601String() ?? '';

  static String _number(num? value) => value?.toString() ?? '';
}

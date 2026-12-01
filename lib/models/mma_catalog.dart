import 'mma_data_conflict.dart';
import 'mma_event.dart';
import 'mma_fight.dart';
import 'mma_fighter.dart';

class MmaCatalog {
  const MmaCatalog({
    required this.events,
    required this.fights,
    required this.fighters,
    required this.conflicts,
    this.apiMessage,
  });

  const MmaCatalog.empty({this.apiMessage})
    : events = const [],
      fights = const [],
      fighters = const [],
      conflicts = const [];

  final List<MmaEvent> events;
  final List<MmaFight> fights;
  final List<MmaFighter> fighters;
  final List<MmaDataConflict> conflicts;
  final String? apiMessage;
}

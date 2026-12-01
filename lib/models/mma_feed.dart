import 'mma_event.dart';
import 'mma_fight.dart';
import 'mma_fighter.dart';

class MmaFeed {
  const MmaFeed({
    required this.events,
    required this.fighters,
    required this.fights,
  });

  final List<MmaEvent> events;
  final List<MmaFighter> fighters;
  final List<MmaFight> fights;
}

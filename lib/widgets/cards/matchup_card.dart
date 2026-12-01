import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../indicators/app_status_badge.dart';

class MatchupCard extends StatelessWidget {
  const MatchupCard({
    required this.firstFighter,
    required this.secondFighter,
    this.firstFighterImageUrl,
    this.secondFighterImageUrl,
    this.firstFighterRecord,
    this.secondFighterRecord,
    this.division,
    this.status,
    super.key,
  });

  final String firstFighter;
  final String secondFighter;
  final String? firstFighterImageUrl;
  final String? secondFighterImageUrl;
  final String? firstFighterRecord;
  final String? secondFighterRecord;
  final String? division;
  final AppStatus? status;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (division != null || status != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (division != null)
                    Text(
                      division!,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  if (status != null) AppStatusBadge(status: status!),
                ],
              ),
            if (division != null || status != null)
              const SizedBox(height: AppSpacing.medium),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _fighterImage(firstFighterImageUrl),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        firstFighter,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xSmall),
                      Text(
                        firstFighterRecord == null
                            ? 'Cartel não informado'
                            : 'Cartel: $firstFighterRecord',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.small,
                    vertical: 30,
                  ),
                  child: Text(
                    'VS',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      _fighterImage(secondFighterImageUrl),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        secondFighter,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xSmall),
                      Text(
                        secondFighterRecord == null
                            ? 'Cartel não informado'
                            : 'Cartel: $secondFighterRecord',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fighterImage(String? imageUrl) {
    return CircleAvatar(
      radius: 38,
      child: ClipOval(
        child: imageUrl == null || imageUrl.isEmpty
            ? const Icon(Icons.person, size: 48)
            : Image.network(
                imageUrl,
                width: 76,
                height: 76,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.person, size: 48),
              ),
      ),
    );
  }
}

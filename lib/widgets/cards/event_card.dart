import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_radii.dart';
import '../../core/constants/app_spacing.dart';
import '../indicators/app_status_badge.dart';

class EventCard extends StatelessWidget {
  const EventCard({
    required this.title,
    required this.subtitle,
    this.date,
    this.status,
    this.onTap,
    super.key,
  });

  final String title;
  final String subtitle;
  final String? date;
  final AppStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.large),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (status != null) AppStatusBadge(status: status!),
                ],
              ),
              const SizedBox(height: AppSpacing.small),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
              if (date != null) ...[
                const SizedBox(height: AppSpacing.small),
                Text(date!, style: Theme.of(context).textTheme.labelLarge),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

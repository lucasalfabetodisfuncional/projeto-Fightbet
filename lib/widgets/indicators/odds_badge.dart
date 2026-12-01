import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_radii.dart';
import '../../core/constants/app_spacing.dart';

class OddsBadge extends StatelessWidget {
  const OddsBadge({required this.value, super.key});

  final String value;

  @override
  Widget build(BuildContext context) {
    final oddsColor = Theme.of(context).colorScheme.secondary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: oddsColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.medium,
          vertical: AppSpacing.small,
        ),
        child: Text(
          'Odd $value',
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: oddsColor, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

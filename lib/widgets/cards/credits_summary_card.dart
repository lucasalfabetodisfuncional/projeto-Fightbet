import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';

class CreditsSummaryCard extends StatelessWidget {
  const CreditsSummaryCard({required this.credits, super.key});

  final int credits;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Saldo de créditos simulados',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              '$credits créditos',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF67D6C0)
                    : const Color(0xFF00695C),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.small),
            Text(
              'Créditos fictícios, sem valor monetário.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

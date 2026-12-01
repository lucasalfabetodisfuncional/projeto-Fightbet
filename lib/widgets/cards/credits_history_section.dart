import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/credit_movement.dart';
import '../../models/credit_wallet.dart';

class CreditsHistorySection extends StatelessWidget {
  const CreditsHistorySection({required this.wallet, super.key});

  final CreditWallet wallet;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.large),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Histórico de créditos simulados',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            const Text('Movimentações locais; sem valor monetário.'),
            const SizedBox(height: AppSpacing.medium),
            if (wallet.movements.isEmpty)
              const Text('Nenhuma movimentação registrada.')
            else
              ...wallet.movements.map(
                (movement) => _MovementTile(movement: movement),
              ),
          ],
        ),
      ),
    );
  }
}

class _MovementTile extends StatelessWidget {
  const _MovementTile({required this.movement});

  final CreditMovement movement;

  @override
  Widget build(BuildContext context) {
    final signedAmount = movement.signedAmount;
    final amountLabel = signedAmount > 0 ? '+$signedAmount' : '$signedAmount';
    final timestamp = movement.occurredAt.toLocal().toString();

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(movement.type.label),
      subtitle: Text(
        '${movement.description}\n'
        '${timestamp.substring(0, 16)} · Saldo: ${movement.balanceAfter}',
      ),
      isThreeLine: true,
      trailing: Text(
        '$amountLabel créditos',
        textAlign: TextAlign.end,
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}

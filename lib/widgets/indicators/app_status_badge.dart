import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_radii.dart';
import '../../core/constants/app_spacing.dart';

enum AppStatus {
  open,
  live,
  locked,
  pending,
  winner,
  loser,
  completed,
  cancelled,
  postponed,
  noResult,
  unknown,
}

class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({required this.status, super.key});

  final AppStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (label, color) = switch (status) {
      AppStatus.open => ('Aberto', colorScheme.tertiary),
      AppStatus.live => ('Ao vivo', colorScheme.error),
      AppStatus.locked => ('Bloqueado', colorScheme.error),
      AppStatus.pending => ('Pendente', colorScheme.secondary),
      AppStatus.winner => ('Vencedor', colorScheme.tertiary),
      AppStatus.loser => ('Perdedor', colorScheme.error),
      AppStatus.completed => ('Concluído', colorScheme.onSurfaceVariant),
      AppStatus.cancelled => ('Cancelado', colorScheme.onSurfaceVariant),
      AppStatus.postponed => ('Adiado', colorScheme.secondary),
      AppStatus.noResult => ('Sem resultado', colorScheme.onSurfaceVariant),
      AppStatus.unknown => ('Indisponível', colorScheme.onSurfaceVariant),
    };

    return Semantics(
      label: 'Status: $label',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.medium,
            vertical: AppSpacing.xSmall,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: color, fontSize: 12),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/app_user.dart';
import '../../models/user_role.dart';
import '../../models/credit_wallet.dart';
import '../../models/bet_record.dart';
import '../../models/ranking_entry.dart';
import '../../services/auth/auth_exception.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/credit_exception.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/betting_exception.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../services/ranking_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/buttons/app_secondary_button.dart';
import '../../widgets/cards/credits_summary_card.dart';
import '../../widgets/cards/credits_history_section.dart';
import '../../widgets/layout/app_responsive_content.dart';
import '../login/login_screen.dart';

/// Reúne dados da conta, carteira, desempenho, tema local e saída da sessão.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.user,
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.rankingService,
    required this.themeService,
    this.fightResultService,
    super.key,
  });

  final AppUser user;
  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final RankingService rankingService;
  final ThemeService themeService;
  final FightResultService? fightResultService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoggingOut = false;
  bool _showDetailedStats = true;
  String? _errorMessage;
  late Future<CreditWallet> _wallet;
  late Future<List<BetRecord>> _bets;
  late Future<RankingEntry> _stats;

  @override
  void initState() {
    super.initState();
    _wallet = widget.creditService.loadWallet(widget.user.id);
    _bets = widget.bettingService.betsForUser(widget.user.id);
    _stats = widget.rankingService.loadPersonalStats(widget.user.id);
    widget.creditService.addListener(_refreshWallet);
  }

  @override
  void dispose() {
    widget.creditService.removeListener(_refreshWallet);
    super.dispose();
  }

  void _refreshWallet() {
    if (!mounted) return;
    setState(() {
      _wallet = widget.creditService.loadWallet(widget.user.id);
    });
  }

  Future<void> _logout() async {
    setState(() {
      _isLoggingOut = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.logout();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => LoginScreen(
            authService: widget.authService,
            creditService: widget.creditService,
            bettingService: widget.bettingService,
            mmaService: widget.mmaService,
            rankingService: widget.rankingService,
            fightResultService: widget.fightResultService,
            themeService: widget.themeService,
          ),
        ),
        (_) => false,
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return SafeArea(
      child: AppResponsiveContent(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
            children: [
              Text('Perfil', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.medium),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text(user.email),
                      const SizedBox(height: AppSpacing.small),
                      Text('Papel: ${_roleLabel(user.role)}'),
                      Text(
                        'Conta: ${user.isActive ? 'Ativa' : 'Inativa'} · '
                        'Sessão local autenticada',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.small),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(AppSpacing.medium),
                  child: Text(
                    'FightBet é uma simulação acadêmica. Os créditos são '
                    'fictícios e não têm valor monetário; não há depósitos, '
                    'saques ou transferências. A autenticação local não '
                    'equivale à segurança de um backend.',
                  ),
                ),
              ),
              if (user.role == UserRole.admin) ...[
                const SizedBox(height: AppSpacing.medium),
                const Text(
                  'Ações administrativas são realizadas nas áreas de eventos '
                  'e lutas; não há controles administrativos nesta tela.',
                ),
              ],
              const SizedBox(height: AppSpacing.large),
              FutureBuilder<CreditWallet>(
                future: _wallet,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    final error = snapshot.error;
                    final message = error is CreditException
                        ? error.message
                        : 'Não foi possível carregar a carteira local.';
                    return Text(message);
                  }
                  final wallet = snapshot.data!;
                  return Column(
                    children: [
                      CreditsSummaryCard(credits: wallet.balance),
                      const SizedBox(height: AppSpacing.medium),
                      CreditsHistorySection(wallet: wallet),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.medium),
              SwitchListTile(
                value: _showDetailedStats,
                onChanged: (value) =>
                    setState(() => _showDetailedStats = value),
                title: const Text('Exibir desempenho detalhado'),
                subtitle: const Text(
                  'Preferência visual local desta sessão; não altera seus '
                  'dados ou a simulação.',
                ),
              ),
              _themeSettings(),
              if (_showDetailedStats) ...[
                const SizedBox(height: AppSpacing.small),
                _personalStats(),
              ],
              const SizedBox(height: AppSpacing.medium),
              _betHistory(),
              if (_errorMessage != null) ...[
                const SizedBox(height: AppSpacing.medium),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: AppSpacing.large),
              AppSecondaryButton(
                label: _isLoggingOut ? 'Saindo...' : 'Sair da conta',
                onPressed: _isLoggingOut ? null : _logout,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _themeSettings() {
    return AnimatedBuilder(
      animation: widget.themeService,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.small),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.medium,
                  vertical: AppSpacing.small,
                ),
                child: Text(
                  'Tema do aplicativo',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              RadioGroup<ThemeMode>(
                groupValue: widget.themeService.themeMode,
                onChanged: _setTheme,
                child: const Column(
                  children: [
                    RadioListTile<ThemeMode>(
                      value: ThemeMode.system,
                      title: Text('Padrão do sistema'),
                    ),
                    RadioListTile<ThemeMode>(
                      value: ThemeMode.light,
                      title: Text('Claro'),
                    ),
                    RadioListTile<ThemeMode>(
                      value: ThemeMode.dark,
                      title: Text('Escuro'),
                    ),
                  ],
                ),
              ),
              if (widget.themeService.loadError case final error?)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setTheme(ThemeMode? mode) async {
    if (mode == null || _isLoggingOut) return;
    try {
      await widget.themeService.setThemeMode(mode);
    } on ThemePreferenceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _refresh() async {
    final wallet = widget.creditService.loadWallet(widget.user.id);
    final bets = widget.bettingService.betsForUser(widget.user.id);
    final stats = widget.rankingService.loadPersonalStats(widget.user.id);
    setState(() {
      _wallet = wallet;
      _bets = bets;
      _stats = stats;
    });
    await Future.wait([wallet, bets, stats]);
  }

  Widget _personalStats() {
    return FutureBuilder<RankingEntry>(
      future: _stats,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final message = error is RankingException
              ? error.message
              : 'Não foi possível carregar suas estatísticas.';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Text(message),
            ),
          );
        }
        final stats = snapshot.data!;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Desempenho pessoal',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.small),
                Text('Palpites finalizados: ${stats.finalizedBets}'),
                Text('Acertos: ${stats.correctBets}'),
                Text(
                  'Aproveitamento: '
                  '${stats.accuracyPercent.toStringAsFixed(1)}%',
                ),
                Text('Pontuação acumulada: ${stats.points} pontos'),
                Text(
                  stats.position == null
                      ? 'Posição no ranking: ainda sem classificação'
                      : 'Posição no ranking: ${stats.position}',
                ),
                const SizedBox(height: AppSpacing.small),
                const Text('Pontuação: 3 pontos por acerto; perdas valem 0.'),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _betHistory() {
    return FutureBuilder<List<BetRecord>>(
      future: _bets,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final message = error is BettingException
              ? error.message
              : 'Não foi possível carregar o histórico de palpites.';
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Text(message),
            ),
          );
        }
        final bets = snapshot.data!;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Histórico de palpites',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.small),
                if (bets.isEmpty)
                  const Text('Nenhum palpite registrado nesta conta.')
                else
                  for (final bet in bets)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(bet.fightLabel),
                      subtitle: Text(
                        '${bet.marketTitle} · ${bet.optionLabel} · '
                        '${bet.status.label}',
                      ),
                      trailing: Text('${bet.stakeCredits} cr.'),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _roleLabel(UserRole role) {
    return switch (role) {
      UserRole.user => 'Usuário',
      UserRole.admin => 'Administrador',
    };
  }
}

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_colors.dart';
import '../../models/app_user.dart';
import '../../services/auth/auth_exception.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../services/ranking_service.dart';
import '../../services/theme_service.dart';
import '../main_navigation_shell.dart';
import '../login/login_screen.dart';

/// Restaura a sessão local e encaminha para a área autenticada ou para o login.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.rankingService,
    required this.themeService,
    this.fightResultService,
    super.key,
  });

  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final RankingService rankingService;
  final ThemeService themeService;
  final FightResultService? fightResultService;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late Future<AppUser?> _session;

  @override
  void initState() {
    super.initState();
    _session = widget.authService.restoreSession();
  }

  void _retry() {
    setState(() {
      _session = widget.authService.restoreSession();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppUser?>(
      future: _session,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _SplashContent(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        if (snapshot.hasError) {
          final error = snapshot.error;
          final message = error is AuthException
              ? error.message
              : 'Falha ao restaurar a sessão local. Tente novamente.';
          return _SplashContent(
            message: message,
            action: TextButton(
              onPressed: _retry,
              child: const Text('Tentar novamente'),
            ),
          );
        }

        final user = snapshot.data;
        if (user == null) {
          return LoginScreen(
            authService: widget.authService,
            creditService: widget.creditService,
            bettingService: widget.bettingService,
            mmaService: widget.mmaService,
            rankingService: widget.rankingService,
            fightResultService: widget.fightResultService,
            themeService: widget.themeService,
          );
        }
        return MainNavigationShell(
          authService: widget.authService,
          creditService: widget.creditService,
          bettingService: widget.bettingService,
          mmaService: widget.mmaService,
          rankingService: widget.rankingService,
          fightResultService: widget.fightResultService,
          themeService: widget.themeService,
          user: user,
        );
      },
    );
  }
}

class _SplashContent extends StatelessWidget {
  const _SplashContent({this.child, this.message, this.action});

  final Widget? child;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'FightBet',
                  style: Theme.of(context).textTheme.displaySmall
                      ?.copyWith(color: AppColors.primary),
                ),
                const SizedBox(height: 24),
                ?child,
                if (message != null) ...[
                  Text(message!, textAlign: TextAlign.center),
                  if (action != null) ...[const SizedBox(height: 16), action!],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

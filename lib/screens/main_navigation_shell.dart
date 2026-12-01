import 'package:material_ui/material_ui.dart';

import '../models/app_user.dart';
import '../services/auth/auth_service.dart';
import '../services/api/mma_service.dart';
import '../services/betting/credit_service.dart';
import '../services/betting/betting_service.dart';
import '../services/betting/fight_result_service.dart';
import '../services/ranking_service.dart';
import '../services/auth/auth_exception.dart';
import '../services/theme_service.dart';
import '../widgets/navigation/app_bottom_navigation_bar.dart';
import 'bets/bets_screen.dart';
import 'events/events_screen.dart';
import 'home/home_screen.dart';
import 'login/login_screen.dart';
import 'profile/profile_screen.dart';
import 'ranking/ranking_screen.dart';

/// Só exibe as cinco abas depois de confirmar a sessão ativa do usuário.
class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.user,
    required this.rankingService,
    required this.themeService,
    this.fightResultService,
    super.key,
  });

  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final AppUser user;
  final RankingService rankingService;
  final ThemeService themeService;
  final FightResultService? fightResultService;

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  static const _destinations = [
    'Início',
    'Eventos',
    'Palpites',
    'Ranking',
    'Perfil',
  ];

  int _selectedIndex = 0;
  late Future<AppUser?> _activeSession;

  @override
  void initState() {
    super.initState();
    _activeSession = widget.authService.restoreSession();
  }

  List<Widget> get _pages {
    final user = widget.user;
    return [
      HomeScreen(
        user: user,
        service: widget.mmaService,
        creditService: widget.creditService,
        bettingService: widget.bettingService,
        fightResultService: widget.fightResultService,
      ),
      EventsScreen(
        service: widget.mmaService,
        bettingService: widget.bettingService,
        creditService: widget.creditService,
        user: user,
        fightResultService: widget.fightResultService,
      ),
      BetsScreen(
        user: user,
        bettingService: widget.bettingService,
        creditService: widget.creditService,
      ),
      RankingScreen(service: widget.rankingService),
      ProfileScreen(
        user: user,
        authService: widget.authService,
        creditService: widget.creditService,
        bettingService: widget.bettingService,
        mmaService: widget.mmaService,
        rankingService: widget.rankingService,
        fightResultService: widget.fightResultService,
        themeService: widget.themeService,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppUser?>(
      future: _activeSession,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final activeUser = snapshot.data;
        if (snapshot.hasError ||
            activeUser == null ||
            activeUser.id != widget.user.id) {
          final error = snapshot.error;
          final message = error is AuthException
              ? error.message
              : 'Sua sessão expirou. Entre novamente para continuar.';
          return LoginScreen(
            authService: widget.authService,
            creditService: widget.creditService,
            bettingService: widget.bettingService,
            mmaService: widget.mmaService,
            rankingService: widget.rankingService,
            fightResultService: widget.fightResultService,
            themeService: widget.themeService,
            initialErrorMessage: message,
          );
        }

        return _buildAuthenticatedShell();
      },
    );
  }

  Widget _buildAuthenticatedShell() {
    return Scaffold(
      appBar: AppBar(title: Text(_destinations[_selectedIndex])),
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
      ),
    );
  }
}

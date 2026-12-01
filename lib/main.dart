import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/constants/auth_settings.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'data/repositories/app_preferences_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/bet_repository.dart';
import 'data/repositories/credit_repository.dart';
import 'data/repositories/mma_repository.dart';
import 'data/repositories/fight_result_repository.dart';
import 'data/repositories/ranking_repository.dart';
import 'screens/splash/splash_screen.dart';
import 'services/auth/auth_service.dart';
import 'services/api/mma_api_client.dart';
import 'services/api/mma_data_service.dart';
import 'services/api/mma_service.dart';
import 'services/betting/betting_service.dart';
import 'services/betting/credit_service.dart';
import 'services/betting/fight_result_service.dart';
import 'services/ranking_service.dart';
import 'services/theme_service.dart';

/// Monta as dependências locais uma vez e entrega os serviços à aplicação.
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final database = AppDatabase();
  final authRepository = AuthRepository(database);
  final authService = AuthService(
    authRepository,
    initialSimulatedCredits: AuthSettings.initialSimulatedCredits,
  );
  final creditRepository = CreditRepository(database);
  final creditService = CreditService(creditRepository, authService);
  final bettingService = BettingService(
    BetRepository(database, creditRepository),
    authService,
    creditService,
  );
  final mmaService = MmaDataService(
    MmaRepository(database),
    authService,
    MmaApiClient(),
  );
  final fightResultService = FightResultService(
    FightResultRepository(database, creditRepository),
    authService,
    creditService,
  );
  final rankingService = LocalRankingService(
    RankingRepository(database),
    authService,
  );
  final themeService = ThemeService(AppPreferencesRepository(database));
  runApp(
    MyApp(
      authService: authService,
      creditService: creditService,
      bettingService: bettingService,
      mmaService: mmaService,
      fightResultService: fightResultService,
      rankingService: rankingService,
      themeService: themeService,
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.fightResultService,
    required this.rankingService,
    required this.themeService,
    super.key,
  });

  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final FightResultService fightResultService;
  final RankingService rankingService;
  final ThemeService themeService;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    // A preferência pode carregar em segundo plano; o modo inicial é o do sistema.
    unawaited(widget.themeService.load());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.themeService,
      builder: (context, _) => MaterialApp(
        title: 'FightBet',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: widget.themeService.themeMode,
        home: SplashScreen(
          authService: widget.authService,
          creditService: widget.creditService,
          bettingService: widget.bettingService,
          mmaService: widget.mmaService,
          fightResultService: widget.fightResultService,
          rankingService: widget.rankingService,
          themeService: widget.themeService,
        ),
      ),
    );
  }
}

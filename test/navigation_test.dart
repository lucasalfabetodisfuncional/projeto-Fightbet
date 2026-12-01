import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fightbet/core/theme/app_theme.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/ranking_entry.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/screens/login/login_screen.dart';
import 'package:fightbet/screens/main_navigation_shell.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_betting_service.dart';
import 'helpers/fake_credit_service.dart';
import 'helpers/fake_mma_service.dart';
import 'helpers/fake_ranking_service.dart';
import 'helpers/fake_theme_service.dart';

void main() {
  late FakeAuthService authService;
  late FakeCreditService creditService;
  late FakeBettingService bettingService;
  late FakeRankingService rankingService;
  late FakeThemeService themeService;
  final mmaService = FakeMmaService();

  setUp(() {
    authService = FakeAuthService();
    creditService = FakeCreditService(authService);
    bettingService = FakeBettingService(authService, creditService);
    rankingService = const FakeRankingService();
    themeService = FakeThemeService();
  });

  testWidgets(
    'unauthenticated shell redirects to login before showing any tab',
    (tester) async {
      const user = AppUser(
        id: 1,
        name: 'FightBet User',
        email: 'user@example.com',
        role: UserRole.user,
        isActive: true,
        credits: 1000,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MainNavigationShell(
            authService: authService,
            creditService: creditService,
            bettingService: bettingService,
            mmaService: mmaService,
            rankingService: rankingService,
            themeService: themeService,
            user: user,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Acesse sua conta'), findsOneWidget);
      expect(find.text('Início'), findsNothing);
      expect(find.text('Continuar como visitante'), findsNothing);
    },
  );

  testWidgets('authenticated user can reach account areas and log out', (
    tester,
  ) async {
    const user = AppUser(
      id: 1,
      name: 'FightBet User',
      email: 'user@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    authService.activeUser = user;
    rankingService = const FakeRankingService(
      entries: [
        RankingEntry(
          position: 1,
          userId: 1,
          userName: 'FightBet User',
          finalizedBets: 5,
          correctBets: 4,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MainNavigationShell(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Palpites').last);
    await tester.pumpAndSettle();
    expect(find.text('Seus palpites'), findsOneWidget);
    expect(find.text('Saldo de créditos simulados'), findsOneWidget);

    await tester.tap(find.text('Ranking').last);
    await tester.pumpAndSettle();
    expect(find.text('Ranking público'), findsOneWidget);

    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    expect(find.text(user.email), findsOneWidget);
    expect(find.text('Histórico de créditos simulados'), findsOneWidget);
    expect(find.text('Saldo inicial'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Desempenho pessoal'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text('Palpites finalizados: 5'), findsOneWidget);
    expect(find.text('Acertos: 4'), findsOneWidget);
    expect(find.text('Aproveitamento: 80.0%'), findsOneWidget);
    expect(find.text('Posição no ranking: 1'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Histórico de palpites'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text('Nenhum palpite registrado nesta conta.'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('Sair da conta'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    await tester.tap(find.text('Sair da conta'));
    await tester.pumpAndSettle();

    expect(authService.logoutCalled, isTrue);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('home and profile refresh the wallet and show its history', (
    tester,
  ) async {
    const user = AppUser(
      id: 3,
      name: 'FightBet User',
      email: 'wallet@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    authService.activeUser = user;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MainNavigationShell(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1000 créditos'), findsOneWidget);

    creditService.updateBalance(725);
    await tester.pumpAndSettle();
    expect(find.text('725 créditos'), findsOneWidget);

    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    expect(find.text('725 créditos'), findsOneWidget);
    expect(find.text('Histórico de créditos simulados'), findsOneWidget);
  });

  testWidgets('administrator has no administrative action exposed in tabs', (
    tester,
  ) async {
    const admin = AppUser(
      id: 2,
      name: 'Admin',
      email: 'admin@example.com',
      role: UserRole.admin,
      isActive: true,
      credits: 1000,
    );
    authService.activeUser = admin;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MainNavigationShell(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
          user: admin,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();

    expect(find.text('Papel: Administrador'), findsOneWidget);
    expect(
      find.text(
        'Ações administrativas são realizadas nas áreas de eventos e lutas; '
        'não há controles administrativos nesta tela.',
      ),
      findsOneWidget,
    );
    expect(find.text('Criar evento'), findsNothing);
  });

  testWidgets('profile theme selector updates the selected mode', (
    tester,
  ) async {
    const user = AppUser(
      id: 4,
      name: 'FightBet User',
      email: 'theme@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    authService.activeUser = user;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MainNavigationShell(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perfil').last);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Claro'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );

    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    expect(themeService.themeMode, ThemeMode.light);
  });
}

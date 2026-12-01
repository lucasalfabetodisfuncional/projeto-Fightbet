import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fightbet/core/constants/app_colors.dart';
import 'package:fightbet/core/theme/app_theme.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/bet_record.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/screens/main_navigation_shell.dart';
import 'package:fightbet/screens/login/login_screen.dart';
import 'package:fightbet/screens/register/register_screen.dart';
import 'package:fightbet/screens/bets/bets_screen.dart';

import 'helpers/fake_auth_service.dart';
import 'helpers/fake_betting_service.dart';
import 'helpers/fake_credit_service.dart';
import 'helpers/fake_mma_service.dart';
import 'helpers/fake_ranking_service.dart';
import 'helpers/fake_theme_service.dart';

import 'package:fightbet/widgets/buttons/app_primary_button.dart';
import 'package:fightbet/widgets/cards/credits_summary_card.dart';
import 'package:fightbet/widgets/cards/event_card.dart';
import 'package:fightbet/widgets/cards/matchup_card.dart';
import 'package:fightbet/widgets/indicators/app_status_badge.dart';
import 'package:fightbet/widgets/inputs/app_text_field.dart';
import 'package:fightbet/widgets/navigation/app_bottom_navigation_bar.dart';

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

  test('uses the FightBet dark palette', () {
    expect(AppTheme.dark.colorScheme.primary, AppColors.primary);
    expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.background);
    expect(AppTheme.dark.cardTheme.color, AppColors.surface);
  });

  test('light palette keeps readable surfaces and FightBet red', () {
    expect(AppTheme.light.colorScheme.primary, AppColors.primary);
    expect(AppTheme.light.scaffoldBackgroundColor, isNot(AppColors.background));
    expect(AppTheme.light.colorScheme.onSurface, const Color(0xFF101114));
  });

  testWidgets('applies the global theme to the app', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        title: 'FightBet',
        theme: AppTheme.dark,
        home: const SizedBox.shrink(),
      ),
    );

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.title, 'FightBet');
    expect(materialApp.theme?.scaffoldBackgroundColor, AppColors.background);
  });

  testWidgets('login shows required-field validation', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: LoginScreen(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
        ),
      ),
    );

    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validate(), isFalse);
    await tester.pumpAndSettle();

    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe sua senha.'), findsOneWidget);
  });

  testWidgets('registration validates required fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: RegisterScreen(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Cadastrar'));
    await tester.tap(find.text('Cadastrar'));
    await tester.pumpAndSettle();

    expect(find.text('Informe seu nome.'), findsOneWidget);
    expect(find.text('Informe seu e-mail.'), findsOneWidget);
    expect(find.text('Informe uma senha.'), findsOneWidget);
    expect(find.text('Confirme sua senha.'), findsOneWidget);
  });

  testWidgets('login exposes remember access enabled by default', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: LoginScreen(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
        ),
      ),
    );

    final checkbox = tester.widget<CheckboxListTile>(
      find.byType(CheckboxListTile),
    );
    expect(find.text('Lembrar acesso'), findsOneWidget);
    expect(checkbox.value, isTrue);
    expect(find.text('Continuar como visitante'), findsNothing);
  });

  testWidgets('login sends the unchecked remember preference to auth', (
    tester,
  ) async {
    const user = AppUser(
      id: 9,
      name: 'FightBet User',
      email: 'remember@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    authService.activeUser = user;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: LoginScreen(
          authService: authService,
          creditService: creditService,
          bettingService: bettingService,
          mmaService: mmaService,
          rankingService: rankingService,
          themeService: themeService,
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), user.email);
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'senha-segura-123',
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.tap(find.byType(AppPrimaryButton));
    await tester.pumpAndSettle();

    expect(authService.lastRememberAccess, isFalse);
    expect(find.byType(MainNavigationShell), findsOneWidget);
  });

  testWidgets('navigation shell renders all five destinations', (tester) async {
    const user = AppUser(
      id: 8,
      name: 'FightBet User',
      email: 'user@example.com',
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

    expect(find.text('Início'), findsWidgets);
    expect(find.text('Eventos'), findsOneWidget);
    expect(find.text('Palpites'), findsOneWidget);
    expect(find.text('Ranking'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
  });

  testWidgets('administrator profile shows no unimplemented controls', (
    tester,
  ) async {
    const admin = AppUser(
      id: 1,
      name: 'Admin FightBet',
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

    expect(
      find.text(
        'Ações administrativas são realizadas nas áreas de eventos e lutas; '
        'não há controles administrativos nesta tela.',
      ),
      findsOneWidget,
    );
    await tester.dragUntilVisible(
      find.text('Sair da conta'),
      find.byType(ListView).last,
      const Offset(0, -300),
    );
    expect(find.text('Sair da conta'), findsOneWidget);
  });

  testWidgets('primary button invokes its callback', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: AppPrimaryButton(
            label: 'Continuar',
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Continuar'));
    expect(pressed, isTrue);
  });

  testWidgets('credits card states that credits have no monetary value', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: CreditsSummaryCard(credits: 250)),
      ),
    );

    expect(find.text('250 créditos'), findsOneWidget);
    expect(
      find.text('Créditos fictícios, sem valor monetário.'),
      findsOneWidget,
    );
  });

  testWidgets('status badge displays a localized status', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: AppStatusBadge(status: AppStatus.locked)),
      ),
    );

    expect(find.text('Bloqueado'), findsOneWidget);
  });

  testWidgets('bet history shows credited returns and cancellation refunds', (
    tester,
  ) async {
    const user = AppUser(
      id: 7,
      name: 'Teste',
      email: 'history@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 100,
    );
    final settledAt = DateTime.utc(2026, 1, 1);
    final bets = [
      BetRecord(
        id: 1,
        userId: user.id,
        fightId: 1,
        marketId: 1,
        optionId: 1,
        fightLabel: 'A x B',
        marketTitle: 'Vencedor',
        optionLabel: 'A',
        stakeCredits: 10,
        odds: 1.8,
        estimatedReturn: 18,
        status: BetStatus.winner,
        idempotencyKey: 'winner',
        createdAt: settledAt,
        settledCredits: 18,
        settledAt: settledAt,
      ),
      BetRecord(
        id: 2,
        userId: user.id,
        fightId: 2,
        marketId: 2,
        optionId: 2,
        fightLabel: 'C x D',
        marketTitle: 'Vencedor',
        optionLabel: 'C',
        stakeCredits: 10,
        odds: 2,
        estimatedReturn: 20,
        status: BetStatus.cancelled,
        idempotencyKey: 'cancelled',
        createdAt: settledAt,
        settledCredits: 10,
        settledAt: settledAt,
      ),
    ];
    final betting = FakeBettingService(authService, creditService, bets: bets);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: BetsScreen(
            user: user,
            bettingService: betting,
            creditService: creditService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Retorno creditado: 18 créditos simulados.'),
      findsOneWidget,
    );
    expect(
      find.text('Créditos devolvidos: 10 créditos simulados.'),
      findsOneWidget,
    );
  });

  testWidgets('text field renders its validation error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Form(
            child: AppTextField(
              label: 'E-mail',
              validator: (value) =>
                  value == null || value.isEmpty ? 'Campo obrigatório' : null,
            ),
          ),
        ),
      ),
    );

    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validate(), isFalse);
    await tester.pump();

    expect(find.text('Campo obrigatório'), findsOneWidget);
  });

  testWidgets('event and matchup cards render their supplied information', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: Column(
            children: [
              EventCard(title: 'UFC 300', subtitle: 'Las Vegas'),
              MatchupCard(
                firstFighter: 'Lutador A',
                secondFighter: 'Lutador B',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('UFC 300'), findsOneWidget);
    expect(find.text('Lutador A'), findsOneWidget);
    expect(find.text('Lutador B'), findsOneWidget);
  });

  testWidgets('bottom navigation reports the selected destination', (
    tester,
  ) async {
    var selectedIndex = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          bottomNavigationBar: AppBottomNavigationBar(
            selectedIndex: 0,
            onDestinationSelected: (index) => selectedIndex = index,
          ),
        ),
      ),
    );

    expect(find.text('Início'), findsOneWidget);
    expect(find.text('Eventos'), findsOneWidget);
    expect(find.text('Palpites'), findsOneWidget);
    expect(find.text('Ranking'), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
    await tester.tap(find.text('Eventos'));
    expect(selectedIndex, 1);
  });
}

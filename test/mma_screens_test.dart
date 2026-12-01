import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fightbet/core/theme/app_theme.dart';
import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/auth_repository.dart';
import 'package:fightbet/models/app_user.dart';
import 'package:fightbet/models/bet_market.dart';
import 'package:fightbet/models/mma_catalog.dart';
import 'package:fightbet/models/mma_data_source.dart';
import 'package:fightbet/models/mma_event.dart';
import 'package:fightbet/models/mma_fight.dart';
import 'package:fightbet/models/mma_fighter.dart';
import 'package:fightbet/models/mma_status.dart';
import 'package:fightbet/models/user_role.dart';
import 'package:fightbet/screens/bets/bet_confirmation_screen.dart';
import 'package:fightbet/screens/bets/bet_placement_screen.dart';
import 'package:fightbet/screens/events/events_screen.dart';
import 'package:fightbet/screens/fight_details/fight_details_screen.dart';
import 'package:fightbet/screens/fighter_profile/fighter_profile_screen.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/auth/password_hasher.dart';

import 'helpers/fake_betting_service.dart';
import 'helpers/fake_credit_service.dart';
import 'helpers/fake_mma_service.dart';

void main() {
  testWidgets('authenticated user can open a fight and fighter profile', (
    tester,
  ) async {
    final catalog = _catalog();
    final service = FakeMmaService(catalog: catalog);
    final authService = AuthService(
      AuthRepository(AppDatabase()),
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    final creditService = FakeCreditService(authService);
    final bettingService = FakeBettingService(authService, creditService);
    const user = AppUser(
      id: 8,
      name: 'FightBet User',
      email: 'user@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: EventsScreen(
          service: service,
          bettingService: bettingService,
          creditService: creditService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('UFC Test Card'), findsOneWidget);
    expect(find.text('Evento'), findsNothing);
    expect(find.text('Confronto'), findsNothing);

    await tester.tap(find.text('UFC Test Card'));
    await tester.pumpAndSettle();
    expect(find.text('Fighter A'), findsOneWidget);

    await tester.tap(find.text('Fighter A'));
    await tester.pumpAndSettle();
    expect(find.byType(FightDetailsScreen), findsOneWidget);
    expect(find.textContaining('Visitante'), findsNothing);
    expect(
      find.text('Nenhum mercado cadastrado para esta luta.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Ver perfil de Fighter A'));
    await tester.pumpAndSettle();
    expect(find.byType(FighterProfileScreen), findsOneWidget);
    expect(find.text('Cartel (V-D-E): 3-1-0'), findsOneWidget);
    expect(
      find.text('Vitórias por KO/TKO: Não informado pela fonte'),
      findsOneWidget,
    );
  });

  testWidgets('admin controls are only rendered for an administrator', (
    tester,
  ) async {
    final service = FakeMmaService();
    final authService = AuthService(
      AuthRepository(AppDatabase()),
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    final creditService = FakeCreditService(authService);
    final bettingService = FakeBettingService(authService, creditService);
    const user = AppUser(
      id: 1,
      name: 'Usuário',
      email: 'user@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: EventsScreen(
          service: service,
          bettingService: bettingService,
          creditService: creditService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lutador'), findsNothing);

    const admin = AppUser(
      id: 2,
      name: 'Administrador',
      email: 'admin@example.com',
      role: UserRole.admin,
      isActive: true,
      credits: 1000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: EventsScreen(
          service: service,
          bettingService: bettingService,
          creditService: creditService,
          user: admin,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Evento'), findsOneWidget);
    expect(find.text('Lutador'), findsOneWidget);
    expect(find.text('Confronto'), findsOneWidget);
  });

  testWidgets('authenticated user can review, confirm, and view a bet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final catalog = _catalog();
    final mmaService = FakeMmaService(catalog: catalog);
    final authService = AuthService(
      AuthRepository(AppDatabase()),
      passwordHasher: PasswordHasher(iterations: 1000),
    );
    final creditService = FakeCreditService(authService);
    final market = _market();
    final bettingService = FakeBettingService(
      authService,
      creditService,
      markets: [market],
    );
    const user = AppUser(
      id: 8,
      name: 'Fighter',
      email: 'fighter@example.com',
      role: UserRole.user,
      isActive: true,
      credits: 1000,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: EventsScreen(
          service: mmaService,
          bettingService: bettingService,
          creditService: creditService,
          user: user,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('UFC Test Card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fighter A'));
    await tester.pumpAndSettle();

    expect(find.text('Vencedor da luta'), findsNWidgets(2));
    expect(find.byTooltip('Selecionar opção'), findsNWidgets(2));
    final selectOption = find.byTooltip('Selecionar opção').first;
    await tester.scrollUntilVisible(
      find.text('Fighter A').last,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(selectOption);
    await tester.pumpAndSettle();

    expect(find.byType(BetPlacementScreen), findsOneWidget);
    expect(find.text('Retorno estimado: 18.00 créditos'), findsOneWidget);
    final reviewBet = find.widgetWithText(ElevatedButton, 'Revisar palpite');
    await tester.ensureVisible(reviewBet);
    await tester.tap(reviewBet);
    await tester.pumpAndSettle();
    expect(find.byType(BetConfirmationScreen), findsOneWidget);
    final confirmBet = find.widgetWithText(ElevatedButton, 'Confirmar palpite');
    await tester.ensureVisible(confirmBet);
    await tester.tap(confirmBet);
    await tester.pumpAndSettle();
    expect(find.text('Palpite registrado'), findsOneWidget);

    final viewBets = find.widgetWithText(ElevatedButton, 'Ver meus palpites');
    await tester.ensureVisible(viewBets);
    await tester.tap(viewBets);
    await tester.pumpAndSettle();
    expect(find.text('Seus palpites'), findsOneWidget);
    expect(find.text('Fighter A x Fighter B'), findsOneWidget);
    expect(find.text('Retorno estimado: 18.00 créditos'), findsOneWidget);
  });
}

BetMarket _market() {
  return const BetMarket(
    id: 44,
    fightId: 21,
    type: BetMarketType.fightWinner,
    title: 'Vencedor da luta',
    status: BetMarketStatus.open,
    options: [
      BetMarketOption(
        id: 55,
        marketId: 44,
        label: 'Fighter A',
        odds: 1.8,
        sortOrder: 0,
        isActive: true,
      ),
      BetMarketOption(
        id: 56,
        marketId: 44,
        label: 'Fighter B',
        odds: 2.1,
        sortOrder: 1,
        isActive: true,
      ),
    ],
  );
}

MmaCatalog _catalog() {
  final event = MmaEvent(
    id: 1,
    externalId: 'event-1',
    name: 'UFC Test Card',
    organization: 'UFC',
    startsAt: DateTime.utc(2099, 12, 5, 20),
    venue: 'Test Arena',
    status: MmaStatus.scheduled,
    source: MmaDataSource.espn,
  );
  const fighterA = MmaFighter(
    id: 11,
    externalId: 'fighter-1',
    name: 'Fighter A',
    nationality: 'Brazil',
    wins: 3,
    losses: 1,
    draws: 0,
    source: MmaDataSource.espn,
  );
  const fighterB = MmaFighter(
    id: 12,
    externalId: 'fighter-2',
    name: 'Fighter B',
    source: MmaDataSource.espn,
  );
  final fight = MmaFight(
    id: 21,
    externalId: 'fight-1',
    eventId: 1,
    eventExternalId: 'event-1',
    fighterAId: 11,
    fighterAExternalId: 'fighter-1',
    fighterAName: 'Fighter A',
    fighterBId: 12,
    fighterBExternalId: 'fighter-2',
    fighterBName: 'Fighter B',
    weightClass: 'Lightweight',
    rounds: 3,
    startsAt: DateTime.utc(2099, 12, 5, 20),
    status: MmaStatus.scheduled,
    source: MmaDataSource.espn,
  );
  return MmaCatalog(
    events: [event],
    fights: [fight],
    fighters: const [fighterA, fighterB],
    conflicts: const [],
  );
}

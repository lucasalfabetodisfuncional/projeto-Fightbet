import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/bet_repository.dart';
import 'package:fightbet/data/repositories/credit_repository.dart';
import 'package:fightbet/models/bet_market.dart';
import 'package:fightbet/models/bet_record.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/betting/betting_service.dart';
import 'package:fightbet/services/betting/credit_service.dart';

class FakeBettingService extends BettingService {
  FakeBettingService(
    AuthService authService,
    CreditService creditService, {
    List<BetMarket> markets = const [],
    List<BetRecord> bets = const [],
  }) : _markets = List.of(markets),
       _bets = List.of(bets),
       super(
         BetRepository(AppDatabase(), CreditRepository(AppDatabase())),
         authService,
         creditService,
       );

  final List<BetMarket> _markets;
  final List<BetRecord> _bets;
  int _nextMarketId = 100;
  int _nextOptionId = 1000;
  int _nextBetId = 2000;

  @override
  Future<List<BetMarket>> marketsForFight(int fightId) async {
    return _markets.where((market) => market.fightId == fightId).toList();
  }

  @override
  Future<List<BetRecord>> betsForUser(int userId, {BetStatus? status}) async {
    return _bets
        .where(
          (bet) =>
              bet.userId == userId && (status == null || bet.status == status),
        )
        .toList();
  }

  @override
  Future<BetMarket> saveMarket(BetMarketDraft draft) async {
    final id = draft.id ?? _nextMarketId++;
    final options = draft.options
        .map(
          (option) => BetMarketOption(
            id: _nextOptionId++,
            marketId: id,
            label: option.label,
            odds: option.odds,
            sortOrder: draft.options.indexOf(option),
            isActive: true,
          ),
        )
        .toList(growable: false);
    final market = BetMarket(
      id: id,
      fightId: draft.fightId,
      type: draft.type,
      title: draft.title,
      status: draft.status,
      options: options,
    );
    _markets.removeWhere((value) => value.id == id);
    _markets.add(market);
    return market;
  }

  @override
  Future<void> setMarketOpen({
    required int marketId,
    required bool isOpen,
  }) async {
    final index = _markets.indexWhere((market) => market.id == marketId);
    if (index < 0) return;
    final market = _markets[index];
    _markets[index] = BetMarket(
      id: market.id,
      fightId: market.fightId,
      type: market.type,
      title: market.title,
      status: isOpen ? BetMarketStatus.open : BetMarketStatus.closed,
      options: market.options,
    );
  }

  @override
  Future<BetRecord> placeBet({
    required int userId,
    required int fightId,
    required int marketId,
    required int optionId,
    required int stakeCredits,
  }) async {
    final existing = _bets.where(
      (bet) => bet.userId == userId && bet.marketId == marketId,
    );
    if (existing.isNotEmpty) return existing.first;
    final market = _markets.singleWhere((value) => value.id == marketId);
    final option = market.options.singleWhere((value) => value.id == optionId);
    final odds = option.odds!;
    final bet = BetRecord(
      id: _nextBetId++,
      userId: userId,
      fightId: fightId,
      marketId: marketId,
      optionId: optionId,
      fightLabel: 'Fighter A x Fighter B',
      marketTitle: market.title,
      optionLabel: option.label,
      stakeCredits: stakeCredits,
      odds: odds,
      estimatedReturn: stakeCredits * odds,
      status: BetStatus.pending,
      idempotencyKey: 'bet:$userId:$marketId',
      createdAt: DateTime.now().toUtc(),
    );
    _bets.add(bet);
    return bet;
  }
}

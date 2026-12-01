enum BetMarketType {
  fightWinner('fight_winner', 'Vencedor da luta'),
  victoryMethod('victory_method', 'Método de vitória'),
  fightDuration('fight_duration', 'Duração da luta'),
  submissionRound('submission_round', 'Round da finalização');

  const BetMarketType(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static BetMarketType fromDatabase(String value) {
    return BetMarketType.values.firstWhere(
      (type) => type.databaseValue == value,
      orElse: () => throw FormatException('Unknown betting market: $value'),
    );
  }
}

enum BetMarketStatus {
  open('open', 'Aberto'),
  closed('closed', 'Fechado'),
  cancelled('cancelled', 'Cancelado');

  const BetMarketStatus(this.databaseValue, this.label);

  final String databaseValue;
  final String label;

  static BetMarketStatus fromDatabase(String value) {
    return switch (value) {
      'open' => BetMarketStatus.open,
      'closed' => BetMarketStatus.closed,
      'cancelled' => BetMarketStatus.cancelled,
      _ => throw FormatException('Unknown betting market status: $value'),
    };
  }
}

class BetMarketOption {
  const BetMarketOption({
    required this.id,
    required this.marketId,
    required this.label,
    required this.odds,
    required this.sortOrder,
    required this.isActive,
  });

  final int id;
  final int marketId;
  final String label;
  final double? odds;
  final int sortOrder;
  final bool isActive;

  factory BetMarketOption.fromMap(Map<String, Object?> map) {
    return BetMarketOption(
      id: map['id']! as int,
      marketId: map['market_id']! as int,
      label: map['label']! as String,
      odds: (map['odds'] as num?)?.toDouble(),
      sortOrder: map['sort_order']! as int,
      isActive: map['is_active']! as int == 1,
    );
  }
}

class BetMarket {
  const BetMarket({
    required this.id,
    required this.fightId,
    required this.type,
    required this.title,
    required this.status,
    required this.options,
  });

  final int id;
  final int fightId;
  final BetMarketType type;
  final String title;
  final BetMarketStatus status;
  final List<BetMarketOption> options;

  factory BetMarket.fromMap(
    Map<String, Object?> map, {
    required List<BetMarketOption> options,
  }) {
    return BetMarket(
      id: map['id']! as int,
      fightId: map['fight_id']! as int,
      type: BetMarketType.fromDatabase(map['market_type']! as String),
      title: map['title']! as String,
      status: BetMarketStatus.fromDatabase(
        (map['display_status'] ?? map['status'])! as String,
      ),
      options: List.unmodifiable(options),
    );
  }
}

class BetMarketOptionDraft {
  const BetMarketOptionDraft({required this.label, this.odds});

  final String label;
  final double? odds;
}

class BetMarketDraft {
  const BetMarketDraft({
    this.id,
    required this.fightId,
    required this.type,
    required this.title,
    required this.status,
    required this.options,
  });

  final int? id;
  final int fightId;
  final BetMarketType type;
  final String title;
  final BetMarketStatus status;
  final List<BetMarketOptionDraft> options;
}

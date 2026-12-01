import 'package:fightbet/data/database/app_database.dart';
import 'package:fightbet/data/repositories/credit_repository.dart';
import 'package:fightbet/models/credit_movement.dart';
import 'package:fightbet/models/credit_wallet.dart';
import 'package:fightbet/services/auth/auth_service.dart';
import 'package:fightbet/services/betting/credit_service.dart';

class FakeCreditService extends CreditService {
  FakeCreditService(AuthService authService, {this.balance = 1000})
    : super(CreditRepository(AppDatabase()), authService);

  int balance;

  void updateBalance(int value) {
    balance = value;
    notifyListeners();
  }

  @override
  Future<CreditWallet> loadWallet(int userId) async {
    return CreditWallet(
      balance: balance,
      movements: [
        CreditMovement(
          id: 1,
          type: CreditMovementType.initialBalance,
          amount: balance,
          balanceAfter: balance,
          operationKey: 'initial-balance:$userId',
          description: 'Saldo inicial de créditos simulados',
          occurredAt: DateTime.utc(2025),
        ),
      ],
    );
  }
}

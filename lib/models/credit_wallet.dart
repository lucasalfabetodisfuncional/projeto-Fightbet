import 'credit_movement.dart';

class CreditWallet {
  const CreditWallet({required this.balance, required this.movements});

  final int balance;
  final List<CreditMovement> movements;
}

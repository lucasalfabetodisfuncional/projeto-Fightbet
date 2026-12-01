import 'user_role.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.isActive,
    required this.credits,
  });

  final int id;
  final String name;
  final String email;
  final UserRole role;
  final bool isActive;
  final int credits;

  factory AppUser.fromMap(Map<String, Object?> map) {
    return AppUser(
      id: map['id']! as int,
      name: map['name']! as String,
      email: map['email']! as String,
      role: UserRole.fromDatabase(map['role']! as String),
      isActive: map['is_active']! as int == 1,
      credits: map['credits']! as int,
    );
  }
}

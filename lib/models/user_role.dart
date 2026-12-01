enum UserRole {
  user('user'),
  admin('admin');

  const UserRole(this.databaseValue);

  final String databaseValue;

  static UserRole fromDatabase(String value) {
    return switch (value) {
      'user' => UserRole.user,
      'admin' => UserRole.admin,
      _ => throw FormatException('Unknown persisted user role: $value'),
    };
  }
}

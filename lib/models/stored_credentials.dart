class StoredCredentials {
  const StoredCredentials({
    required this.userId,
    required this.passwordHash,
    required this.passwordSalt,
    required this.iterations,
  });

  final int userId;
  final String passwordHash;
  final String passwordSalt;
  final int iterations;
}

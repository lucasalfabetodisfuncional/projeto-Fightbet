enum AuthFailure {
  validation,
  duplicateEmail,
  invalidCredentials,
  inactiveAccount,
  adminRequired,
  storageUnavailable,
}

class AuthException implements Exception {
  const AuthException(this.failure, this.message);

  final AuthFailure failure;
  final String message;

  factory AuthException.validation(String message) {
    return AuthException(AuthFailure.validation, message);
  }

  factory AuthException.duplicateEmail() {
    return const AuthException(
      AuthFailure.duplicateEmail,
      'Já existe uma conta cadastrada com este e-mail.',
    );
  }

  factory AuthException.invalidCredentials() {
    return const AuthException(
      AuthFailure.invalidCredentials,
      'E-mail ou senha inválidos.',
    );
  }

  factory AuthException.inactiveAccount() {
    return const AuthException(
      AuthFailure.inactiveAccount,
      'Esta conta está inativa. Procure um administrador autorizado.',
    );
  }

  factory AuthException.adminRequired() {
    return const AuthException(
      AuthFailure.adminRequired,
      'Ação restrita: é necessária uma conta ativa de administrador.',
    );
  }

  factory AuthException.storageUnavailable() {
    return const AuthException(
      AuthFailure.storageUnavailable,
      'Não foi possível acessar o armazenamento local. Tente novamente.',
    );
  }
}

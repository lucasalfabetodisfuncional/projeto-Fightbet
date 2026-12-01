abstract final class AuthSettings {
  static const int initialSimulatedCredits = 1000;
  static const int minimumPasswordLength = 8;
  static const int passwordSaltLengthBytes = 16;
  static const int passwordHashLengthBits = 256;
  static const int passwordHashIterations = 600000;
  static const int maximumPasswordHashIterations = 1000000;
}

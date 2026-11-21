sealed class AppFailure implements Exception {
  const AppFailure(this.message);
  final String message;
  @override
  String toString() => message;
}
class NetworkFailure extends AppFailure { const NetworkFailure(super.message); }
class ApiFailure extends AppFailure { const ApiFailure(super.message); }
class CacheFailure extends AppFailure { const CacheFailure(super.message); }
class ValidationFailure extends AppFailure { const ValidationFailure(super.message); }

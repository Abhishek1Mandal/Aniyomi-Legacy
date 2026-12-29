/// Typed application error used at feature/repository boundaries.
class AppError implements Exception {
  const AppError(this.message, {this.code, this.cause});

  final String message;
  final String? code;
  final Object? cause;

  @override
  String toString() => 'AppError${code == null ? '' : '($code)'}: $message';
}

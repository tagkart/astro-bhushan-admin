class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException()
      : super('Session expired. Please log in again.', statusCode: 401);
}

class NetworkException extends ApiException {
  const NetworkException()
      : super(
          'No internet connection. Please check your network and try again.',
        );
}

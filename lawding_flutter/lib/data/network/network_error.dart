/// 네트워크 계층에서 발생하는 공통 에러
sealed class NetworkError implements Exception {
  const NetworkError();
}

/// URL 생성 실패
class InvalidUrlError extends NetworkError {
  const InvalidUrlError();
}

/// 타임아웃
class TimeoutError extends NetworkError {
  const TimeoutError();
}

/// 인증 실패 (401)
class UnauthorizedError extends NetworkError {
  const UnauthorizedError();
}

/// 서버 에러
class ServerError extends NetworkError {
  final int? statusCode;
  final String message;

  /// 서버 응답의 `code`(예: 재인증 필요 2005, 재인증 만료 2006, 일정 색 오류 2203, 미입력 상태 2108)
  final int? code;

  /// 서버 응답의 `traceId` — 장애 추적용
  final String? traceId;

  const ServerError({
    required this.message,
    this.statusCode,
    this.code,
    this.traceId,
  });

  @override
  String toString() =>
      'ServerError(statusCode: $statusCode, code: $code, message: $message)';
}

/// 알 수 없는 에러
class UnknownNetworkError extends NetworkError {
  const UnknownNetworkError();
}

/// 인터넷 연결 불가 (오프라인 등)
class NetworkConnectionError extends NetworkError {
  const NetworkConnectionError();
}

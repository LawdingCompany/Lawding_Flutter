import '../../data/network/network_error.dart';
import '../core/result.dart';

/// 서버 세션(로그아웃) 저장소
abstract interface class AuthSessionRepository {
  /// POST /v1/auth/logout — 실패해도 앱은 로컬 토큰을 지우고 로그아웃한다.
  Future<Result<void, NetworkError>> logout();
}

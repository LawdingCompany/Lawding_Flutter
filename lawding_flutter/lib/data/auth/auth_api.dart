import '../network/api_endpoints.dart';
import '../network/api_request.dart';
import '../network/http_methods.dart';

class AuthApi {
  AuthApi._();

  /// 서버 로그아웃 — 실패해도 앱은 로컬 토큰을 지우고 로그아웃한다.
  /// POST /v1/auth/logout
  static const ApiRequest logout = ApiRequest(
    method: HttpMethod.post,
    path: ApiEndpoints.logout,
  );
}

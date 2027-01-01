import '../network/api_endpoints.dart';
import '../network/api_headers.dart';
import '../network/api_request.dart';
import '../network/http_methods.dart';
import 'calculator_params.dart';

class CalculatorApi {
  CalculatorApi._();

  /// [skipLog] 가 true 면 `X-Skip-Calculation-Log: true` 를 붙여 통계·이력에 남기지 않는다
  /// (온보딩 자동 계산·연차일수 재설정 자동 조회 같은 조용한 호출 전용).
  static ApiRequest calculate(
    CalculatorCalculateParams params, {
    bool skipLog = false,
  }) {
    return ApiRequest(
      method: HttpMethod.post,
      path: ApiEndpoints.calculate,
      body: params.toJson(),
      headers: skipLog
          ? const {ApiHeaders.skipCalculationLog: 'true'}
          : null,
    );
  }
}

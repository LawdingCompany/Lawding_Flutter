import '../../domain/entities/leave_balance_reset_request.dart';
import '../network/api_endpoints.dart';
import '../network/api_request.dart';
import '../network/http_methods.dart';

/// 연차 발생분·도래 확인·재설정 API 요청 빌더.
class LeaveAccrualApi {
  LeaveAccrualApi._();

  static const Map<String, String> _excludePendingAnnualQuery = {
    'excludePendingAnnual': 'true',
  };

  /// 현재 유효한 발생분 목록과 합계
  /// GET /v1/users/leave-yearly-balance/accruals?excludePendingAnnual=true
  static ApiRequest getAccruals({bool excludePendingAnnual = true}) {
    return ApiRequest(
      method: HttpMethod.get,
      path: ApiEndpoints.leaveYearlyBalanceAccruals,
      queryParameters: excludePendingAnnual ? _excludePendingAnnualQuery : null,
    );
  }

  /// 현재 연차 잔여(최신 연차 기간)
  /// GET /v1/users/leave-yearly-balance/latest?excludePendingAnnual=true
  static ApiRequest getLatestBalance({bool excludePendingAnnual = true}) {
    return ApiRequest(
      method: HttpMethod.get,
      path: ApiEndpoints.leaveYearlyBalanceLatest,
      queryParameters: excludePendingAnnual ? _excludePendingAnnualQuery : null,
    );
  }

  /// 연차일수 재설정
  /// PUT /v1/users/leave-yearly-balance/reset
  static ApiRequest resetBalance(LeaveBalanceResetRequest request) {
    return ApiRequest(
      method: HttpMethod.put,
      path: ApiEndpoints.leaveYearlyBalanceReset,
      body: request.toJson(),
    );
  }

  /// 아직 확인하지 않은 배치 자동 생성 연차 목록
  /// GET /v1/users/leave-yearly-balance/pending-accruals
  static ApiRequest getPendingAccruals() {
    return const ApiRequest(
      method: HttpMethod.get,
      path: ApiEndpoints.pendingAccruals,
    );
  }

  /// 도래 연차 확인 — 실제 받은 일수(일 단위, 0.25·0.5 가능)로 확정
  /// PUT /v1/users/leave-yearly-balance/accruals/{accrualId}/confirm
  static ApiRequest confirmPendingAccrual({
    required int accrualId,
    required double actualDays,
  }) {
    return ApiRequest(
      method: HttpMethod.put,
      path: ApiEndpoints.accrualConfirm(accrualId),
      body: {'actualDays': actualDays},
    );
  }
}

import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_policy.dart';
import '../entities/leave_policy_request.dart';

abstract interface class LeavePolicyRepository {
  Future<Result<LeavePolicy, NetworkError>> fetch();
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request);
  Future<Result<void, NetworkError>> delete();

  /// 정책 수정 (PUT /v1/users/leave-policy)
  /// - 서버가 계산 영향 변경 시 요구하는 재인증 확인 토큰을 [reauthToken] 으로 싣는다.
  /// - 새 앱은 `X-Policy-Reset-Flow: true` 옵트인 헤더를 함께 보낸다(웹과 같은 초기화·재인증 흐름).
  Future<Result<void, NetworkError>> update(
    LeavePolicyRequest request, {
    String? reauthToken,
  });

  /// 회계연도 월차 만료일 ON/OFF (PATCH /v1/users/leave-policy/monthly-expiry)
  Future<Result<void, NetworkError>> updateMonthlyExpiry({
    required bool useFiscalYearExpiry,
  });
}

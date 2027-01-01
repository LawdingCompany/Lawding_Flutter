import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_accrual.dart';
import '../entities/leave_balance_reset_request.dart';
import '../entities/leave_yearly_balance.dart';

abstract interface class LeaveAccrualRepository {
  /// 현재 유효한 발생분 목록과 합계
  /// GET /v1/users/leave-yearly-balance/accruals?excludePendingAnnual=true
  Future<Result<LeaveAccrualList, NetworkError>> fetchAccruals({
    bool excludePendingAnnual = true,
  });

  /// 현재 연차 잔여(최신 연차 기간)
  /// GET /v1/users/leave-yearly-balance/latest?excludePendingAnnual=true
  Future<Result<LeaveYearlyBalance, NetworkError>> fetchLatestBalance({
    bool excludePendingAnnual = true,
  });

  /// 연차일수 재설정
  /// PUT /v1/users/leave-yearly-balance/reset
  Future<Result<LeaveYearlyBalance, NetworkError>> resetBalance(
    LeaveBalanceResetRequest request,
  );

  /// 아직 확인하지 않은 배치 자동 생성 연차 목록
  /// GET /v1/users/leave-yearly-balance/pending-accruals
  Future<Result<PendingAccrualList, NetworkError>> fetchPendingAccruals();

  /// 도래 연차 확인
  /// PUT /v1/users/leave-yearly-balance/accruals/{accrualId}/confirm
  Future<Result<LeaveYearlyBalance, NetworkError>> confirmPendingAccrual({
    required int accrualId,
    required double actualDays,
  });
}

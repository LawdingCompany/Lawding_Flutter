import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_yearly_balance.dart';
import '../repositories/leave_accrual_repository.dart';

/// 도래 연차 확인 — 실제 받은 일수(일 단위)로 확정
class ConfirmPendingAccrualUseCase {
  final LeaveAccrualRepository _repository;

  ConfirmPendingAccrualUseCase(this._repository);

  Future<Result<LeaveYearlyBalance, NetworkError>> execute({
    required int accrualId,
    required double actualDays,
  }) {
    return _repository.confirmPendingAccrual(
      accrualId: accrualId,
      actualDays: actualDays,
    );
  }
}

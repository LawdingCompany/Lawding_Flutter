import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_balance_reset_request.dart';
import '../entities/leave_yearly_balance.dart';
import '../repositories/leave_accrual_repository.dart';

/// 연차일수 재설정 저장 (발생분별 / 미입력 1칸 / 미입력 2칸)
class ResetLeaveBalanceUseCase {
  final LeaveAccrualRepository _repository;

  ResetLeaveBalanceUseCase(this._repository);

  Future<Result<LeaveYearlyBalance, NetworkError>> execute(
    LeaveBalanceResetRequest request,
  ) {
    return _repository.resetBalance(request);
  }
}

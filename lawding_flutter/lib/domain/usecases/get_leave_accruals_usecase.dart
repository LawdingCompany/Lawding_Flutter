import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_accrual.dart';
import '../repositories/leave_accrual_repository.dart';

/// 현재 유효한 연차 발생분 목록·합계 조회 (연차일수 재설정 화면)
class GetLeaveAccrualsUseCase {
  final LeaveAccrualRepository _repository;

  GetLeaveAccrualsUseCase(this._repository);

  Future<Result<LeaveAccrualList, NetworkError>> execute({
    bool excludePendingAnnual = true,
  }) {
    return _repository.fetchAccruals(
      excludePendingAnnual: excludePendingAnnual,
    );
  }
}

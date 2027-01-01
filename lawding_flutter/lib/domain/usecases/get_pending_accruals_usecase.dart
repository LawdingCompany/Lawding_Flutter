import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_accrual.dart';
import '../repositories/leave_accrual_repository.dart';

/// 아직 확인하지 않은 배치 자동 생성 연차(도래 확인·입력 팝업) 조회
class GetPendingAccrualsUseCase {
  final LeaveAccrualRepository _repository;

  GetPendingAccrualsUseCase(this._repository);

  Future<Result<PendingAccrualList, NetworkError>> execute() {
    return _repository.fetchPendingAccruals();
  }
}

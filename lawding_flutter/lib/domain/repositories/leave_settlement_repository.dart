import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_settlement.dart';

/// 퇴사 정산 비교(읽기 전용 시뮬레이션) 저장소
abstract interface class LeaveSettlementRepository {
  /// GET /v1/users/leave-settlement?resignDate=YYYY-MM-DD
  Future<Result<LeaveSettlement, NetworkError>> get({required String resignDate});
}

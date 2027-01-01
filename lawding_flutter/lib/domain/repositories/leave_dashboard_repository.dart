import '../../data/network/network_error.dart';
import '../core/result.dart';
import '../entities/leave_dashboard.dart';

abstract interface class LeaveDashboardRepository {
  /// GET /v1/dashboard/leave?excludePendingAnnual=true
  /// — 아직 확인하지 않은 배치 자동 생성 연차를 합계·목록에서 빼고 받는다(웹과 동일).
  Future<Result<LeaveDashboard, NetworkError>> get({
    bool excludePendingAnnual = true,
  });
}

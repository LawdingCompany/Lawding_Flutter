import 'leave_accrual.dart';
import 'leave_policy_request.dart';

/// 발생분별 조정 1건 — `PUT /v1/users/leave-yearly-balance/reset` 의 `accruals[]`
/// (사용량은 캘린더 차감을 포함한 총량, 일 단위)
class AccrualResetItem {
  final int accrualId;
  final double totalLeave;
  final double usedLeave;

  const AccrualResetItem({
    required this.accrualId,
    required this.totalLeave,
    required this.usedLeave,
  });

  Map<String, dynamic> toJson() => {
    'accrualId': accrualId,
    'totalLeave': totalLeave,
    'usedLeave': usedLeave,
  };
}

/// 연차일수 재설정 요청 — 세 가지 저장 형태 중 하나만 채운다.
///  · 발생분별: [accruals]
///  · 미입력 1칸: [totalLeave] + [usedLeave]
///  · 미입력 2칸(월차·연차): [initialAccruals]
class LeaveBalanceResetRequest {
  final double? totalLeave;
  final double? usedLeave;
  final List<AccrualResetItem>? accruals;
  final List<InitialAccrualRequest>? initialAccruals;

  const LeaveBalanceResetRequest({
    this.totalLeave,
    this.usedLeave,
    this.accruals,
    this.initialAccruals,
  });

  /// 미입력 1칸 저장
  const LeaveBalanceResetRequest.total({
    required double totalLeave,
    double? usedLeave,
  }) : this(totalLeave: totalLeave, usedLeave: usedLeave);

  /// 발생분별 조정 저장
  const LeaveBalanceResetRequest.byAccruals(List<AccrualResetItem> accruals)
    : this(accruals: accruals);

  /// 미입력 2칸(월차·연차) 저장
  const LeaveBalanceResetRequest.initial(
    List<InitialAccrualRequest> initialAccruals,
  ) : this(initialAccruals: initialAccruals);

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{};
    if (accruals != null) {
      json['accruals'] = accruals!.map((e) => e.toJson()).toList();
    }
    if (initialAccruals != null) {
      json['initialAccruals'] = initialAccruals!
          .map((e) => e.toJson())
          .toList();
    }
    if (totalLeave != null) json['totalLeave'] = totalLeave;
    if (usedLeave != null) json['usedLeave'] = usedLeave;
    return json;
  }

  /// [LeaveType] 별로 최초 발생분을 만드는 편의 생성자
  static LeaveBalanceResetRequest splitInitial({
    required double monthlyTotal,
    required double monthlyUsed,
    required double annualTotal,
    required double annualUsed,
  }) {
    return LeaveBalanceResetRequest.initial([
      InitialAccrualRequest(
        leaveType: LeaveType.monthly,
        totalLeave: monthlyTotal,
        usedLeave: monthlyUsed,
      ),
      InitialAccrualRequest(
        leaveType: LeaveType.annual,
        totalLeave: annualTotal,
        usedLeave: annualUsed,
      ),
    ]);
  }
}

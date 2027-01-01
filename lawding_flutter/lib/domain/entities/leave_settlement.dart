/// 퇴사 정산 비교(GET /v1/users/leave-settlement)의 발생 항목 1건
class LeaveSettlementItem {
  /// MONTHLY · PRORATED · ANNUAL
  final String kind;
  final String label;
  final int serviceYears;
  final String startDate;
  final String endDate;
  final double days;

  const LeaveSettlementItem({
    required this.kind,
    required this.label,
    required this.serviceYears,
    required this.startDate,
    required this.endDate,
    required this.days,
  });
}

/// 「퇴사할 때 내 연차수당 챙기기」 — 입사일 기준 vs 회계연도 기준 발생 연차 비교(참고용)
class LeaveSettlement {
  final String hireDate;
  final String resignDate;
  final int fiscalYearStartMonth;

  /// HIRE_DATE · FISCAL_YEAR · null
  final String? policyBasis;
  final double hireDateTotalDays;
  final double fiscalYearTotalDays;

  /// 입사일 기준 − 회계연도 기준 (양수면 입사일 기준이 더 많음)
  final double gapDays;

  /// HIRE_DATE · FISCAL_YEAR · SAME
  final String recommendedBasis;
  final List<LeaveSettlementItem> hireDateBreakdown;
  final List<LeaveSettlementItem> fiscalYearBreakdown;
  final String notice;

  const LeaveSettlement({
    required this.hireDate,
    required this.resignDate,
    required this.fiscalYearStartMonth,
    this.policyBasis,
    required this.hireDateTotalDays,
    required this.fiscalYearTotalDays,
    required this.gapDays,
    required this.recommendedBasis,
    this.hireDateBreakdown = const [],
    this.fiscalYearBreakdown = const [],
    this.notice = '',
  });
}

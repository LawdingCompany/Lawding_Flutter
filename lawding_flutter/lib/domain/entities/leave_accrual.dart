/// 연차 구분 — 월차(MONTHLY)·연차(ANNUAL)
enum LeaveType {
  monthly('MONTHLY', '월차'),
  annual('ANNUAL', '연차');

  const LeaveType(this.apiValue, this.label);

  final String apiValue;

  /// 화면 표시명(「월차」·「연차」)
  final String label;

  static LeaveType? fromApi(String? value) {
    if (value == null) return null;
    final code = value.trim().toUpperCase();
    for (final type in values) {
      if (type.apiValue == code) return type;
    }
    return null;
  }
}

/// 발생분 부여 방식 — 최초 입력·자동 지급·수동 조정
enum LeaveGrantType {
  initial('INITIAL', '최초 입력'),
  batch('BATCH', '자동 지급'),
  manual('MANUAL', '수동 조정');

  const LeaveGrantType(this.apiValue, this.label);

  final String apiValue;

  /// 표시명(대시보드 「발생 내역」 지급 열)
  final String label;

  static LeaveGrantType? fromApi(String? value) {
    if (value == null) return null;
    final code = value.trim().toUpperCase();
    for (final type in values) {
      if (type.apiValue == code) return type;
    }
    return null;
  }
}

/// 연차일수 재설정 화면의 발생분 1건(모두 분 단위)
class LeaveAccrualItem {
  final int accrualId;
  final LeaveType leaveType;
  final LeaveGrantType? grantType;
  final String sourceKey;
  final String startDate;
  final String endDate;

  /// 실제 적용되는 만료일 — 회계연도 월차 만료일 옵션 ON 이면 [fiscalYearEndDate], 아니면 [endDate]
  final String? effectiveEndDate;

  /// 회계연도 기준 월차(M) 행의 회계연도 말일 — 없으면 null
  final String? fiscalYearEndDate;
  final int? serviceYears;
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int deductedLeaveMinutes;
  final int remainingLeaveMinutes;

  const LeaveAccrualItem({
    required this.accrualId,
    required this.leaveType,
    this.grantType,
    this.sourceKey = '',
    required this.startDate,
    required this.endDate,
    this.effectiveEndDate,
    this.fiscalYearEndDate,
    this.serviceYears,
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    this.deductedLeaveMinutes = 0,
    required this.remainingLeaveMinutes,
  });

  /// 실제 적용 만료일(없으면 기간 종료일)
  String get appliedEndDate => effectiveEndDate ?? endDate;

  LeaveAccrualItem copyWith({String? effectiveEndDate}) {
    return LeaveAccrualItem(
      accrualId: accrualId,
      leaveType: leaveType,
      grantType: grantType,
      sourceKey: sourceKey,
      startDate: startDate,
      endDate: endDate,
      effectiveEndDate: effectiveEndDate ?? this.effectiveEndDate,
      fiscalYearEndDate: fiscalYearEndDate,
      serviceYears: serviceYears,
      totalLeaveMinutes: totalLeaveMinutes,
      usedLeaveMinutes: usedLeaveMinutes,
      deductedLeaveMinutes: deductedLeaveMinutes,
      remainingLeaveMinutes: remainingLeaveMinutes,
    );
  }
}

/// `GET /v1/users/leave-yearly-balance/accruals` 응답
class LeaveAccrualList {
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int deductedLeaveMinutes;
  final double avgDailyWorkHours;
  final String periodStartDate;
  final String periodEndDate;
  final List<LeaveAccrualItem> accruals;

  /// 회계연도 월차 만료일 옵션 사용 중 여부
  final bool useFiscalYearMonthlyExpiry;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const LeaveAccrualList({
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    this.deductedLeaveMinutes = 0,
    required this.avgDailyWorkHours,
    required this.periodStartDate,
    required this.periodEndDate,
    required this.accruals,
    this.useFiscalYearMonthlyExpiry = false,
    this.leaveSetupRequired = false,
  });
}

/// 도래 확인·입력 팝업의 미확인 배치 자동 생성 연차 1건
class PendingAccrualItem {
  final int accrualId;
  final String startDate;
  final String endDate;
  final int? serviceYears;

  /// 배치가 계산해 넣은 발생량의 일수 환산 예상치(하루 평균 근무시간 기준)
  final double calculatedDays;

  /// 배치가 계산해 넣은 발생량(분)
  final int calculatedMinutes;

  /// 이 발생분에서 캘린더 일정으로 이미 차감된 양(분) — 이보다 적게는 입력할 수 없다
  final int deductedLeaveMinutes;
  final double? avgDailyWorkHours;

  const PendingAccrualItem({
    required this.accrualId,
    required this.startDate,
    required this.endDate,
    this.serviceYears,
    required this.calculatedDays,
    required this.calculatedMinutes,
    this.deductedLeaveMinutes = 0,
    this.avgDailyWorkHours,
  });
}

/// `GET /v1/users/leave-yearly-balance/pending-accruals` 응답
class PendingAccrualList {
  final double? avgDailyWorkHours;
  final int pendingCount;
  final List<PendingAccrualItem> pendingAccruals;

  const PendingAccrualList({
    this.avgDailyWorkHours,
    required this.pendingCount,
    required this.pendingAccruals,
  });

  bool get isEmpty => pendingAccruals.isEmpty;

  PendingAccrualList copyWith({
    double? avgDailyWorkHours,
    int? pendingCount,
    List<PendingAccrualItem>? pendingAccruals,
  }) {
    return PendingAccrualList(
      avgDailyWorkHours: avgDailyWorkHours ?? this.avgDailyWorkHours,
      pendingCount: pendingCount ?? this.pendingCount,
      pendingAccruals: pendingAccruals ?? this.pendingAccruals,
    );
  }
}

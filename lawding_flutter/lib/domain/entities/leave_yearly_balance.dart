class LeaveYearlyBalance {
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int totalLeaveMinutes;
  final double avgDailyWorkHours;

  /// 연차 기간 시작일("YYYY-MM-DD") — 캘린더 「남은 연차」 카드의 사용기간 표시에 쓴다
  final String startDate;

  /// 연차 기간 종료일("YYYY-MM-DD")
  final String endDate;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const LeaveYearlyBalance({
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    required this.totalLeaveMinutes,
    required this.avgDailyWorkHours,
    this.startDate = '',
    this.endDate = '',
    this.leaveSetupRequired = false,
  });

  LeaveYearlyBalance copyWith({
    int? usedLeaveMinutes,
    int? remainingLeaveMinutes,
    int? totalLeaveMinutes,
    double? avgDailyWorkHours,
    String? startDate,
    String? endDate,
    bool? leaveSetupRequired,
  }) {
    return LeaveYearlyBalance(
      usedLeaveMinutes: usedLeaveMinutes ?? this.usedLeaveMinutes,
      remainingLeaveMinutes: remainingLeaveMinutes ?? this.remainingLeaveMinutes,
      totalLeaveMinutes: totalLeaveMinutes ?? this.totalLeaveMinutes,
      avgDailyWorkHours: avgDailyWorkHours ?? this.avgDailyWorkHours,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      leaveSetupRequired: leaveSetupRequired ?? this.leaveSetupRequired,
    );
  }

  double get remainingLeaveHours => remainingLeaveMinutes / 60;

  double get remainingLeaveDays =>
      avgDailyWorkHours > 0 ? remainingLeaveHours / avgDailyWorkHours : 0;
}

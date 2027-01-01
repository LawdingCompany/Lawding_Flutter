class LeaveYearlyBalance {
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int totalLeaveMinutes;
  final double avgDailyWorkHours;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const LeaveYearlyBalance({
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    required this.totalLeaveMinutes,
    required this.avgDailyWorkHours,
    this.leaveSetupRequired = false,
  });

  double get remainingLeaveHours => remainingLeaveMinutes / 60;

  double get remainingLeaveDays =>
      avgDailyWorkHours > 0 ? remainingLeaveHours / avgDailyWorkHours : 0;
}

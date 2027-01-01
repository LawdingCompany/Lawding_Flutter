import '../../domain/entities/leave_yearly_balance.dart';

class LeaveYearlyBalanceResponse {
  /// `leaveSetupRequired` 상태(발생분 0건)에서는 서버가 id 를 null 로 준다
  final int? id;
  final int userId;
  final String startDate;
  final String endDate;
  final int weeklyWorkingDays;
  final double avgDailyWorkHours;
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final bool isFinalized;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const LeaveYearlyBalanceResponse({
    required this.id,
    required this.userId,
    required this.startDate,
    required this.endDate,
    required this.weeklyWorkingDays,
    required this.avgDailyWorkHours,
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    required this.isFinalized,
    this.leaveSetupRequired = false,
  });

  factory LeaveYearlyBalanceResponse.fromJson(Map<String, dynamic> json) {
    return LeaveYearlyBalanceResponse(
      id: (json['id'] as num?)?.toInt(),
      userId: (json['userId'] as num?)?.toInt() ?? 0,
      startDate: json['startDate'] as String? ?? '',
      endDate: json['endDate'] as String? ?? '',
      weeklyWorkingDays: (json['weeklyWorkingDays'] as num?)?.toInt() ?? 0,
      avgDailyWorkHours: (json['avgDailyWorkHours'] as num?)?.toDouble() ?? 8.0,
      totalLeaveMinutes: (json['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
      usedLeaveMinutes: (json['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
      remainingLeaveMinutes:
          (json['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
      isFinalized: json['isFinalized'] as bool? ?? false,
      leaveSetupRequired: json['leaveSetupRequired'] as bool? ?? false,
    );
  }

  LeaveYearlyBalance toDomain() => LeaveYearlyBalance(
        usedLeaveMinutes: usedLeaveMinutes,
        remainingLeaveMinutes: remainingLeaveMinutes,
        totalLeaveMinutes: totalLeaveMinutes,
        avgDailyWorkHours: avgDailyWorkHours,
        startDate: startDate,
        endDate: endDate,
        leaveSetupRequired: leaveSetupRequired,
      );
}

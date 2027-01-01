import '../../domain/entities/event_color_code.dart';
import '../../domain/entities/leave_accrual.dart';
import '../../domain/entities/leave_dashboard.dart';
import '../calendar/leave_accrual_response.dart';

class RecentLeaveUsageResponse {
  final String startDatetime;
  final String endDatetime;
  final int usedLeaveMinutes;

  /// 그 연차 일정의 색 — null 이면 미지정(연차 기본색 BLUE)
  final EventColorCode? color;

  const RecentLeaveUsageResponse({
    required this.startDatetime,
    required this.endDatetime,
    required this.usedLeaveMinutes,
    this.color,
  });

  factory RecentLeaveUsageResponse.fromJson(Map<String, dynamic> json) {
    return RecentLeaveUsageResponse(
      startDatetime: json['startDatetime'] as String? ?? '',
      endDatetime: json['endDatetime'] as String? ?? '',
      usedLeaveMinutes: (json['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
      color: EventColorCode.fromApi(json['color']),
    );
  }

  RecentLeaveUsage toDomain() => RecentLeaveUsage(
    startDatetime: startDatetime,
    endDatetime: endDatetime,
    usedLeaveMinutes: usedLeaveMinutes,
    color: color,
  );
}

/// 대시보드의 월차/연차 구분 1개
class LeaveBalanceGroupResponse {
  final LeaveType leaveType;
  final String periodStartDate;
  final String periodEndDate;
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int expiringLeaveMinutes;
  final String? expiringDate;
  final String? nextAccrualDate;
  final List<LeaveAccrualItemResponse> accruals;

  const LeaveBalanceGroupResponse({
    required this.leaveType,
    required this.periodStartDate,
    required this.periodEndDate,
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    this.expiringLeaveMinutes = 0,
    this.expiringDate,
    this.nextAccrualDate,
    this.accruals = const [],
  });

  factory LeaveBalanceGroupResponse.fromJson(Map<String, dynamic> json) {
    final rawAccruals = json['accruals'];
    return LeaveBalanceGroupResponse(
      leaveType: LeaveType.fromApi(json['leaveType'] as String?) ?? LeaveType.annual,
      periodStartDate: json['periodStartDate'] as String? ?? '',
      periodEndDate: json['periodEndDate'] as String? ?? '',
      totalLeaveMinutes: (json['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
      usedLeaveMinutes: (json['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
      remainingLeaveMinutes: (json['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
      expiringLeaveMinutes: (json['expiringLeaveMinutes'] as num?)?.toInt() ?? 0,
      expiringDate: json['expiringDate'] as String?,
      nextAccrualDate: json['nextAccrualDate'] as String?,
      accruals: rawAccruals is List
          ? rawAccruals
                .whereType<Map<String, dynamic>>()
                .map(LeaveAccrualItemResponse.fromJson)
                .toList()
          : const [],
    );
  }

  LeaveBalanceGroup toDomain() => LeaveBalanceGroup(
    leaveType: leaveType,
    periodStartDate: periodStartDate,
    periodEndDate: periodEndDate,
    totalLeaveMinutes: totalLeaveMinutes,
    usedLeaveMinutes: usedLeaveMinutes,
    remainingLeaveMinutes: remainingLeaveMinutes,
    expiringLeaveMinutes: expiringLeaveMinutes,
    expiringDate: expiringDate,
    nextAccrualDate: nextAccrualDate,
    accruals: accruals.map((e) => e.toDomain()).toList(),
  );
}

class LeaveDashboardResponse {
  final int remainingLeaveMinutes;
  final double avgDailyWorkHours;
  final int totalLeaveMinutes;
  final String nextLeaveAccrualDate;
  final int expiringLeaveMinutes;
  final String leavePeriodStartDate;
  final String leavePeriodEndDate;
  final List<RecentLeaveUsageResponse> recentLeaveUsages;

  final int leaveAccrualBasis;
  final int? fiscalYearBaseMonth;
  final String? expiringLeaveDate;
  final List<LeaveBalanceGroupResponse> leaveGroups;
  final bool useFiscalYearMonthlyExpiry;
  final bool leaveSetupRequired;

  const LeaveDashboardResponse({
    required this.remainingLeaveMinutes,
    required this.avgDailyWorkHours,
    required this.totalLeaveMinutes,
    required this.nextLeaveAccrualDate,
    required this.expiringLeaveMinutes,
    required this.leavePeriodStartDate,
    required this.leavePeriodEndDate,
    required this.recentLeaveUsages,
    this.leaveAccrualBasis = 1,
    this.fiscalYearBaseMonth,
    this.expiringLeaveDate,
    this.leaveGroups = const [],
    this.useFiscalYearMonthlyExpiry = false,
    this.leaveSetupRequired = false,
  });

  factory LeaveDashboardResponse.fromJson(Map<String, dynamic> json) {
    final rawRecent = json['recentLeaveUsages'];
    final rawGroups = json['leaveGroups'];
    return LeaveDashboardResponse(
      remainingLeaveMinutes: (json['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
      avgDailyWorkHours: (json['avgDailyWorkHours'] as num?)?.toDouble() ?? 8.0,
      totalLeaveMinutes: (json['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
      nextLeaveAccrualDate: json['nextLeaveAccrualDate'] as String? ?? '',
      expiringLeaveMinutes: (json['expiringLeaveMinutes'] as num?)?.toInt() ?? 0,
      leavePeriodStartDate: json['leavePeriodStartDate'] as String? ?? '',
      leavePeriodEndDate: json['leavePeriodEndDate'] as String? ?? '',
      recentLeaveUsages: rawRecent is List
          ? rawRecent
                .whereType<Map<String, dynamic>>()
                .map(RecentLeaveUsageResponse.fromJson)
                .toList()
          : const [],
      leaveAccrualBasis: (json['leaveAccrualBasis'] as num?)?.toInt() ?? 1,
      fiscalYearBaseMonth: (json['fiscalYearBaseMonth'] as num?)?.toInt(),
      expiringLeaveDate: json['expiringLeaveDate'] as String?,
      leaveGroups: rawGroups is List
          ? rawGroups
                .whereType<Map<String, dynamic>>()
                .map(LeaveBalanceGroupResponse.fromJson)
                .toList()
          : const [],
      useFiscalYearMonthlyExpiry:
          json['useFiscalYearMonthlyExpiry'] as bool? ?? false,
      leaveSetupRequired: json['leaveSetupRequired'] as bool? ?? false,
    );
  }

  LeaveDashboard toDomain() => LeaveDashboard(
    remainingLeaveMinutes: remainingLeaveMinutes,
    avgDailyWorkHours: avgDailyWorkHours,
    totalLeaveMinutes: totalLeaveMinutes,
    nextLeaveAccrualDate: nextLeaveAccrualDate,
    expiringLeaveMinutes: expiringLeaveMinutes,
    leavePeriodStartDate: leavePeriodStartDate,
    leavePeriodEndDate: leavePeriodEndDate,
    recentLeaveUsages: recentLeaveUsages.map((e) => e.toDomain()).toList(),
    leaveAccrualBasis: leaveAccrualBasis,
    fiscalYearBaseMonth: fiscalYearBaseMonth,
    expiringLeaveDate: expiringLeaveDate,
    leaveGroups: leaveGroups.map((e) => e.toDomain()).toList(),
    useFiscalYearMonthlyExpiry: useFiscalYearMonthlyExpiry,
    leaveSetupRequired: leaveSetupRequired,
  );
}

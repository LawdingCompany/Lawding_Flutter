import 'event_color_code.dart';
import 'leave_accrual.dart';

class RecentLeaveUsage {
  final String startDatetime; // "YYYY-MM-DDTHH:MM:SS"
  final String endDatetime;
  final int usedLeaveMinutes;

  /// 그 연차 일정의 색 — null 이면 미지정(연차 기본색 BLUE)
  final EventColorCode? color;

  const RecentLeaveUsage({
    required this.startDatetime,
    required this.endDatetime,
    required this.usedLeaveMinutes,
    this.color,
  });
}

/// 대시보드의 월차/연차 구분 1개(모두 분 단위)
class LeaveBalanceGroup {
  final LeaveType leaveType;
  final String periodStartDate;
  final String periodEndDate;
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int expiringLeaveMinutes;
  final String? expiringDate;
  final String? nextAccrualDate;
  final List<LeaveAccrualItem> accruals;

  const LeaveBalanceGroup({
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

  /// 화면에 카드를 그릴 대상인지 — 발생분이 있는 구분만 내려온다
  bool get hasAccruals => accruals.isNotEmpty;

  LeaveBalanceGroup copyWith({
    String? periodStartDate,
    String? periodEndDate,
    String? expiringDate,
    bool clearExpiringDate = false,
    int? expiringLeaveMinutes,
    int? remainingLeaveMinutes,
    List<LeaveAccrualItem>? accruals,
  }) {
    return LeaveBalanceGroup(
      leaveType: leaveType,
      periodStartDate: periodStartDate ?? this.periodStartDate,
      periodEndDate: periodEndDate ?? this.periodEndDate,
      totalLeaveMinutes: totalLeaveMinutes,
      usedLeaveMinutes: usedLeaveMinutes,
      remainingLeaveMinutes:
          remainingLeaveMinutes ?? this.remainingLeaveMinutes,
      expiringLeaveMinutes: expiringLeaveMinutes ?? this.expiringLeaveMinutes,
      expiringDate:
          clearExpiringDate ? null : (expiringDate ?? this.expiringDate),
      nextAccrualDate: nextAccrualDate,
      accruals: accruals ?? this.accruals,
    );
  }
}

class LeaveDashboard {
  final int remainingLeaveMinutes;
  final double avgDailyWorkHours;
  final int totalLeaveMinutes;
  final String nextLeaveAccrualDate; // "YYYY-MM-DD"
  final int expiringLeaveMinutes;
  final String leavePeriodStartDate; // "YYYY-MM-DD"
  final String leavePeriodEndDate; // "YYYY-MM-DD"
  final List<RecentLeaveUsage> recentLeaveUsages;

  /// 연차 산정 기준 — 1 입사일 기준, 2 회계연도 기준
  final int leaveAccrualBasis;

  /// 회계연도 기준일 때 회계연도 시작 월
  final int? fiscalYearBaseMonth;

  /// 만료 예정 연차가 만료되는 날짜(남은 양이 있는 발생분 중 가장 이른 만료일)
  final String? expiringLeaveDate;

  /// 월차(MONTHLY)·연차(ANNUAL) 구분별 현황 — 발생분이 있는 구분만 내려온다
  final List<LeaveBalanceGroup> leaveGroups;

  /// 회계연도 월차 만료일 옵션 사용 중 여부
  final bool useFiscalYearMonthlyExpiry;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태 — 합계는 모두 0이다
  final bool leaveSetupRequired;

  const LeaveDashboard({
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

  LeaveDashboard copyWith({
    int? remainingLeaveMinutes,
    double? avgDailyWorkHours,
    int? totalLeaveMinutes,
    int? expiringLeaveMinutes,
    String? expiringLeaveDate,
    bool clearExpiringLeaveDate = false,
    List<LeaveBalanceGroup>? leaveGroups,
    bool? useFiscalYearMonthlyExpiry,
  }) {
    return LeaveDashboard(
      remainingLeaveMinutes: remainingLeaveMinutes ?? this.remainingLeaveMinutes,
      avgDailyWorkHours: avgDailyWorkHours ?? this.avgDailyWorkHours,
      totalLeaveMinutes: totalLeaveMinutes ?? this.totalLeaveMinutes,
      nextLeaveAccrualDate: nextLeaveAccrualDate,
      expiringLeaveMinutes: expiringLeaveMinutes ?? this.expiringLeaveMinutes,
      leavePeriodStartDate: leavePeriodStartDate,
      leavePeriodEndDate: leavePeriodEndDate,
      recentLeaveUsages: recentLeaveUsages,
      leaveAccrualBasis: leaveAccrualBasis,
      fiscalYearBaseMonth: fiscalYearBaseMonth,
      expiringLeaveDate: clearExpiringLeaveDate
          ? null
          : (expiringLeaveDate ?? this.expiringLeaveDate),
      leaveGroups: leaveGroups ?? this.leaveGroups,
      useFiscalYearMonthlyExpiry:
          useFiscalYearMonthlyExpiry ?? this.useFiscalYearMonthlyExpiry,
      leaveSetupRequired: leaveSetupRequired,
    );
  }
}

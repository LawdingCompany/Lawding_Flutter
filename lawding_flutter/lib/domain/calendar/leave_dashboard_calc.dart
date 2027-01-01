import '../entities/leave_accrual.dart';
import '../entities/leave_dashboard.dart';

/// 웹 `pages/CalendarPage/leaveDashboard.ts` 1:1 이식 —
/// 대시보드의 「사용 가능 기간」과 월차 만료일 ON/OFF 낙관적 반영 계산.
///
///  · 대시보드의 `leavePeriodStartDate`/`leavePeriodEndDate`(서버)는 산정 기준의 현재 기간이라
///    월차 만료일 옵션(회계연도 말일까지)이나 함께 남아 있는 연차 발생분의 실제 만료일을 반영하지 못한다.
///  · 그래서 「총 발생 연차」 등에 보여 줄 사용 가능 기간은 지금 유효한 발생분의
///    가장 이른 발생일 ~ 가장 늦은 적용 만료일(effectiveEndDate)로 화면에서 계산한다.

/// 발생분의 실제 적용 만료일 — 있으면 effectiveEndDate, 없으면 법정 만료일(endDate)
String effectiveEndOf(LeaveAccrualItem accrual) =>
    accrual.effectiveEndDate ?? accrual.endDate;

/// 지금 유효한 발생분 전체의 사용 가능 기간 — 가장 이른 발생일 ~ 가장 늦은 적용 만료일
LeavePeriodRange? resolveLeavePeriod(LeaveDashboard? data) {
  if (data == null) return null;
  String? start;
  String? end;
  for (final group in data.leaveGroups) {
    for (final accrual in group.accruals) {
      if (start == null || accrual.startDate.compareTo(start) < 0) {
        start = accrual.startDate;
      }
      final e = effectiveEndOf(accrual);
      if (end == null || e.compareTo(end) > 0) end = e;
    }
  }
  if (start != null && end != null) {
    return LeavePeriodRange(start: start, end: end);
  }
  if (data.leavePeriodStartDate.isNotEmpty &&
      data.leavePeriodEndDate.isNotEmpty) {
    return LeavePeriodRange(
      start: data.leavePeriodStartDate,
      end: data.leavePeriodEndDate,
    );
  }
  return null;
}

/// 사용 가능 기간 — 발생일 ~ 적용 만료일
class LeavePeriodRange {
  final String start;
  final String end;

  const LeavePeriodRange({required this.start, required this.end});
}

/// 월차 만료일 ON/OFF 를 대시보드 데이터에 로컬에서 즉시 반영한다(서버 PATCH 와 같은 규칙).
///
///  · 회계연도 기준 사용자의 월차(M) 발생분만 적용 만료일을 ON → 회계연도 말일(fiscalYearEndDate),
///    OFF → 법정 만료일(endDate)로 바꾼다. 연차(A) 발생분은 그대로다.
///  · 월차/연차 그룹의 기간·만료 예정, 전체 만료 예정(날짜·분)을 다시 계산한다.
LeaveDashboard withMonthlyExpiry(LeaveDashboard data, bool on) {
  if (data.useFiscalYearMonthlyExpiry == on) return data;

  final leaveGroups = data.leaveGroups.map((group) {
    final accruals = group.accruals.map((accrual) {
      if (group.leaveType != LeaveType.monthly ||
          accrual.fiscalYearEndDate == null) {
        return accrual;
      }
      return accrual.copyWith(
        effectiveEndDate: on ? accrual.fiscalYearEndDate : accrual.endDate,
      );
    }).toList();

    String? periodStartDate;
    for (final a in accruals) {
      if (periodStartDate == null || a.startDate.compareTo(periodStartDate) < 0) {
        periodStartDate = a.startDate;
      }
    }
    periodStartDate ??= group.periodStartDate;

    String? periodEndDate;
    for (final a in accruals) {
      final e = effectiveEndOf(a);
      if (periodEndDate == null || e.compareTo(periodEndDate) > 0) {
        periodEndDate = e;
      }
    }
    periodEndDate ??= group.periodEndDate;

    final remaining = accruals
        .where((a) => a.remainingLeaveMinutes > 0)
        .toList();
    final expiringDates = remaining.map(effectiveEndOf).toList()..sort();
    final expiringDate = expiringDates.isNotEmpty ? expiringDates.first : null;
    final expiringLeaveMinutes = expiringDate == null
        ? 0
        : remaining
              .where((a) => effectiveEndOf(a) == expiringDate)
              .fold<int>(0, (sum, a) => sum + a.remainingLeaveMinutes);

    return group.copyWith(
      accruals: accruals,
      periodStartDate: periodStartDate,
      periodEndDate: periodEndDate,
      expiringDate: expiringDate,
      clearExpiringDate: expiringDate == null,
      expiringLeaveMinutes: expiringLeaveMinutes,
    );
  }).toList();

  final allRemaining = leaveGroups
      .expand((g) => g.accruals)
      .where((a) => a.remainingLeaveMinutes > 0)
      .toList();
  final allDates = allRemaining.map(effectiveEndOf).toList()..sort();
  final expiringLeaveDate = allDates.isNotEmpty ? allDates.first : null;
  final expiringLeaveMinutes = expiringLeaveDate == null
      ? 0
      : allRemaining
            .where((a) => effectiveEndOf(a) == expiringLeaveDate)
            .fold<int>(0, (sum, a) => sum + a.remainingLeaveMinutes);

  return data.copyWith(
    leaveGroups: leaveGroups,
    expiringLeaveDate: expiringLeaveDate,
    clearExpiringLeaveDate: expiringLeaveDate == null,
    expiringLeaveMinutes: expiringLeaveMinutes,
    useFiscalYearMonthlyExpiry: on,
  );
}

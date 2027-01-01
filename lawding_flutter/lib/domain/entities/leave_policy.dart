import 'leave_policy_request.dart';
import 'leave_usage_type.dart';

class LeavePolicy {
  final int userId;
  final String acceptedAt; // ISO datetime
  final int leaveAccrualBasis; // 1: 입사일기준, 2: 회계연도기준
  final String hireDate; // "YYYY-MM-DD"
  final int? fiscalYearBaseMonth;
  final int companySize;
  final Map<String, WorkTimeSlot> workPattern; // "HH:mm:ss"
  final Map<String, WorkTimeSlot> breakTimePattern; // "HH:mm:ss"
  final LeaveUsageType? leaveUsageType; // 최소 연차 사용 단위

  /// 회계연도 월차 만료일 옵션 사용 중 여부 — true 이면 월차의 유효 만료일이 회계연도 말일이다
  final bool useFiscalYearMonthlyExpiry;

  const LeavePolicy({
    required this.userId,
    required this.acceptedAt,
    required this.leaveAccrualBasis,
    required this.hireDate,
    this.fiscalYearBaseMonth,
    required this.companySize,
    required this.workPattern,
    required this.breakTimePattern,
    this.leaveUsageType,
    this.useFiscalYearMonthlyExpiry = false,
  });

  LeavePolicy copyWith({
    String? acceptedAt,
    int? leaveAccrualBasis,
    String? hireDate,
    int? fiscalYearBaseMonth,
    int? companySize,
    Map<String, WorkTimeSlot>? workPattern,
    Map<String, WorkTimeSlot>? breakTimePattern,
    LeaveUsageType? leaveUsageType,
    bool? useFiscalYearMonthlyExpiry,
  }) {
    return LeavePolicy(
      userId: userId,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      leaveAccrualBasis: leaveAccrualBasis ?? this.leaveAccrualBasis,
      hireDate: hireDate ?? this.hireDate,
      fiscalYearBaseMonth: fiscalYearBaseMonth ?? this.fiscalYearBaseMonth,
      companySize: companySize ?? this.companySize,
      workPattern: workPattern ?? this.workPattern,
      breakTimePattern: breakTimePattern ?? this.breakTimePattern,
      leaveUsageType: leaveUsageType ?? this.leaveUsageType,
      useFiscalYearMonthlyExpiry:
          useFiscalYearMonthlyExpiry ?? this.useFiscalYearMonthlyExpiry,
    );
  }

  /// 하루 평균 순 근무시간(분): (근무시간 - 휴게시간) 평균
  int get dailyWorkMinutes {
    if (workPattern.isEmpty) return 480; // fallback 8시간

    int total = 0;
    for (final day in workPattern.keys) {
      final work = workPattern[day]!;
      final breakSlot = breakTimePattern[day];
      final workMin = _slotMinutes(work.start, work.end);
      final breakMin = breakSlot != null
          ? _slotMinutes(breakSlot.start, breakSlot.end)
          : 0;
      total += (workMin - breakMin).clamp(0, 1440);
    }
    return (total / workPattern.length).round();
  }

  /// "HH:mm" 또는 "HH:mm:ss" → 분 단위 변환
  static int _slotMinutes(String start, String end) {
    int parseTime(String t) {
      final parts = t.split(':');
      return int.parse(parts[0]) * 60 + int.parse(parts[1]);
    }
    return (parseTime(end) - parseTime(start)).clamp(0, 1440);
  }
}

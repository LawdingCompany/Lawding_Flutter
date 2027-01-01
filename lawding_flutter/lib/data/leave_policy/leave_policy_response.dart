import '../../domain/entities/leave_policy.dart';
import '../../domain/entities/leave_policy_request.dart';
import '../../domain/entities/leave_usage_type.dart';

class LeavePolicyResponse {
  final int userId;
  final String acceptedAt;
  final int leaveAccrualBasis;
  final String hireDate;
  final int? fiscalYearBaseMonth;
  final int? companySize;
  final Map<String, WorkTimeSlot> workPattern;
  final Map<String, WorkTimeSlot> breakTimePattern;
  final LeaveUsageType? leaveUsageType;

  /// 회계연도 월차 만료일 옵션 사용 중 여부
  final bool useFiscalYearMonthlyExpiry;

  const LeavePolicyResponse({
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

  factory LeavePolicyResponse.fromJson(Map<String, dynamic> json) {
    Map<String, WorkTimeSlot> parsePattern(Object? raw) {
      if (raw is! Map<String, dynamic>) return const {};
      return raw.map(
        (day, slot) {
          final s = slot is Map<String, dynamic> ? slot : const <String, dynamic>{};
          return MapEntry(
            day,
            WorkTimeSlot(
              start: s['start'] as String? ?? '00:00',
              end: s['end'] as String? ?? '00:00',
            ),
          );
        },
      );
    }

    return LeavePolicyResponse(
      // 필수 필드(userId·leaveAccrualBasis·hireDate)가 빠지면 예외 → 빈 값으로 PUT 하지 않도록 Failure 처리
      userId: (json['userId'] as num).toInt(),
      // 기존 사용자는 명세와 달리 null로 온다 (PUT에 쓰지 않는 값)
      acceptedAt: json['acceptedAt'] as String? ?? '',
      leaveAccrualBasis: (json['leaveAccrualBasis'] as num).toInt(),
      hireDate: json['hireDate'] as String,
      fiscalYearBaseMonth: (json['fiscalYearBaseMonth'] as num?)?.toInt(),
      companySize: (json['companySize'] as num?)?.toInt(),
      workPattern: parsePattern(json['workPattern']),
      breakTimePattern: parsePattern(json['breakTimePattern']),
      leaveUsageType: LeaveUsageType.fromApi(json['leaveUsageType'] as String?),
      useFiscalYearMonthlyExpiry:
          json['useFiscalYearMonthlyExpiry'] as bool? ?? false,
    );
  }

  LeavePolicy toDomain() => LeavePolicy(
    userId: userId,
    acceptedAt: acceptedAt,
    leaveAccrualBasis: leaveAccrualBasis,
    hireDate: hireDate,
    fiscalYearBaseMonth: fiscalYearBaseMonth,
    companySize: companySize ?? 0,
    workPattern: workPattern,
    breakTimePattern: breakTimePattern,
    leaveUsageType: leaveUsageType,
    useFiscalYearMonthlyExpiry: useFiscalYearMonthlyExpiry,
  );
}

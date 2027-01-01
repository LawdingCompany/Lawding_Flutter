import '../../domain/entities/leave_policy.dart';
import '../../domain/entities/leave_policy_request.dart';
import '../../domain/entities/leave_usage_type.dart';
import '../../domain/entities/leave_yearly_balance.dart';
import '../../domain/entities/user_me.dart';
import '../../domain/entities/user_profile.dart';

/// `GET /v1/users/me` 응답 DTO.
///
/// 신규 가입(온보딩 전) 사용자는 `leavePolicy` 가 null 일 수 있고,
/// 연차일수 미입력 상태에서는 `leaveBalance` 가 null 일 수 있다 → 예외로 던지지 않고 null 로 둔다.
class UserMeResponse {
  final UserProfile user;
  final LeavePolicy? leavePolicy;
  final LeaveYearlyBalance? leaveBalance;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const UserMeResponse({
    required this.user,
    required this.leavePolicy,
    required this.leaveBalance,
    this.leaveSetupRequired = false,
  });

  factory UserMeResponse.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    if (rawUser is! Map<String, dynamic>) {
      throw const FormatException('user_me: user field is null or invalid');
    }
    final rawPolicy = json['leavePolicy'];
    final rawBalance = json['leaveBalance'];
    final u = rawUser;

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

    LeavePolicy? policy;
    if (rawPolicy is Map<String, dynamic>) {
      final p = rawPolicy;
      policy = LeavePolicy(
        userId: (p['userId'] as num?)?.toInt() ?? 0,
        acceptedAt: p['acceptedAt'] as String? ?? '',
        leaveAccrualBasis: (p['leaveAccrualBasis'] as num?)?.toInt() ?? 1,
        hireDate: p['hireDate'] as String? ?? '',
        fiscalYearBaseMonth: (p['fiscalYearBaseMonth'] as num?)?.toInt(),
        companySize: (p['companySize'] as num?)?.toInt() ?? 0,
        workPattern: parsePattern(p['workPattern']),
        breakTimePattern: parsePattern(p['breakTimePattern']),
        leaveUsageType: LeaveUsageType.fromApi(p['leaveUsageType'] as String?),
        useFiscalYearMonthlyExpiry:
            p['useFiscalYearMonthlyExpiry'] as bool? ?? false,
      );
    }

    LeaveYearlyBalance? balance;
    if (rawBalance is Map<String, dynamic>) {
      final b = rawBalance;
      balance = LeaveYearlyBalance(
        usedLeaveMinutes: (b['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
        remainingLeaveMinutes:
            (b['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
        totalLeaveMinutes: (b['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
        avgDailyWorkHours:
            (b['avgDailyWorkHours'] as num?)?.toDouble() ?? 8.0,
        startDate: b['startDate'] as String? ?? '',
        endDate: b['endDate'] as String? ?? '',
        leaveSetupRequired: b['leaveSetupRequired'] as bool? ?? false,
      );
    }

    return UserMeResponse(
      user: UserProfile(
        id: (u['id'] as num?)?.toInt() ?? 0,
        username: u['username'] as String? ?? '',
        email: u['email'] as String? ?? '',
        provider: u['provider'] as String? ?? '',
        nickname: u['nickname'] as String? ?? '',
        onboardingCompleted: u['onboardingCompleted'] as bool? ?? false,
        deleted: u['deleted'] as bool? ?? false,
      ),
      leavePolicy: policy,
      leaveBalance: balance,
      leaveSetupRequired: json['leaveSetupRequired'] as bool? ?? false,
    );
  }

  UserMe toDomain() => UserMe(
    user: user,
    leavePolicy: leavePolicy,
    leaveBalance: leaveBalance,
    leaveSetupRequired: leaveSetupRequired,
  );
}

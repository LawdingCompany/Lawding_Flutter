import 'leave_yearly_balance.dart';
import 'leave_policy.dart';
import 'user_profile.dart';

class UserMe {
  final UserProfile user;

  /// 연차 정책 — 신규 가입(온보딩 전)이면 null
  final LeavePolicy? leavePolicy;

  /// 연차 잔여 — 정책이 없거나 연차일수 미입력이면 null 일 수 있다
  final LeaveYearlyBalance? leaveBalance;

  /// 정책은 있으나 유효한 연차 발생분이 0건인 "연차일수 미입력" 상태
  final bool leaveSetupRequired;

  const UserMe({
    required this.user,
    required this.leavePolicy,
    required this.leaveBalance,
    this.leaveSetupRequired = false,
  });

  /// 웹 `needsOnboarding = user != null && (user.onboardingCompleted === false || !policy)`
  bool get needsOnboarding => !user.onboardingCompleted || leavePolicy == null;
}

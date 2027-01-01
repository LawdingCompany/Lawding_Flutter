import '../core/result.dart';
import '../entities/user_me.dart';
import '../entities/user_profile.dart';
import '../../data/network/network_error.dart';

/// User Repository 인터페이스
abstract interface class UserRepository {
  /// 내 전체 정보 조회 (유저 + 연차 정책 + 연차 잔여)
  /// GET /v1/users/me?excludePendingAnnual=true
  /// — 아직 확인하지 않은 배치 자동 생성 연차를 잔액 합계에서 빼고 받는다(웹과 동일).
  Future<Result<UserMe, NetworkError>> getMe({
    bool excludePendingAnnual = true,
  });

  /// 닉네임 수정
  /// PATCH /v1/users/me/profile — 응답 `UserResponse` 로 내 정보를 국소 교체한다(웹과 동일)
  Future<Result<UserProfile?, NetworkError>> updateProfile({
    required String nickname,
  });

  /// 회원 탈퇴
  /// DELETE /v1/users/me/profile
  Future<Result<void, NetworkError>> deleteAccount();

  /// 남은 연차 분 수정
  /// PATCH /v1/users/leave-yearly-balance/remaining-minutes
  Future<Result<void, NetworkError>> updateRemainingLeaveMinutes({
    required int remainingLeaveMinutes,
  });
}

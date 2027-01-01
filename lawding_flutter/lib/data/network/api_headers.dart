/// 앱이 서버에 추가로 보내는 요청 헤더 이름과 옵트인 플래그.
class ApiHeaders {
  ApiHeaders._();

  /// 조용한 계산 호출(온보딩 자동·연차일수 재설정 자동)을 통계·이력에서 제외한다.
  /// 값은 `'true'`.
  static const String skipCalculationLog = 'X-Skip-Calculation-Log';

  /// 정책 수정(PUT /v1/users/leave-policy)에서 웹과 같은
  /// "재인증 확인 + 기존 연차 초기화" 흐름을 타게 하는 앱 옵트인 헤더.
  /// BE가 이 헤더를 인정하도록 배포되면 그대로 동작한다(기존 앱은 이 헤더를 보내지 않아 영향 없음).
  static const String policyResetFlow = 'X-Policy-Reset-Flow';

  /// 소셜 재인증 확인 토큰(1회성, 유효 5분)
  static const String reauthToken = 'X-Reauth-Token';

  /// 새 앱이 정책 변경 시 [policyResetFlow] 헤더를 붙일지 여부.
  /// BE 옵트인 지원이 라이브되면 이 상수만 켜면 된다(현재 기본 켜 둠 — 서버는 모르는 헤더를 무시한다).
  static const bool policyResetFlowOptIn = true;
}

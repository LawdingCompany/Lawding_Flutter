/// 일정 색상 코드 — 사용자가 일정별로 고를 수 있는 파스텔 8색(2027-01-01 확정).
///
/// 서버 `color` 는 null 일 수 있고(미지정) 그때는 종류별 기본색으로 보인다.
/// 연차 일정 기본색 = BLUE, 일반 일정 기본색 = VIOLET.
/// 실제 hex 팔레트는 `lib/shared/theme/event_colors.dart` 에 있다.
enum EventColorCode {
  blue('BLUE'),
  violet('VIOLET'),
  emerald('EMERALD'),
  amber('AMBER'),
  rose('ROSE'),
  teal('TEAL'),
  orange('ORANGE'),
  charcoal('CHARCOAL');

  const EventColorCode(this.apiValue);

  /// 서버·요청 JSON 에 실리는 값
  final String apiValue;

  /// 연차 일정 기본색
  static const EventColorCode defaultLeaveColor = EventColorCode.blue;

  /// 일반 일정 기본색
  static const EventColorCode defaultEventColor = EventColorCode.violet;

  /// 서버 color 값(문자열·null·누락)을 8색 코드로 정리한다.
  /// 앞뒤 공백·대소문자는 정규화하고, 허용한 8색이 아니면 null(미지정)을 돌려준다.
  static EventColorCode? fromApi(Object? value) {
    if (value is! String) return null;
    final code = value.trim().toUpperCase();
    if (code.isEmpty) return null;
    for (final color in values) {
      if (color.apiValue == code) return color;
    }
    return null;
  }

  /// 일정 종류(연차/일반)의 기본색
  static EventColorCode defaultFor({required bool isLeaveEvent}) =>
      isLeaveEvent ? defaultLeaveColor : defaultEventColor;

  /// 일정 하나의 표시 색 — 저장된 색이 있으면 그 색, 없으면 종류별 기본색
  static EventColorCode resolve({
    EventColorCode? color,
    required bool isLeaveEvent,
  }) => color ?? defaultFor(isLeaveEvent: isLeaveEvent);
}

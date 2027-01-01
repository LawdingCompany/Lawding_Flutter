import 'package:flutter/material.dart';

import '../../domain/entities/event_color_code.dart';

/// 일정 하나의 파스텔 색 사양 — 배경·글자·도트·테두리.
///
/// 웹 FE `pages/CalendarPage/eventColors.ts` 의 8색 확정 팔레트(2027-01-01)와 같은 값이다.
/// 막대 바·하루 칩·선택일 카드·등록/수정 모달 스와치·대시보드 최근 사용 도트가 모두 이 팔레트를 쓴다.
class EventColorSpec {
  final EventColorCode code;

  /// 한글 색 이름 — 스와치 선택 표시에 쓴다
  final String label;

  /// 칩·막대·카드 배경
  final Color bg;

  /// hover 배경(같은 파스텔 계열을 한 단계 진하게)
  final Color hoverBg;

  /// 글자색(진한 같은 계열)
  final Color text;

  /// 도트·선택 링 포인트 색
  final Color dot;

  /// 파스텔 배경 위에서 칩·카드를 구분하는 1px 선
  final Color line;

  const EventColorSpec({
    required this.code,
    required this.label,
    required this.bg,
    required this.hoverBg,
    required this.text,
    required this.dot,
    required this.line,
  });
}

class EventColors {
  EventColors._();

  /// 스와치·범례 표시 순서 — 파랑·보라 계열이 기본색이라 앞에 둔다
  static const List<EventColorCode> order = [
    EventColorCode.blue,
    EventColorCode.violet,
    EventColorCode.emerald,
    EventColorCode.amber,
    EventColorCode.rose,
    EventColorCode.teal,
    EventColorCode.orange,
    EventColorCode.charcoal,
  ];

  static const Map<EventColorCode, EventColorSpec> palette = {
    EventColorCode.blue: EventColorSpec(
      code: EventColorCode.blue,
      label: '블루',
      bg: Color(0xFFDBEAFE),
      hoverBg: Color(0xFFC7DDFD),
      text: Color(0xFF1D4ED8),
      dot: Color(0xFF3B82F6),
      line: Color(0xFFBBD5FB),
    ),
    EventColorCode.violet: EventColorSpec(
      code: EventColorCode.violet,
      label: '바이올렛',
      bg: Color(0xFFEFEAFF),
      hoverBg: Color(0xFFE2D8FF),
      text: Color(0xFF5A3FC9),
      dot: Color(0xFF7C5CFA),
      line: Color(0xFFD9CFF7),
    ),
    EventColorCode.emerald: EventColorSpec(
      code: EventColorCode.emerald,
      label: '에메랄드',
      bg: Color(0xFFD1FAE5),
      hoverBg: Color(0xFFB5F2D5),
      text: Color(0xFF047857),
      dot: Color(0xFF10B981),
      line: Color(0xFF9FEFCF),
    ),
    EventColorCode.amber: EventColorSpec(
      code: EventColorCode.amber,
      label: '앰버',
      bg: Color(0xFFFEF3C7),
      hoverBg: Color(0xFFFCE8A6),
      text: Color(0xFFB45309),
      dot: Color(0xFFF59E0B),
      line: Color(0xFFF9DE9A),
    ),
    EventColorCode.rose: EventColorSpec(
      code: EventColorCode.rose,
      label: '로즈',
      bg: Color(0xFFFFE4E6),
      hoverBg: Color(0xFFFFD0D5),
      text: Color(0xFFBE123C),
      dot: Color(0xFFF43F5E),
      line: Color(0xFFFFC2C9),
    ),
    EventColorCode.teal: EventColorSpec(
      code: EventColorCode.teal,
      label: '청록',
      bg: Color(0xFFCCFBF1),
      hoverBg: Color(0xFFB0F5E6),
      text: Color(0xFF0F766E),
      dot: Color(0xFF14B8A6),
      line: Color(0xFF97EEE0),
    ),
    EventColorCode.orange: EventColorSpec(
      code: EventColorCode.orange,
      label: '오렌지',
      bg: Color(0xFFFFEDD5),
      hoverBg: Color(0xFFFFDFB8),
      text: Color(0xFFC2410C),
      dot: Color(0xFFF97316),
      line: Color(0xFFFBD4AC),
    ),
    EventColorCode.charcoal: EventColorSpec(
      code: EventColorCode.charcoal,
      label: '차콜',
      bg: Color(0xFFE5E7EB),
      hoverBg: Color(0xFFD5D9DF),
      text: Color(0xFF1F2937),
      dot: Color(0xFF374151),
      line: Color(0xFFC9CED6),
    ),
  };

  /// 코드로 사양 조회
  static EventColorSpec of(EventColorCode code) => palette[code]!;

  /// 일정 종류(연차/일반)의 기본색 사양
  static EventColorSpec defaultFor({required bool isLeaveEvent}) =>
      of(EventColorCode.defaultFor(isLeaveEvent: isLeaveEvent));

  /// 저장된 색이 있으면 그 색, 없으면 종류별 기본색 사양
  static EventColorSpec resolve({
    EventColorCode? color,
    required bool isLeaveEvent,
  }) => of(EventColorCode.resolve(color: color, isLeaveEvent: isLeaveEvent));
}

import 'event_color_code.dart';

/// 캘린더 이벤트 도메인 엔티티
class CalendarEventEntity {
  final int id;
  final String title;
  final String description;
  final DateTime startDatetime;
  final DateTime endDatetime;
  final int usedLeaveMinutes;
  final bool isAllDay;
  final bool isLeaveEvent;

  /// 사용자가 고른 일정 색(파스텔 8색). null 이면 미지정 — 연차 BLUE, 일반 VIOLET 기본색
  final EventColorCode? color;

  const CalendarEventEntity({
    required this.id,
    required this.title,
    required this.description,
    required this.startDatetime,
    required this.endDatetime,
    required this.usedLeaveMinutes,
    required this.isAllDay,
    required this.isLeaveEvent,
    this.color,
  });

  /// 화면에 그릴 실제 색 — 저장된 색이 없으면 종류별 기본색
  EventColorCode get resolvedColor =>
      EventColorCode.resolve(color: color, isLeaveEvent: isLeaveEvent);
}

/// 일정 생성(POST /v1/calendar-events) 응답 — 서버가 저장한 id·제목·색
class CalendarEventCreated {
  final int id;
  final String title;
  final EventColorCode? color;

  const CalendarEventCreated({
    required this.id,
    required this.title,
    this.color,
  });
}

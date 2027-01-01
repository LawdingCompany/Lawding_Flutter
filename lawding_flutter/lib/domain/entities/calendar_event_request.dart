import 'event_color_code.dart';

/// 캘린더 이벤트 생성/수정 요청 모델
class CalendarEventRequest {
  final String title;
  final String description;
  final DateTime startDatetime;
  final DateTime endDatetime;
  final int usedLeaveMinutes;
  final bool isAllDay;
  final bool isLeaveEvent;

  /// 선택 필드 — null 이면 미지정(종류별 기본색). 허용값은 [EventColorCode] 8색
  final EventColorCode? color;

  const CalendarEventRequest({
    this.title = '',
    this.description = '',
    required this.startDatetime,
    required this.endDatetime,
    this.usedLeaveMinutes = 0,
    required this.isAllDay,
    required this.isLeaveEvent,
    this.color,
  });

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'description': description,
      'startDatetime': startDatetime.toIso8601String().replaceAll(RegExp(r'\.\d+'), ''),
      'endDatetime': endDatetime.toIso8601String().replaceAll(RegExp(r'\.\d+'), ''),
      'usedLeaveMinutes': usedLeaveMinutes,
      'isAllDay': isAllDay,
      'isLeaveEvent': isLeaveEvent,
      'color': color?.apiValue,
    };
  }
}

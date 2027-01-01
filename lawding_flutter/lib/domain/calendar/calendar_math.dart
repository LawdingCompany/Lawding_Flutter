import 'dart:math' as math;

import '../entities/calendar_event.dart';
import '../entities/leave_usage_type.dart';
import 'calendar_formatters.dart';

/// 웹 `pages/CalendarPage/calendarUtils.ts` 의 나머지 순수 함수를 1:1 로 옮긴 모음.
/// (Phase 2 의 `calendar_formatters.dart` 에 함께 두지 않은 캘린더 그리드·일정 계산용)
///
/// 여기 값·문구는 웹 실코드에서 그대로 추출했다 — 임의로 바꾸지 않는다.

/// 서버 LocalDateTime 문자열("2026-12-30T09:00:00") → 로컬 DateTime (UTC 변환 없이 벽시계 그대로)
DateTime parseLocalDateTime(String value) {
  final parts = value.split('T');
  final datePart = parts[0];
  final timePart = parts.length > 1 ? parts[1] : '00:00:00';
  final d = datePart.split('-');
  final t = timePart.split(':');
  final y = d.isNotEmpty ? int.tryParse(d[0]) ?? 1970 : 1970;
  final mo = d.length > 1 ? int.tryParse(d[1]) ?? 1 : 1;
  final da = d.length > 2 ? int.tryParse(d[2]) ?? 1 : 1;
  final hh = t.isNotEmpty ? int.tryParse(t[0]) ?? 0 : 0;
  final mm = t.length > 1 ? int.tryParse(t[1]) ?? 0 : 0;
  final ss = t.length > 2 ? int.tryParse(t[2]) ?? 0 : 0;
  return DateTime(y, mo, da, hh, mm, ss);
}

/// 날짜에 [days] 일을 더한다(시각은 0 으로).
DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

/// "2026.12.30"
String toYmdCompact(DateTime date) =>
    '${date.year}.${pad2(date.month)}.${pad2(date.day)}';

/// 일정이 해당 날짜(로컬 하루)에 걸쳐 있는지
bool eventOccursOnDay(CalendarEventEntity event, DateTime day) {
  final dayStart = startOfDay(day);
  final dayEnd = addDays(dayStart, 1);
  final start = startOfDay(event.startDatetime);
  final end = startOfDay(event.endDatetime);
  return start.isBefore(dayEnd) && !end.isBefore(dayStart);
}

/// 일정 기간 문구 — "12월 30일 (수) · 오전 9:00 ~ 오후 6:00" 형태
String eventRangeText(CalendarEventEntity event) {
  final start = event.startDatetime;
  final end = event.endDatetime;
  final sameDay = toYmd(start) == toYmd(end);
  if (event.isAllDay) {
    if (sameDay) return '${formatMonthDay(start)} · 종일';
    return '${formatMonthDay(start)} ~ ${formatMonthDay(end)} · 종일';
  }
  if (sameDay) {
    return '${formatMonthDay(start)} · ${formatTimeKo(start.hour, start.minute)} ~ ${formatTimeKo(end.hour, end.minute)}';
  }
  return '${formatMonthDay(start)} ${pad2(start.hour)}:${pad2(start.minute)} ~ ${formatMonthDay(end)} ${pad2(end.hour)}:${pad2(end.minute)}';
}

/// 분 → "1일 4시간 30분" (하루 근로시간 기준)
String formatLeaveDuration(int? minutes, double? avgDailyWorkHours) {
  final value = math.max(0, (minutes ?? 0).round());
  if (value == 0) return '0일';
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  final days = value ~/ dayMin;
  var rest = value - days * dayMin;
  final hours = rest ~/ 60;
  rest -= hours * 60;
  final parts = <String>[];
  if (days > 0) parts.add('$days일');
  if (hours > 0) parts.add('$hours시간');
  if (rest > 0) parts.add('$rest분');
  return parts.join(' ');
}

/// 분 → 일수(소수)
double minutesToDays(int minutes, double? avgDailyWorkHours) {
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  return minutes / dayMin;
}

/// 사용 단위(분). 시간 단위면 0(제한 없음)
int unitMinutesFor(LeaveUsageType? usageType, double? avgDailyWorkHours) {
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  switch (usageType) {
    case LeaveUsageType.quarterDay:
      return (dayMin * 0.25).round();
    case LeaveUsageType.halfDay:
      return (dayMin * 0.5).round();
    case LeaveUsageType.fullDay:
      return dayMin;
    case LeaveUsageType.hourly:
    case null:
      return 0;
  }
}

/// 한 달 그리드(일요일 시작) — 앞뒤 빈칸까지 포함한 날짜 목록(7의 배수)
List<DateTime> buildMonthGrid(int year, int month) {
  final first = DateTime(year, month, 1);
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final leading = first.weekday % 7; // 일요일 = 0
  final totalCells = ((leading + daysInMonth) / 7).ceil() * 7;
  final start = DateTime(year, month, 1 - leading);
  return List<DateTime>.generate(
    totalCells,
    (i) => DateTime(start.year, start.month, start.day + i),
  );
}

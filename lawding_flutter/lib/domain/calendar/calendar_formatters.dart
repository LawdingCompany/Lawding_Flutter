import 'dart:math' as math;

import '../entities/leave_usage_type.dart';

/// 웹 `pages/CalendarPage/calendarUtils.ts` 의 날짜·시간·숫자 포맷 함수를 1:1 로 옮긴 순수 Dart 모음.
/// (온보딩 7단계·WorkPatternEditor·사용한 연차 입력이 쓴다)
///
/// 여기 값·문구는 웹 실코드에서 그대로 추출했다 — 임의로 바꾸지 않는다.

/// 시/분 값 — 웹 `TimeValue`(`components/pickers.tsx`)
class TimeValue {
  final int h;
  final int m;

  const TimeValue(this.h, this.m);

  int get totalMinutes => h * 60 + m;

  TimeValue copyWith({int? h, int? m}) => TimeValue(h ?? this.h, m ?? this.m);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimeValue && other.h == h && other.m == m);

  @override
  int get hashCode => Object.hash(h, m);

  @override
  String toString() => '${pad2(h)}:${pad2(m)}';
}

String pad2(int n) => n.toString().padLeft(2, '0');

/// DateTime → "YYYY-MM-DD" (로컬 기준)
String toYmd(DateTime date) =>
    '${date.year}-${pad2(date.month)}-${pad2(date.day)}';

/// "YYYY-MM-DD" → 로컬 자정 DateTime (형식이 아니면 null)
DateTime? parseYmd(String? ymd) {
  if (ymd == null || ymd.isEmpty) return null;
  final parts = ymd.split('-');
  if (parts.length < 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

DateTime startOfDay(DateTime date) => DateTime(date.year, date.month, date.day);

/// 로컬 DateTime → 서버 LocalDateTime 문자열("YYYY-MM-DDTHH:mm:ss")
String toLocalDateTimeString(DateTime date) =>
    '${toYmd(date)}T${pad2(date.hour)}:${pad2(date.minute)}:${pad2(date.second)}';

/// "2026-12-30" → "2026.12.30"
String toDotDate(String ymd) => ymd.length >= 10
    ? ymd.substring(0, 10).replaceAll('-', '.')
    : ymd.replaceAll('-', '.');

const List<String> weekdayKoList = ['일', '월', '화', '수', '목', '금', '토'];

String weekdayKo(DateTime date) => weekdayKoList[date.weekday % 7];

/// "12월 30일 (수)"
String formatMonthDay(DateTime date) =>
    '${date.month}월 ${date.day}일 (${weekdayKo(date)})';

/// "2026년 12월 30일 (수)"
String formatFullDate(DateTime date) =>
    '${date.year}년 ${date.month}월 ${date.day}일 (${weekdayKo(date)})';

/// "2026년 12월"
String formatYearMonth(DateTime date) => '${date.year}년 ${date.month}월';

/// "오전 9:00" / "오후 1:30"
String formatTimeKo(int hours, int minutes) {
  final period = hours < 12 ? '오전' : '오후';
  final h12 = hours % 12 == 0 ? 12 : hours % 12;
  return '$period $h12:${pad2(minutes)}';
}

/// "09:00" 또는 "09:00:00" → TimeValue (형식이 아니면 fallback)
TimeValue parseHHMM(
  String? value, {
  TimeValue fallback = const TimeValue(9, 0),
}) {
  if (value == null || value.isEmpty) return fallback;
  final parts = value.split(':');
  if (parts.length < 2) return fallback;
  final hh = int.tryParse(parts[0]);
  final mm = int.tryParse(parts[1]);
  if (hh == null || mm == null) return fallback;
  return TimeValue(hh, mm);
}

String toHHMM(int h, int m) => '${pad2(h)}:${pad2(m)}';

String toHHMMSS(int h, int m) => '${pad2(h)}:${pad2(m)}:00';

/// 웹 DAY_KEYS — 일요일 시작
const List<String> dayKeys = [
  'SUNDAY',
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
];

const Map<String, String> dayLabels = {
  'SUNDAY': '일',
  'MONDAY': '월',
  'TUESDAY': '화',
  'WEDNESDAY': '수',
  'THURSDAY': '목',
  'FRIDAY': '금',
  'SATURDAY': '토',
};

/// 월~금 (일괄 적용 대상)
const List<String> weekdayKeys = [
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
];

/// 토·일 (주말 카드)
const List<String> weekendKeys = ['SATURDAY', 'SUNDAY'];

/* ─────────────────────────── 연차 시간 유틸 ─────────────────────────── */

double effectiveDayWorkHours(double? avgDailyWorkHours) {
  if (avgDailyWorkHours == null ||
      !avgDailyWorkHours.isFinite ||
      avgDailyWorkHours <= 0) {
    return 8;
  }
  return avgDailyWorkHours;
}

/// 하루 근무시간(분) — avgDailyWorkHours 가 없거나 0 이하면 8시간(480분) 기준
int dayMinutesOf(double? avgDailyWorkHours) =>
    (effectiveDayWorkHours(avgDailyWorkHours) * 60).round();

/// 일수 → 분(올림) — 서버 convertLeaveDaysToMinutesCeiling 과 같은 기준
int daysToMinutesCeil(double days, double? avgDailyWorkHours) {
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  final value = math.max(0.0, days) * dayMin;
  return (value - 1e-9).ceil();
}

/// 15 → "15", 15.25 → "15.25" (최대 [maxFractionDigits] 자리, 불필요한 0 제거)
String trimNumber(double value, [int maxFractionDigits = 3]) {
  if (!value.isFinite) return '0';
  var s = value.toStringAsFixed(maxFractionDigits);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  if (s == '-0') s = '0';
  return s;
}

/// 소수 셋째 자리 반올림 — 웹 `round3`
double round3(double value) => (value * 1000).round() / 1000;

/// 연차 사용 단위 라벨 (웹 `LEAVE_USAGE_TYPE_LABEL`)
const Map<LeaveUsageType, String> leaveUsageTypeLabel = {
  LeaveUsageType.fullDay: '연차 (1일)',
  LeaveUsageType.halfDay: '반차 (0.5일)',
  LeaveUsageType.quarterDay: '반반차 (0.25일)',
  LeaveUsageType.hourly: '시간 단위',
};

/// 연차 사용 단위 설명 (웹 `LEAVE_USAGE_TYPE_HINT`)
const Map<LeaveUsageType, String> leaveUsageTypeHint = {
  LeaveUsageType.fullDay: '하루 단위로 연차를 사용해요',
  LeaveUsageType.halfDay: '반차(0.5일) 단위로 사용해요',
  LeaveUsageType.quarterDay: '반반차(0.25일) 단위로 사용해요',
  LeaveUsageType.hourly: '시간 단위로 자유롭게 사용해요',
};

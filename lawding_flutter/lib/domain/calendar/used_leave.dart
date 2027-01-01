import '../entities/leave_usage_type.dart';
import 'calendar_formatters.dart';

/// 웹 `pages/CalendarPage/usedLeave.ts` 1:1 이식 — 온보딩 「사용한 연차」 입력.
///
/// 일수(days) 입력이 기본이고, 하루 평균 근로시간 기준 시간 환산을 함께 보여 준다.
///  · FULL_DAY(연차): 1일 단위
///  · HALF_DAY(반차): 0.5일 단위
///  · QUARTER_DAY(반반차): 0.25일 단위
///  · HOURLY(시간 단위): 0.25일 스테퍼 + 일수 직접 입력(예: 0.375일 = 3시간),
///    「시간으로 직접 입력」 모드에서는 시간·분으로 입력
///
/// 저장 값은 항상 일 단위 소수(최대 3자리)이며 서버가 avgDailyWorkHours 로 분 변환(올림)한다.

class UsedLeaveInput {
  final String days;
  final String hours;
  final String minutes;

  const UsedLeaveInput({required this.days, required this.hours, required this.minutes});

  UsedLeaveInput copyWith({String? days, String? hours, String? minutes}) =>
      UsedLeaveInput(
        days: days ?? this.days,
        hours: hours ?? this.hours,
        minutes: minutes ?? this.minutes,
      );
}

UsedLeaveInput emptyUsedLeaveInput() =>
    const UsedLeaveInput(days: '', hours: '', minutes: '');

enum UsedLeaveMode { days, hours }

class UsedQuickOption {
  final String label;
  final double days;

  const UsedQuickOption({required this.label, required this.days});
}

class UsedLeaveParsed {
  /// 일 단위 소수(최대 3자리) — 저장·총 연차 비교에 쓴다
  final double days;

  /// 하루 평균 근로시간 기준 분(환산)
  final int minutes;

  /// 유효성 오류 문구 (없으면 null)
  final String? error;

  /// 사용자가 무언가 입력했는지
  final bool entered;

  const UsedLeaveParsed({
    required this.days,
    required this.minutes,
    required this.error,
    required this.entered,
  });
}

/// 시간·분 문자열 쌍
class HoursMinutesText {
  final String hours;
  final String minutes;

  const HoursMinutesText({required this.hours, required this.minutes});
}

double usageUnitDays(LeaveUsageType? usageType) {
  if (usageType == LeaveUsageType.halfDay) return 0.5;
  if (usageType == LeaveUsageType.quarterDay) return 0.25;
  if (usageType == LeaveUsageType.fullDay) return 1;
  return 0;
}

/// 일수 입력칸 스테퍼 한 칸 — 시간 단위는 0.25일
double usageStepDays(LeaveUsageType? usageType) {
  if (usageType == null || usageType == LeaveUsageType.hourly) return 0.25;
  final unit = usageUnitDays(usageType);
  return unit == 0 ? 1 : unit;
}

String usageUnitTitle(LeaveUsageType? usageType) {
  switch (usageType) {
    case LeaveUsageType.fullDay:
      return '연차(1일) 단위';
    case LeaveUsageType.halfDay:
      return '반차(0.5일) 단위';
    case LeaveUsageType.quarterDay:
      return '반반차(0.25일) 단위';
    case LeaveUsageType.hourly:
    case null:
      return '시간(시·분) 단위';
  }
}

/// 단위가 맞지 않을 때 보여 줄 안내 문구
String usageUnitError(LeaveUsageType? usageType) {
  switch (usageType) {
    case LeaveUsageType.fullDay:
      return '연차(1일) 단위로 입력해 주세요. 예: 1, 2, 3';
    case LeaveUsageType.halfDay:
      return '반차(0.5일) 단위로 입력해 주세요. 예: 0.5, 1, 1.5';
    case LeaveUsageType.quarterDay:
      return '반반차(0.25일) 단위로 입력해 주세요. 예: 0.25, 0.5, 0.75, 1';
    case LeaveUsageType.hourly:
    case null:
      return '일수는 숫자로 입력해 주세요. 예: 0.375';
  }
}

/// 입력 방법 안내 (입력칸 아래 상시 노출)
String usageInputGuide(
  LeaveUsageType? usageType,
  double avgDailyWorkHours, [
  UsedLeaveMode mode = UsedLeaveMode.days,
]) {
  final avg = trimNumber(avgDailyWorkHours, 2);
  if (mode == UsedLeaveMode.hours &&
      (usageType == LeaveUsageType.hourly || usageType == null)) {
    return '시간과 분으로 입력하면 하루 평균 근로시간($avg시간) 기준 일수로 바꿔 함께 맞춰요.';
  }
  switch (usageType) {
    case LeaveUsageType.fullDay:
      return '일수로 입력해요. 1일 단위로 입력하고, 1일 = $avg시간이에요.';
    case LeaveUsageType.halfDay:
      return '일수로 입력해요. 반차(0.5일) 단위로 입력하고, 0.5일 = ${trimNumber(avgDailyWorkHours / 2, 2)}시간이에요.';
    case LeaveUsageType.quarterDay:
      return '일수로 입력해요. 반반차(0.25일) 단위로 입력하고, 0.25일 = ${trimNumber(avgDailyWorkHours / 4, 2)}시간이에요.';
    case LeaveUsageType.hourly:
    case null:
      return '사용한 연차일수를 입력해주세요. - 또는 +버튼으로 입력하거나, 0.375일 처럼 직접 입력할 수도 있어요.';
  }
}

/// 자주 쓰는 값 빠른 선택 칩
List<UsedQuickOption> usageQuickOptions(
  LeaveUsageType? usageType,
  double avgDailyWorkHours,
) {
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  switch (usageType) {
    case LeaveUsageType.fullDay:
      return const [
        UsedQuickOption(label: '1일', days: 1),
        UsedQuickOption(label: '2일', days: 2),
        UsedQuickOption(label: '3일', days: 3),
      ];
    case LeaveUsageType.halfDay:
      return const [
        UsedQuickOption(label: '반차 (0.5일)', days: 0.5),
        UsedQuickOption(label: '1일', days: 1),
        UsedQuickOption(label: '1.5일', days: 1.5),
      ];
    case LeaveUsageType.quarterDay:
      return const [
        UsedQuickOption(label: '반반차 (0.25일)', days: 0.25),
        UsedQuickOption(label: '반차 (0.5일)', days: 0.5),
        UsedQuickOption(label: '0.75일', days: 0.75),
        UsedQuickOption(label: '1일', days: 1),
      ];
    case LeaveUsageType.hourly:
    case null:
      return [
        UsedQuickOption(label: '1시간', days: 60 / dayMin),
        UsedQuickOption(label: '2시간', days: 120 / dayMin),
        UsedQuickOption(label: '4시간', days: 240 / dayMin),
        UsedQuickOption(
          label: '하루 (${trimNumber(avgDailyWorkHours, 2)}시간)',
          days: 1,
        ),
      ];
  }
}

/// 시간 단위에서 일(소수 3자리, 내림) 환산 — 서버 올림 변환과 곱하면 입력한 분이 그대로 나온다
double hourlyMinutesToDays(int minutes, double avgDailyWorkHours) {
  final dayMin = dayMinutesOf(avgDailyWorkHours);
  if (minutes <= 0 || dayMin <= 0) return 0;
  return (((minutes * 1000) / dayMin).floor()) / 1000;
}

/// 분 → "3시간" / "10시간" / "1시간 30분" (일 단위로 묶지 않고 총 시간으로 환산)
String formatTotalHoursText(int minutes) {
  final total = minutes < 0 ? 0 : minutes.round();
  if (total == 0) return '0시간';
  final h = total ~/ 60;
  final m = total % 60;
  final parts = <String>[];
  if (h > 0) parts.add('$h시간');
  if (m > 0) parts.add('$m분');
  return parts.join(' ');
}

/// 시간·분 입력값 → 일수 문자열 (소수 3자리, 내림) — 시간 입력을 일수 입력칸과 맞출 때
String daysTextFromHoursMinutes(
  String hoursRaw,
  String minutesRaw,
  double avgDailyWorkHours,
) {
  final hRaw = hoursRaw.trim();
  final mRaw = minutesRaw.trim();
  if (hRaw.isEmpty && mRaw.isEmpty) return '';
  final h = hRaw.isEmpty ? 0.0 : double.tryParse(hRaw);
  final m = mRaw.isEmpty ? 0.0 : double.tryParse(mRaw);
  if (h == null || m == null || !h.isFinite || !m.isFinite || h < 0 || m < 0) {
    return '';
  }
  if (h != h.truncateToDouble() || m != m.truncateToDouble() || m > 59) {
    return '';
  }
  final total = h.toInt() * 60 + m.toInt();
  if (total <= 0) return '0';
  return trimNumber(hourlyMinutesToDays(total, avgDailyWorkHours), 3);
}

/// 일수 입력값 → 시간·분 문자열 (서버 올림 규칙과 같은 분 기준) — 일수 입력을 시간 입력칸과 맞출 때
HoursMinutesText hoursMinutesTextFromDays(
  String daysRaw,
  double avgDailyWorkHours,
) {
  final raw = daysRaw.trim();
  if (raw.isEmpty) return const HoursMinutesText(hours: '', minutes: '');
  final n = double.tryParse(raw);
  if (n == null || !n.isFinite || n < 0) {
    return const HoursMinutesText(hours: '', minutes: '');
  }
  final total = daysToMinutesCeil((n * 1000).round() / 1000, avgDailyWorkHours);
  if (total <= 0) return const HoursMinutesText(hours: '0', minutes: '0');
  return HoursMinutesText(
    hours: '${total ~/ 60}',
    minutes: '${total % 60}',
  );
}

UsedLeaveParsed parseUsedLeave(
  UsedLeaveInput input,
  LeaveUsageType? usageType,
  double avgDailyWorkHours, [
  UsedLeaveMode mode = UsedLeaveMode.days,
]) {
  final isHourly = usageType == null || usageType == LeaveUsageType.hourly;

  // 시간·분 직접 입력 모드 (시간 단위일 때만)
  if (isHourly && mode == UsedLeaveMode.hours) {
    final hRaw = input.hours.trim();
    final mRaw = input.minutes.trim();
    final entered = hRaw.isNotEmpty || mRaw.isNotEmpty;
    final h = hRaw.isEmpty ? 0.0 : double.tryParse(hRaw);
    final m = mRaw.isEmpty ? 0.0 : double.tryParse(mRaw);
    if (h == null || m == null || !h.isFinite || !m.isFinite || h < 0 || m < 0) {
      return UsedLeaveParsed(
        days: 0,
        minutes: 0,
        error: '사용한 시간을 다시 확인해 주세요.',
        entered: entered,
      );
    }
    if (h != h.truncateToDouble() || m != m.truncateToDouble()) {
      return UsedLeaveParsed(
        days: 0,
        minutes: 0,
        error: '시간과 분은 숫자로 입력해 주세요.',
        entered: entered,
      );
    }
    if (m > 59) {
      return UsedLeaveParsed(
        days: 0,
        minutes: 0,
        error: '분은 0~59 사이로 입력해 주세요.',
        entered: entered,
      );
    }
    final totalMin = h.toInt() * 60 + m.toInt();
    return UsedLeaveParsed(
      days: hourlyMinutesToDays(totalMin, avgDailyWorkHours),
      minutes: totalMin,
      error: null,
      entered: entered,
    );
  }

  // 일수 입력 (기본) — 모든 사용 단위
  final raw = input.days.trim();
  final entered = raw.isNotEmpty;
  if (!entered) {
    return UsedLeaveParsed(days: 0, minutes: 0, error: null, entered: entered);
  }
  final n = double.tryParse(raw);
  if (n == null || !n.isFinite || n < 0) {
    return UsedLeaveParsed(
      days: 0,
      minutes: 0,
      error: '사용한 연차를 다시 확인해 주세요.',
      entered: entered,
    );
  }
  if (!isHourly) {
    final unit = usageUnitDays(usageType);
    final divisor = unit == 0 ? 1.0 : unit;
    final units = n / divisor;
    if ((units - units.roundToDouble()).abs() > 1e-9) {
      return UsedLeaveParsed(
        days: 0,
        minutes: 0,
        error: usageUnitError(usageType),
        entered: entered,
      );
    }
  }
  final days = (n * 1000).round() / 1000;
  return UsedLeaveParsed(
    days: days,
    minutes: daysToMinutesCeil(days, avgDailyWorkHours),
    error: null,
    entered: entered,
  );
}

/// 미리보기 문구: 일수 기본 "0.25일 = 2시간" / 시간 입력 모드 "1시간 30분 = 약 0.187일"
String usedLeaveSummary(
  UsedLeaveParsed parsed,
  LeaveUsageType? usageType, [
  UsedLeaveMode mode = UsedLeaveMode.days,
]) {
  if (parsed.minutes <= 0) return '0일';
  if ((usageType == null || usageType == LeaveUsageType.hourly) &&
      mode == UsedLeaveMode.hours) {
    return '${formatTotalHoursText(parsed.minutes)} = 약 ${trimNumber(parsed.days, 3)}일';
  }
  return '${trimNumber(parsed.days, 3)}일 = ${formatTotalHoursText(parsed.minutes)}';
}

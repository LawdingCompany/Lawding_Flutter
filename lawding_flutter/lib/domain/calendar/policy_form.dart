import 'dart:math' as math;

import '../entities/leave_policy.dart';
import '../entities/leave_policy_request.dart';
import '../entities/leave_usage_type.dart';
import 'calendar_formatters.dart';

/// 웹 `pages/CalendarPage/policyForm.ts` 1:1 이식 — 온보딩·정책 변경 폼 상태와
/// 근무시간 상한(하루 8시간·한 주 40시간)·연차 사용 단위 제한 규칙(서버 `LeavePolicyCalculator` 와 동일).

/// 요일 하나의 근무 폼
class DayForm {
  final bool enabled;
  final TimeValue start;
  final TimeValue end;

  const DayForm({
    required this.enabled,
    required this.start,
    required this.end,
  });

  DayForm copyWith({bool? enabled, TimeValue? start, TimeValue? end}) {
    return DayForm(
      enabled: enabled ?? this.enabled,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }
}

/// 온보딩·정책 폼 전체 상태
class PolicyFormState {
  final DateTime? hireDate;
  final int basis; // 1: 입사일 기준, 2: 회계연도 기준
  final int fiscalMonth; // 1~12
  final Map<String, DayForm> days; // DAY_KEYS 7개 전부
  final bool breakEnabled;
  final TimeValue breakStart;
  final TimeValue breakEnd;
  final int? companySize;
  final LeaveUsageType usageType;

  const PolicyFormState({
    required this.hireDate,
    required this.basis,
    required this.fiscalMonth,
    required this.days,
    required this.breakEnabled,
    required this.breakStart,
    required this.breakEnd,
    required this.companySize,
    required this.usageType,
  });

  PolicyFormState copyWith({
    DateTime? hireDate,
    bool clearHireDate = false,
    int? basis,
    int? fiscalMonth,
    Map<String, DayForm>? days,
    bool? breakEnabled,
    TimeValue? breakStart,
    TimeValue? breakEnd,
    int? companySize,
    bool clearCompanySize = false,
    LeaveUsageType? usageType,
  }) {
    return PolicyFormState(
      hireDate: clearHireDate ? null : (hireDate ?? this.hireDate),
      basis: basis ?? this.basis,
      fiscalMonth: fiscalMonth ?? this.fiscalMonth,
      days: days ?? this.days,
      breakEnabled: breakEnabled ?? this.breakEnabled,
      breakStart: breakStart ?? this.breakStart,
      breakEnd: breakEnd ?? this.breakEnd,
      companySize:
          clearCompanySize ? null : (companySize ?? this.companySize),
      usageType: usageType ?? this.usageType,
    );
  }

  /// 특정 요일만 바꾼 새 폼
  PolicyFormState withDay(String key, DayForm day) {
    return copyWith(days: {...days, key: day});
  }
}

/// 월~금 09:00~18:00, 점심 12:00~13:00 기본값
PolicyFormState defaultPolicyForm() {
  final days = <String, DayForm>{};
  for (final key in dayKeys) {
    final weekday = key != 'SATURDAY' && key != 'SUNDAY';
    days[key] = DayForm(
      enabled: weekday,
      start: const TimeValue(9, 0),
      end: const TimeValue(18, 0),
    );
  }
  return PolicyFormState(
    hireDate: null,
    basis: 1,
    fiscalMonth: 1,
    days: days,
    breakEnabled: true,
    breakStart: const TimeValue(12, 0),
    breakEnd: const TimeValue(13, 0),
    companySize: null,
    usageType: LeaveUsageType.hourly,
  );
}

/// 저장된 연차 정책 → 편집 폼 (웹 `policyToForm`)
PolicyFormState policyToForm(LeavePolicy policy) {
  final days = <String, DayForm>{};
  for (final key in dayKeys) {
    final wt = policy.workPattern[key];
    if (wt != null) {
      days[key] = DayForm(
        enabled: true,
        start: parseHHMM(wt.start, fallback: const TimeValue(9, 0)),
        end: parseHHMM(wt.end, fallback: const TimeValue(18, 0)),
      );
    } else {
      days[key] = const DayForm(
        enabled: false,
        start: TimeValue(9, 0),
        end: TimeValue(18, 0),
      );
    }
  }
  // 휴게 패턴: 첫 번째로 값이 있는 요일 값을 대표로 쓴다.
  WorkTimeSlot? breakEntry;
  for (final key in dayKeys) {
    final slot = policy.breakTimePattern[key];
    if (slot != null) {
      breakEntry = slot;
      break;
    }
  }
  return PolicyFormState(
    hireDate: parseYmd(policy.hireDate),
    basis: policy.leaveAccrualBasis == 2 ? 2 : 1,
    fiscalMonth: policy.fiscalYearBaseMonth ?? 1,
    days: days,
    breakEnabled: breakEntry != null,
    breakStart: parseHHMM(
      breakEntry?.start,
      fallback: const TimeValue(12, 0),
    ),
    breakEnd: parseHHMM(breakEntry?.end, fallback: const TimeValue(13, 0)),
    companySize: policy.companySize > 0 ? policy.companySize : null,
    usageType: policy.leaveUsageType ?? LeaveUsageType.hourly,
  );
}

/// 켜진 월요일만 "HH:mm:00" 문자열로 → 요청 workPattern
Map<String, WorkTimeSlot> formToWorkPattern(Map<String, DayForm> days) {
  final pattern = <String, WorkTimeSlot>{};
  for (final key in dayKeys) {
    final d = days[key];
    if (d == null || !d.enabled) continue;
    pattern[key] = WorkTimeSlot(
      start: toHHMMSS(d.start.h, d.start.m),
      end: toHHMMSS(d.end.h, d.end.m),
    );
  }
  return pattern;
}

/// 휴게시간 사용 시 켜진 요일에 같은 시간대를 적용, 아니면 null
Map<String, WorkTimeSlot>? formToBreakPattern(PolicyFormState form) {
  if (!form.breakEnabled) return null;
  final pattern = <String, WorkTimeSlot>{};
  for (final key in dayKeys) {
    final d = form.days[key];
    if (d == null || !d.enabled) continue;
    pattern[key] = WorkTimeSlot(
      start: toHHMMSS(form.breakStart.h, form.breakStart.m),
      end: toHHMMSS(form.breakEnd.h, form.breakEnd.m),
    );
  }
  return pattern.isEmpty ? null : pattern;
}

/* ─────────────────── 근무시간 상한·연차 사용 단위 규칙 (2026-12-31) ─────────────────── */

/// 하루 소정근로시간 상한(분) — 8시간
const int maxDayWorkMinutes = 8 * 60;

/// 한 주 소정근로시간 상한(분) — 40시간
const int maxWeekWorkMinutes = 40 * 60;

/// 연차(주휴 제외 연차유급휴가)가 발생하는 최소 주 소정근로시간(분) — 주 15시간
const int minWeeklyLeaveMinutes = 15 * 60;

const String weeklyMinLeaveMessage = '주 소정근로시간이 15시간 이상이어야 연차가 발생해요.';

const int _lastMinuteOfDay = 23 * 60 + 59;

/// 휴게시간(분) — 근무일마다 같은 시간대의 휴게시간을 뺀다. 종료가 시작보다 이르면 0
int breakMinutesOf(PolicyFormState form) {
  if (!form.breakEnabled) return 0;
  return math.max(0, form.breakEnd.totalMinutes - form.breakStart.totalMinutes);
}

/// 요일별 소정근로시간(분) — (종료 − 시작) − 휴게시간, 0 이상. 휴무일은 0
int dayWorkMinutesOf(PolicyFormState form, String key) {
  final day = form.days[key];
  if (day == null || !day.enabled) return 0;
  final span = math.max(0, day.end.totalMinutes - day.start.totalMinutes);
  return math.max(0, span - breakMinutesOf(form));
}

/// 한 주 소정근로시간(분) — 활성화된 근무일의 소정근로시간 합 (휴게시간 차감 후)
int weeklyWorkMinutesOf(PolicyFormState form) {
  var sum = 0;
  for (final key in dayKeys) {
    sum += dayWorkMinutesOf(form, key);
  }
  return sum;
}

/// 분 → "15시간" / "14시간 30분" / "30분"
String formatWorkMinutes(int minutes) {
  final total = (minutes < 0 ? 0 : minutes).round();
  final h = total ~/ 60;
  final m = total % 60;
  final parts = <String>[];
  if (h > 0) parts.add('$h시간');
  if (m > 0) parts.add('$m분');
  return parts.isNotEmpty ? parts.join(' ') : '0시간';
}

/// 서버 `LeavePolicyCalculator.calculateAvgDailyWorkHours` 와 같은 계산
/// (분 단위 2자리 반올림 → 시간 2자리 반올림)
double avgDailyWorkHoursOf(PolicyFormState form) {
  final workingDays = dayKeys.where((k) => form.days[k]?.enabled ?? false).toList();
  if (workingDays.isEmpty) return 0;
  var totalWork = 0;
  for (final k in workingDays) {
    final d = form.days[k]!;
    totalWork += math.max(0, d.end.totalMinutes - d.start.totalMinutes);
  }
  final breakMin = breakMinutesOf(form);
  final netWeekly = math.max(0, totalWork - breakMin * workingDays.length);
  final avgMinutes = ((netWeekly / workingDays.length) * 100).round() / 100;
  return ((avgMinutes / 60) * 100).round() / 100;
}

int weeklyWorkingDaysOf(PolicyFormState form) =>
    dayKeys.where((k) => form.days[k]?.enabled ?? false).length;

/// 연차 사용 단위 제한 종류
enum UsageTypeRestriction { none, weeklyUnder15, hourlyOnly }

/// 연차 사용 단위 4개(FULL_DAY·HALF_DAY·QUARTER_DAY·HOURLY)의 선택 가능 여부와 이유
class UsageTypeRule {
  final int weeklyMinutes;
  final double avgHours;
  final int avgMinutes;
  final Map<LeaveUsageType, bool> allowed;
  final UsageTypeRestriction restriction;

  /// 하루 평균 근로시간이 정각이 아닌 n시간 m분인지
  final bool fractional;

  /// 활성화된 근무 요일의 근로시간이 하나라도 다른지
  final bool uneven;

  /// 제한 이유 안내 문구 (제한이 없으면 null)
  final String? message;

  const UsageTypeRule({
    required this.weeklyMinutes,
    required this.avgHours,
    required this.avgMinutes,
    required this.allowed,
    required this.restriction,
    required this.fractional,
    required this.uneven,
    required this.message,
  });

  bool isAllowed(LeaveUsageType type) => allowed[type] ?? false;
}

UsageTypeRule usageTypeRuleOf(PolicyFormState form) {
  final weeklyMinutes = weeklyWorkMinutesOf(form);
  final avgHours = avgDailyWorkHoursOf(form);
  final avgMinutes = (avgHours * 60).round();
  final enabledMinutes = dayKeys
      .where((k) => form.days[k]?.enabled ?? false)
      .map((k) => dayWorkMinutesOf(form, k))
      .toList();
  final uneven = enabledMinutes.isNotEmpty &&
      enabledMinutes.any((m) => m != enabledMinutes.first);
  final fractional = avgMinutes % 60 != 0;

  const allOn = {
    LeaveUsageType.fullDay: true,
    LeaveUsageType.halfDay: true,
    LeaveUsageType.quarterDay: true,
    LeaveUsageType.hourly: true,
  };
  const hourlyOnly = {
    LeaveUsageType.fullDay: false,
    LeaveUsageType.halfDay: false,
    LeaveUsageType.quarterDay: false,
    LeaveUsageType.hourly: true,
  };

  if (weeklyMinutes < minWeeklyLeaveMinutes) {
    return UsageTypeRule(
      weeklyMinutes: weeklyMinutes,
      avgHours: avgHours,
      avgMinutes: avgMinutes,
      allowed: const {
        LeaveUsageType.fullDay: false,
        LeaveUsageType.halfDay: false,
        LeaveUsageType.quarterDay: false,
        LeaveUsageType.hourly: false,
      },
      restriction: UsageTypeRestriction.weeklyUnder15,
      fractional: fractional,
      uneven: uneven,
      message: weeklyMinLeaveMessage,
    );
  }
  if (fractional || uneven) {
    final avgLabel = formatWorkMinutes(avgMinutes);
    String message;
    if (fractional && uneven) {
      message = '하루 평균 근로시간이 $avgLabel이고, 근무 요일마다 근로시간도 달라 시간 단위만 선택할 수 있어요.';
    } else if (fractional) {
      message = '하루 평균 근로시간이 $avgLabel이라 시간 단위만 선택할 수 있어요.';
    } else {
      message = '근무 요일마다 근로시간이 달라 시간 단위만 선택할 수 있어요.';
    }
    return UsageTypeRule(
      weeklyMinutes: weeklyMinutes,
      avgHours: avgHours,
      avgMinutes: avgMinutes,
      allowed: hourlyOnly,
      restriction: UsageTypeRestriction.hourlyOnly,
      fractional: fractional,
      uneven: uneven,
      message: message,
    );
  }
  return UsageTypeRule(
    weeklyMinutes: weeklyMinutes,
    avgHours: avgHours,
    avgMinutes: avgMinutes,
    allowed: allOn,
    restriction: UsageTypeRestriction.none,
    fractional: fractional,
    uneven: uneven,
    message: null,
  );
}

/// 상한에 걸렸다는 안내 문구 — 하루 8시간 / 한 주 40시간
String _capLimitText(bool day, bool week) {
  if (day && week) {
    return '하루 소정근로시간은 최대 8시간, 한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요.';
  }
  if (day) return '하루 소정근로시간은 최대 8시간까지 입력할 수 있어요.';
  return '한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요.';
}

/// 근무시간 입력을 바꾼 결과 — 상한(8시간·40시간)에 맞게 보정한 폼과 짧은 안내
class WorkEditResult {
  final PolicyFormState form;
  final String? notice;

  const WorkEditResult({required this.form, this.notice});
}

/// 시작/종료 중 어느 쪽을 바꿨는지
enum WorkTimeField { start, end }

TimeValue _minutesToTime(int min) => TimeValue(min ~/ 60, min % 60);

/// 요일 하나의 시작/종료 시간 변경 — 하루 8시간·한 주 40시간 상한에 맞게 보정한다
WorkEditResult applyDayTimeEdit(
  PolicyFormState form,
  String key,
  WorkTimeField field,
  TimeValue value,
) {
  final day = form.days[key]!;
  final nextDay = field == WorkTimeField.start
      ? day.copyWith(start: value)
      : day.copyWith(end: value);
  PolicyFormState withDay(DayForm d) => form.withDay(key, d);
  if (!day.enabled) return WorkEditResult(form: withDay(nextDay), notice: null);

  final breakMin = breakMinutesOf(form);
  final startMin = nextDay.start.totalMinutes;
  final endMin = nextDay.end.totalMinutes;
  // 종료가 시작보다 이르면 기존 검증 문구("근무 종료 시간은 시작 시간보다 늦어야 해요")에 맡긴다.
  if (endMin <= startMin) {
    return WorkEditResult(form: withDay(nextDay), notice: null);
  }

  final proposed = math.max(0, endMin - startMin - breakMin);
  final othersNet = weeklyWorkMinutesOf(form) - dayWorkMinutesOf(form, key);
  final remaining = math.max(0, maxWeekWorkMinutes - othersNet);
  final allowed = math.min(maxDayWorkMinutes, remaining);
  if (proposed <= allowed) {
    return WorkEditResult(form: withDay(nextDay), notice: null);
  }

  final dayHit = proposed > maxDayWorkMinutes;
  final weekHit = proposed > remaining &&
      othersNet + math.min(proposed, maxDayWorkMinutes) > maxWeekWorkMinutes;
  if (allowed <= 0) {
    return WorkEditResult(
      form: form,
      notice: '${_capLimitText(dayHit, weekHit)} 다른 날 근무시간을 줄인 뒤 다시 시도해 주세요.',
    );
  }

  final label = '${dayLabels[key]}요일 ${field == WorkTimeField.end ? '종료' : '시작'} 시간';
  DayForm adjusted;
  if (field == WorkTimeField.end) {
    final maxEnd = math.min(_lastMinuteOfDay, startMin + allowed + breakMin);
    if (maxEnd <= startMin) {
      return WorkEditResult(
        form: form,
        notice: '${_capLimitText(dayHit, weekHit)} 다시 시도해 주세요.',
      );
    }
    adjusted = nextDay.copyWith(end: _minutesToTime(maxEnd));
  } else {
    final minStart = math.max(0, endMin - allowed - breakMin);
    if (minStart >= endMin) {
      return WorkEditResult(
        form: form,
        notice: '${_capLimitText(dayHit, weekHit)} 다시 시도해 주세요.',
      );
    }
    adjusted = nextDay.copyWith(start: _minutesToTime(minStart));
  }
  final t = field == WorkTimeField.end ? adjusted.end : adjusted.start;
  return WorkEditResult(
    form: withDay(adjusted),
    notice:
        '${_capLimitText(dayHit, weekHit)} $label을 ${formatTimeKo(t.h, t.m)}으로 맞췄어요.',
  );
}

/// 요일 근무 ON/OFF — 켤 때 하루 8시간·한 주 40시간을 넘으면 종료 시간을 줄이거나(여유가 있을 때) 켜지 않는다
WorkEditResult applyDayEnabledEdit(
  PolicyFormState form,
  String key,
  bool enabled,
) {
  final day = form.days[key]!;
  if (!enabled) {
    return WorkEditResult(
      form: form.withDay(key, day.copyWith(enabled: false)),
      notice: null,
    );
  }
  if (day.enabled) return WorkEditResult(form: form, notice: null);

  final breakMin = breakMinutesOf(form);
  final startMin = day.start.totalMinutes;
  final endMin = day.end.totalMinutes;
  final proposed = math.max(0, endMin - startMin - breakMin);
  final dayHit = proposed > maxDayWorkMinutes;
  final othersNet = weeklyWorkMinutesOf(form);
  final remaining = math.max(0, maxWeekWorkMinutes - othersNet);
  final allowed = math.min(maxDayWorkMinutes, remaining);
  if (proposed <= allowed) {
    return WorkEditResult(
      form: form.withDay(key, day.copyWith(enabled: true)),
      notice: null,
    );
  }

  final weekHit = proposed > remaining &&
      othersNet + math.min(proposed, maxDayWorkMinutes) > maxWeekWorkMinutes;
  if (allowed <= 0) {
    return WorkEditResult(
      form: form,
      notice:
          '${_capLimitText(dayHit, weekHit)} 다른 날 근무시간을 줄인 뒤 ${dayLabels[key]}요일을 다시 켜 주세요.',
    );
  }
  final maxEnd = math.min(_lastMinuteOfDay, startMin + allowed + breakMin);
  if (maxEnd <= startMin) {
    return WorkEditResult(
      form: form,
      notice:
          '${_capLimitText(dayHit, weekHit)} 다른 날 근무시간을 줄인 뒤 ${dayLabels[key]}요일을 다시 켜 주세요.',
    );
  }
  final adjusted = day.copyWith(enabled: true, end: _minutesToTime(maxEnd));
  return WorkEditResult(
    form: form.withDay(key, adjusted),
    notice:
        '${_capLimitText(dayHit, weekHit)} ${dayLabels[key]}요일 종료 시간을 ${formatTimeKo(adjusted.end.h, adjusted.end.m)}으로 맞췄어요.',
  );
}

/// 월~금 같은 시간 일괄 적용 — 하루 8시간·한 주 40시간(주말 근무 포함) 상한에 맞게 보정한다
WorkEditResult applyBulkWeekdayEdit(
  PolicyFormState form,
  TimeValue start,
  TimeValue end,
) {
  final startMin = start.totalMinutes;
  final endMin = end.totalMinutes;
  final enabledWeekdays = weekdayKeys
      .where((k) => form.days[k]?.enabled ?? false)
      .toList();
  if (endMin <= startMin || enabledWeekdays.isEmpty) {
    return WorkEditResult(form: form, notice: null);
  }

  final breakMin = breakMinutesOf(form);
  final proposed = math.max(0, endMin - startMin - breakMin);
  var weekendNet = 0;
  for (final k in dayKeys) {
    if (k == 'SATURDAY' || k == 'SUNDAY') {
      weekendNet += dayWorkMinutesOf(form, k);
    }
  }
  final remaining = math.max(0, maxWeekWorkMinutes - weekendNet);
  final perDay = remaining ~/ enabledWeekdays.length;
  final allowed = math.min(maxDayWorkMinutes, perDay);
  final dayHit = proposed > maxDayWorkMinutes;
  final weekHit = proposed * enabledWeekdays.length > remaining &&
      weekendNet +
              math.min(proposed, maxDayWorkMinutes) *
                  enabledWeekdays.length >
          maxWeekWorkMinutes;

  var appliedEnd = end;
  String? notice;
  if (proposed > allowed) {
    if (allowed <= 0) {
      return WorkEditResult(
        form: form,
        notice: '${_capLimitText(dayHit, weekHit)} 주말 근무시간을 줄인 뒤 다시 적용해 주세요.',
      );
    }
    final maxEnd = math.min(_lastMinuteOfDay, startMin + allowed + breakMin);
    if (maxEnd <= startMin) {
      return WorkEditResult(
        form: form,
        notice: '${_capLimitText(dayHit, weekHit)} 다시 적용해 주세요.',
      );
    }
    appliedEnd = _minutesToTime(maxEnd);
    notice =
        '${_capLimitText(dayHit, weekHit)} 월~금 종료 시간을 ${formatTimeKo(appliedEnd.h, appliedEnd.m)}으로 맞췄어요.';
  }

  final days = Map<String, DayForm>.from(form.days);
  for (final k in weekdayKeys) {
    days[k] = days[k]!.copyWith(start: start, end: appliedEnd);
  }
  return WorkEditResult(
    form: form.copyWith(days: days),
    notice: notice,
  );
}

/// 휴게시간 변경 — 휴게시간을 줄여 하루 8시간·한 주 40시간을 넘게 되면 바꾸지 않고 안내한다
WorkEditResult applyBreakEdit(
  PolicyFormState form, {
  bool? breakEnabled,
  TimeValue? breakStart,
  TimeValue? breakEnd,
}) {
  final candidate = form.copyWith(
    breakEnabled: breakEnabled,
    breakStart: breakStart,
    breakEnd: breakEnd,
  );
  final invalidBreak = candidate.breakEnabled &&
      candidate.breakEnd.totalMinutes <= candidate.breakStart.totalMinutes;
  // 종료가 시작보다 이르면 기존 검증 문구("휴게시간 종료는 시작보다 늦어야 해요")에 맡긴다.
  if (invalidBreak) return WorkEditResult(form: candidate, notice: null);

  final breakMin = breakMinutesOf(candidate);
  var dayOver = false;
  var weekly = 0;
  for (final key in dayKeys) {
    final d = candidate.days[key];
    if (d == null || !d.enabled) continue;
    final span = math.max(0, d.end.totalMinutes - d.start.totalMinutes);
    final net = math.max(0, span - breakMin);
    if (net > maxDayWorkMinutes) dayOver = true;
    weekly += net;
  }
  final weekOver = weekly > maxWeekWorkMinutes;
  if (dayOver || weekOver) {
    final limit = dayOver && weekOver
        ? '하루 8시간·한 주 40시간'
        : dayOver
            ? '하루 8시간'
            : '한 주 40시간';
    return WorkEditResult(
      form: form,
      notice: '휴게시간을 줄이면 $limit 소정근로시간을 넘어서 바꿀 수 없어요. 근무시간을 먼저 줄여 주세요.',
    );
  }
  return WorkEditResult(form: candidate, notice: null);
}

/// 근무 요일·시간·휴게시간 검증 → 오류 문구 또는 null
String? validateWorkSchedule(PolicyFormState form) {
  final enabled = dayKeys.where((k) => form.days[k]?.enabled ?? false).toList();
  if (enabled.isEmpty) return '근무하는 요일을 하나 이상 선택해 주세요.';
  for (final key in enabled) {
    final d = form.days[key]!;
    if (d.end.totalMinutes <= d.start.totalMinutes) {
      return '근무 종료 시간은 시작 시간보다 늦어야 해요.';
    }
  }
  if (form.breakEnabled) {
    if (form.breakEnd.totalMinutes <= form.breakStart.totalMinutes) {
      return '휴게시간 종료는 시작보다 늦어야 해요.';
    }
    if (avgDailyWorkHoursOf(form) <= 0) {
      return '휴게시간이 근무시간보다 길 수 없어요.';
    }
  }
  // 주 소정근로시간 15시간 미만이면 연차가 발생하지 않아 다음 단계·저장으로 넘어갈 수 없다.
  if (weeklyWorkMinutesOf(form) < minWeeklyLeaveMinutes) {
    return '$weeklyMinLeaveMessage 근무 요일·시간을 다시 확인해 주세요.';
  }
  return null;
}

/// 저장 전 검증 → 오류 문구 또는 null
String? validatePolicyForm(PolicyFormState form, {DateTime? now}) {
  if (form.hireDate == null) return '입사일을 선택해 주세요.';
  final today = startOfDay(now ?? DateTime.now());
  if (form.hireDate!.isAfter(today)) return '입사일은 오늘 이후로 선택할 수 없어요.';
  final scheduleError = validateWorkSchedule(form);
  if (scheduleError != null) return scheduleError;
  final size = form.companySize;
  if (size == null || !size.isFinite || size < 1) {
    return '상시 근로자 수를 입력해 주세요.';
  }
  return null;
}

/// 온보딩 저장 요청(POST /v1/users/leave-policy) 빌더 — 웹 `buildPolicyRequest` 와 같은 필드
LeavePolicyRequest buildPolicyRequest({
  required PolicyFormState form,
  required String? nickname,
  required double? totalLeave,
  required double? usedLeave,
  String? acceptedAt,
  List<InitialAccrualRequest>? initialAccruals,
}) {
  return LeavePolicyRequest(
    nickname: nickname,
    acceptedTerms: true,
    leaveAccrualBasis: form.basis,
    fiscalYearBaseMonth: form.basis == 2 ? form.fiscalMonth : null,
    hireDate: form.hireDate != null ? toYmd(form.hireDate!) : '',
    workPattern: formToWorkPattern(form.days),
    breakTimePattern: formToBreakPattern(form),
    companySize: form.companySize,
    totalLeave: totalLeave,
    usedLeave: usedLeave,
    leaveUsageType: form.usageType,
    acceptedAt: acceptedAt,
    initialAccruals: (initialAccruals != null && initialAccruals.isNotEmpty)
        ? initialAccruals
        : null,
  );
}

/// 하루 근무시간(분) — 폼 기준
int dayMinutesOfForm(PolicyFormState form) =>
    dayMinutesOf(avgDailyWorkHoursOf(form));

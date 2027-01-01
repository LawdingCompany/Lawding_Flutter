import '../entities/leave_policy.dart';
import '../entities/leave_policy_request.dart';
import '../entities/leave_usage_type.dart';
import 'calendar_formatters.dart';
import 'policy_form.dart';

/// 웹 `pages/CalendarPage/policyReauth.ts` 의 정책 변경 판별·초안 직렬화를 1:1 로 옮긴 순수 Dart.
///
/// 저장된 정책과 편집 중인 값(최종 검증을 마친 폼·상시 근로자 수)을 비교해
/// ① 연차 계산에 영향을 주는 항목이 실제로 바뀌었는지와 ② 바뀐 항목 목록을 돌려준다.
/// 서버의 `PolicyChangeDetector` 와 같은 기준이다 — 닉네임·연차 사용 단위는 계산과 무관하다.

/// 변경되는 항목 1건 — 라벨 + 전 → 후
class PolicyChangeItem {
  final String label;
  final String before;
  final String after;

  const PolicyChangeItem({
    required this.label,
    required this.before,
    required this.after,
  });
}

class PolicyChangeDiff {
  final bool calculationAffecting;
  final List<PolicyChangeItem> items;

  const PolicyChangeDiff({
    required this.calculationAffecting,
    required this.items,
  });
}

/// 요일 순서(월~일) — 화면 표시용
const List<String> _displayDayOrder = [
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
  'SUNDAY',
];

const Map<String, String> _dayLabel = {
  'MONDAY': '월',
  'TUESDAY': '화',
  'WEDNESDAY': '수',
  'THURSDAY': '목',
  'FRIDAY': '금',
  'SATURDAY': '토',
  'SUNDAY': '일',
};

const Map<int, String> _basisLabel = {1: '입사일 기준', 2: '회계연도 기준'};

class _DayRange {
  final int start;
  final int end;
  const _DayRange(this.start, this.end);

  bool sameAs(_DayRange other) => start == other.start && end == other.end;
}

int? _minutesOf(String? hhmm) {
  if (hhmm == null || hhmm.isEmpty) return null;
  final parts = hhmm.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return h * 60 + m;
}

Map<String, _DayRange> _normalizeServerPattern(
  Map<String, WorkTimeSlot>? pattern,
) {
  final out = <String, _DayRange>{};
  if (pattern == null) return out;
  for (final key in dayKeys) {
    final t = pattern[key];
    if (t == null) continue;
    final start = _minutesOf(t.start);
    final end = _minutesOf(t.end);
    if (start == null || end == null) continue;
    out[key] = _DayRange(start, end);
  }
  return out;
}

Map<String, _DayRange> _normalizeFormWork(PolicyFormState form) {
  final out = <String, _DayRange>{};
  for (final key in dayKeys) {
    final d = form.days[key];
    if (d == null || !d.enabled) continue;
    out[key] = _DayRange(d.start.totalMinutes, d.end.totalMinutes);
  }
  return out;
}

Map<String, _DayRange> _normalizeFormBreak(PolicyFormState form) {
  final out = <String, _DayRange>{};
  if (!form.breakEnabled) return out;
  final start = form.breakStart.totalMinutes;
  final end = form.breakEnd.totalMinutes;
  for (final key in dayKeys) {
    if (!(form.days[key]?.enabled ?? false)) continue;
    out[key] = _DayRange(start, end);
  }
  return out;
}

bool _samePattern(Map<String, _DayRange> a, Map<String, _DayRange> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    final other = b[entry.key];
    if (other == null || !other.sameAs(entry.value)) return false;
  }
  return true;
}

String _hhmmOf(int minutes) =>
    toHHMM(minutes ~/ 60, minutes % 60);

String _summarizePattern(Map<String, _DayRange> pattern) {
  final days = _displayDayOrder.where((k) => pattern.containsKey(k)).toList();
  if (days.isEmpty) return '없음';
  final first = pattern[days.first]!;
  final uniform = days.every((k) => pattern[k]!.sameAs(first));
  final dayText = days.map((k) => _dayLabel[k]!).join('·');
  if (!uniform) return '$dayText · 요일별 시간 다름';
  return '$dayText ${_hhmmOf(first.start)}~${_hhmmOf(first.end)}';
}

String _summarizeFormBreak(PolicyFormState form) {
  if (!form.breakEnabled) return '휴게시간 없음';
  return '${_hhmmOf(form.breakStart.totalMinutes)}~${_hhmmOf(form.breakEnd.totalMinutes)}';
}

String _summarizeServerBreak(Map<String, WorkTimeSlot>? pattern) {
  final normalized = _normalizeServerPattern(pattern);
  for (final k in _displayDayOrder) {
    final first = normalized[k];
    if (first != null) {
      return '${_hhmmOf(first.start)}~${_hhmmOf(first.end)}';
    }
  }
  return '휴게시간 없음';
}

/// 저장된 정책과 편집 중인 값(최종 검증을 마친 폼·상시 근로자 수)을 비교한다.
PolicyChangeDiff diffPolicyChanges(
  LeavePolicy policy,
  PolicyFormState form,
  int? companySize,
) {
  final items = <PolicyChangeItem>[];

  final beforeHire =
      policy.hireDate.length >= 10 ? policy.hireDate.substring(0, 10) : policy.hireDate;
  final afterHire = form.hireDate != null ? toYmd(form.hireDate!) : '';
  if (beforeHire != afterHire) {
    items.add(
      PolicyChangeItem(
        label: '입사일',
        before: toDotDate(beforeHire),
        after: afterHire.isNotEmpty ? toDotDate(afterHire) : '-',
      ),
    );
  }

  if (policy.leaveAccrualBasis != form.basis) {
    items.add(
      PolicyChangeItem(
        label: '연차 산정 기준',
        before: _basisLabel[policy.leaveAccrualBasis] ?? '-',
        after: _basisLabel[form.basis] ?? '-',
      ),
    );
  }

  final beforeFiscal = policy.leaveAccrualBasis == 2
      ? (policy.fiscalYearBaseMonth ?? 1)
      : null;
  final afterFiscal = form.basis == 2 ? form.fiscalMonth : null;
  if (beforeFiscal != afterFiscal) {
    items.add(
      PolicyChangeItem(
        label: '회계연도 시작월',
        before: beforeFiscal != null ? '$beforeFiscal월' : '없음',
        after: afterFiscal != null ? '$afterFiscal월' : '없음',
      ),
    );
  }

  final beforeCompany = policy.companySize > 0 ? policy.companySize : null;
  if (beforeCompany != companySize) {
    items.add(
      PolicyChangeItem(
        label: '상시 근로자 수',
        before: beforeCompany != null ? '$beforeCompany명' : '-',
        after: companySize != null ? '$companySize명' : '-',
      ),
    );
  }

  final beforeWork = _normalizeServerPattern(policy.workPattern);
  final afterWork = _normalizeFormWork(form);
  if (!_samePattern(beforeWork, afterWork)) {
    items.add(
      PolicyChangeItem(
        label: '근무 요일·시간',
        before: _summarizePattern(beforeWork),
        after: _summarizePattern(afterWork),
      ),
    );
  }

  final beforeBreak = _normalizeServerPattern(policy.breakTimePattern);
  final afterBreak = _normalizeFormBreak(form);
  if (!_samePattern(beforeBreak, afterBreak)) {
    items.add(
      PolicyChangeItem(
        label: '휴게시간',
        before: _summarizeServerBreak(policy.breakTimePattern),
        after: _summarizeFormBreak(form),
      ),
    );
  }

  return PolicyChangeDiff(
    calculationAffecting: items.isNotEmpty,
    items: items,
  );
}

/// 편집 폼의 초안 직렬화 — 재인증 왕복 동안 값을 잃지 않게 한다(웹 sessionStorage 초안과 같은 형태)
Map<String, dynamic> serializePolicyForm(PolicyFormState form) {
  final days = <String, dynamic>{};
  for (final key in dayKeys) {
    final d = form.days[key]!;
    days[key] = {
      'enabled': d.enabled,
      'start': toHHMM(d.start.h, d.start.m),
      'end': toHHMM(d.end.h, d.end.m),
    };
  }
  return {
    'hireDate': form.hireDate != null ? toYmd(form.hireDate!) : null,
    'basis': form.basis,
    'fiscalMonth': form.fiscalMonth,
    'days': days,
    'breakEnabled': form.breakEnabled,
    'breakStart': toHHMM(form.breakStart.h, form.breakStart.m),
    'breakEnd': toHHMM(form.breakEnd.h, form.breakEnd.m),
    'companySize': form.companySize,
    'usageType': form.usageType.apiValue,
  };
}

/// 초안 역직렬화 — 형식이 비면 기본값으로 채운다
PolicyFormState deserializePolicyForm(Map<String, dynamic> draft) {
  final rawDays = draft['days'];
  final days = <String, DayForm>{};
  for (final key in dayKeys) {
    final raw = rawDays is Map ? rawDays[key] : null;
    final d = raw is Map ? raw : const <String, dynamic>{};
    days[key] = DayForm(
      enabled: d['enabled'] == true,
      start: parseHHMM(d['start'] as String?, fallback: const TimeValue(9, 0)),
      end: parseHHMM(d['end'] as String?, fallback: const TimeValue(18, 0)),
    );
  }
  final usage = LeaveUsageType.fromApi(draft['usageType'] as String?);
  return PolicyFormState(
    hireDate: parseYmd(draft['hireDate'] as String?),
    basis: (draft['basis'] as num?)?.toInt() == 2 ? 2 : 1,
    fiscalMonth: (draft['fiscalMonth'] as num?)?.toInt() ?? 1,
    days: days,
    breakEnabled: draft['breakEnabled'] == true,
    breakStart: parseHHMM(
      draft['breakStart'] as String?,
      fallback: const TimeValue(12, 0),
    ),
    breakEnd: parseHHMM(
      draft['breakEnd'] as String?,
      fallback: const TimeValue(13, 0),
    ),
    companySize: (draft['companySize'] as num?)?.toInt(),
    usageType: usage ?? LeaveUsageType.hourly,
  );
}

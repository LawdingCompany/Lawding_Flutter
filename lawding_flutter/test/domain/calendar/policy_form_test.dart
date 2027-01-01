import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/calendar/calendar_formatters.dart';
import 'package:lawding_flutter/domain/calendar/policy_form.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';

/// 테스트용 폼 빌더 — [days] 에 없는 요일은 휴무, 휴게시간은 [breakStart]~[breakEnd](null 이면 끔)
PolicyFormState _form({
  required Map<String, (int, int, int, int)> days, // key → (startH, startM, endH, endM)
  bool breakEnabled = true,
  TimeValue breakStart = const TimeValue(12, 0),
  TimeValue breakEnd = const TimeValue(13, 0),
  int basis = 1,
  int fiscalMonth = 1,
  DateTime? hireDate,
  int? companySize,
  LeaveUsageType usageType = LeaveUsageType.hourly,
}) {
  final map = <String, DayForm>{};
  for (final key in dayKeys) {
    final d = days[key];
    map[key] = d == null
        ? const DayForm(enabled: false, start: TimeValue(9, 0), end: TimeValue(18, 0))
        : DayForm(
            enabled: true,
            start: TimeValue(d.$1, d.$2),
            end: TimeValue(d.$3, d.$4),
          );
  }
  return PolicyFormState(
    hireDate: hireDate,
    basis: basis,
    fiscalMonth: fiscalMonth,
    days: map,
    breakEnabled: breakEnabled,
    breakStart: breakStart,
    breakEnd: breakEnd,
    companySize: companySize,
    usageType: usageType,
  );
}

Map<String, (int, int, int, int)> _weekdays(int sh, int sm, int eh, int em) => {
      for (final k in weekdayKeys) k: (sh, sm, eh, em),
    };

void main() {
  group('기본값·계산', () {
    test('기본 폼은 월~금 09:00~18:00, 휴게 12:00~13:00 → 주 40시간·하루 8시간', () {
      final form = defaultPolicyForm();
      expect(form.days['MONDAY']!.enabled, isTrue);
      expect(form.days['SATURDAY']!.enabled, isFalse);
      expect(form.days['SUNDAY']!.enabled, isFalse);
      expect(form.breakEnabled, isTrue);
      expect(form.breakStart, const TimeValue(12, 0));
      expect(form.breakEnd, const TimeValue(13, 0));
      expect(form.usageType, LeaveUsageType.hourly);
      expect(weeklyWorkingDaysOf(form), 5);
      expect(breakMinutesOf(form), 60);
      expect(dayWorkMinutesOf(form, 'MONDAY'), 480);
      expect(weeklyWorkMinutesOf(form), 2400);
      expect(avgDailyWorkHoursOf(form), 8.0);
      expect(formatWorkMinutes(2400), '40시간');
    });

    test('formatWorkMinutes — 정각/분/0', () {
      expect(formatWorkMinutes(900), '15시간');
      expect(formatWorkMinutes(870), '14시간 30분');
      expect(formatWorkMinutes(30), '30분');
      expect(formatWorkMinutes(0), '0시간');
    });

    test('formToWorkPattern / formToBreakPattern — 켜진 요일만, 휴게 끄면 null', () {
      final form = defaultPolicyForm();
      final work = formToWorkPattern(form.days);
      expect(work.keys.toSet(), weekdayKeys.toSet());
      expect(work['MONDAY']!.start, '09:00:00');
      expect(work['MONDAY']!.end, '18:00:00');
      final brk = formToBreakPattern(form);
      expect(brk!.length, 5);
      expect(brk['FRIDAY']!.start, '12:00:00');
      expect(brk['FRIDAY']!.end, '13:00:00');
      expect(formToBreakPattern(form.copyWith(breakEnabled: false)), isNull);
    });
  });

  group('연차 사용 단위 제한 (usageTypeRuleOf)', () {
    test('주 소정근로시간 15시간 미만 — 4개 전부 비활성 + 안내', () {
      final form = _form(
        days: {'MONDAY': (9, 0, 13, 0)},
        breakEnabled: false,
        usageType: LeaveUsageType.fullDay,
      );
      final rule = usageTypeRuleOf(form);
      expect(rule.weeklyMinutes, 240);
      expect(rule.restriction, UsageTypeRestriction.weeklyUnder15);
      expect(rule.message, weeklyMinLeaveMessage);
      expect(rule.message, '주 소정근로시간이 15시간 이상이어야 연차가 발생해요.');
      for (final type in LeaveUsageType.values) {
        expect(rule.isAllowed(type), isFalse, reason: type.apiValue);
      }
      expect(
        validateWorkSchedule(form),
        '주 소정근로시간이 15시간 이상이어야 연차가 발생해요. 근무 요일·시간을 다시 확인해 주세요.',
      );
    });

    test('주 소정근로시간 15시간 정각 — 4개 모두 활성·제한 없음', () {
      final form = _form(
        days: _weekdays(9, 0, 12, 0),
        breakEnabled: false,
      );
      final rule = usageTypeRuleOf(form);
      expect(rule.weeklyMinutes, 900);
      expect(rule.avgHours, 3.0);
      expect(rule.avgMinutes, 180);
      expect(rule.restriction, UsageTypeRestriction.none);
      expect(rule.message, isNull);
      for (final type in LeaveUsageType.values) {
        expect(rule.isAllowed(type), isTrue, reason: type.apiValue);
      }
      expect(validateWorkSchedule(form), isNull);
    });

    test('하루 평균이 n시간 m분(7시간 30분) — 시간 단위만 허용 + 안내 문구', () {
      final form = _form(
        days: _weekdays(9, 0, 17, 30),
        breakStart: const TimeValue(12, 0),
        breakEnd: const TimeValue(13, 0),
      );
      final rule = usageTypeRuleOf(form);
      expect(rule.weeklyMinutes, 2250);
      expect(rule.avgHours, 7.5);
      expect(rule.avgMinutes, 450);
      expect(rule.fractional, isTrue);
      expect(rule.uneven, isFalse);
      expect(rule.restriction, UsageTypeRestriction.hourlyOnly);
      expect(rule.message, '하루 평균 근로시간이 7시간 30분이라 시간 단위만 선택할 수 있어요.');
      expect(rule.isAllowed(LeaveUsageType.hourly), isTrue);
      expect(rule.isAllowed(LeaveUsageType.fullDay), isFalse);
      expect(rule.isAllowed(LeaveUsageType.halfDay), isFalse);
      expect(rule.isAllowed(LeaveUsageType.quarterDay), isFalse);
    });

    test('요일별 근로시간이 다르면(평균은 정각 7시간) 시간 단위만 허용', () {
      final form = _form(
        days: {
          'MONDAY': (9, 0, 18, 0),
          'TUESDAY': (9, 0, 18, 0),
          'WEDNESDAY': (9, 0, 18, 0),
          'THURSDAY': (9, 0, 14, 0),
        },
        breakStart: const TimeValue(12, 0),
        breakEnd: const TimeValue(13, 0),
      );
      final rule = usageTypeRuleOf(form);
      expect(rule.weeklyMinutes, 28 * 60);
      expect(rule.avgHours, 7.0);
      expect(rule.fractional, isFalse);
      expect(rule.uneven, isTrue);
      expect(rule.restriction, UsageTypeRestriction.hourlyOnly);
      expect(rule.message, '근무 요일마다 근로시간이 달라 시간 단위만 선택할 수 있어요.');
    });

    test('n시간 m분이면서 요일별로도 다르면 두 이유를 함께 안내', () {
      final form = _form(
        days: {
          'MONDAY': (9, 0, 18, 0), // 8h
          'TUESDAY': (9, 0, 18, 0), // 8h
          'WEDNESDAY': (9, 0, 18, 0), // 8h
          'THURSDAY': (9, 0, 14, 0), // 4h
          'FRIDAY': (9, 0, 13, 0), // 3h
        },
        breakStart: const TimeValue(12, 0),
        breakEnd: const TimeValue(13, 0),
      );
      // 8+8+8+4+3 = 31h / 5일 = 6.2h = 6시간 12분
      final rule = usageTypeRuleOf(form);
      expect(rule.avgMinutes, 372);
      expect(rule.fractional, isTrue);
      expect(rule.uneven, isTrue);
      expect(
        rule.message,
        '하루 평균 근로시간이 6시간 12분이고, 근무 요일마다 근로시간도 달라 시간 단위만 선택할 수 있어요.',
      );
    });
  });

  group('하루 8시간 상한 (applyDayTimeEdit)', () {
    test('종료 시간을 오후 7시로 늘리면 8시간에 맞게 오후 6시로 보정 + 안내', () {
      final form = defaultPolicyForm();
      final res = applyDayTimeEdit(
        form,
        'MONDAY',
        WorkTimeField.end,
        const TimeValue(19, 0),
      );
      expect(res.form.days['MONDAY']!.end, const TimeValue(18, 0));
      expect(
        res.notice,
        '하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 월요일 종료 시간을 오후 6:00으로 맞췄어요.',
      );
      expect(weeklyWorkMinutesOf(res.form), 2400);
    });

    test('시작 시간을 오전 8시로 앞당기면 8시간에 맞게 오전 9시로 보정 + 안내', () {
      final form = defaultPolicyForm();
      final res = applyDayTimeEdit(
        form,
        'MONDAY',
        WorkTimeField.start,
        const TimeValue(8, 0),
      );
      expect(res.form.days['MONDAY']!.start, const TimeValue(9, 0));
      expect(
        res.notice,
        '하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 월요일 시작 시간을 오전 9:00으로 맞췄어요.',
      );
    });

    test('종료가 시작보다 이르면 보정하지 않고 기존 검증 문구에 맡긴다', () {
      final form = defaultPolicyForm();
      final res = applyDayTimeEdit(
        form,
        'MONDAY',
        WorkTimeField.end,
        const TimeValue(8, 0),
      );
      expect(res.notice, isNull);
      expect(res.form.days['MONDAY']!.end, const TimeValue(8, 0));
      expect(
        validateWorkSchedule(res.form),
        '근무 종료 시간은 시작 시간보다 늦어야 해요.',
      );
    });

    test('상한 안에 들면 그대로 반영하고 안내가 없다', () {
      final form = defaultPolicyForm();
      final res = applyDayTimeEdit(
        form,
        'MONDAY',
        WorkTimeField.end,
        const TimeValue(17, 0),
      );
      expect(res.form.days['MONDAY']!.end, const TimeValue(17, 0));
      expect(res.notice, isNull);
    });
  });

  group('한 주 40시간 상한 (applyDayEnabledEdit / applyBulkWeekdayEdit)', () {
    test('주 40시간이 이미 찬 상태에서 토요일을 켜면 켜지지 않고 안내', () {
      final form = defaultPolicyForm();
      final res = applyDayEnabledEdit(form, 'SATURDAY', true);
      expect(identical(res.form, form), isTrue);
      expect(res.form.days['SATURDAY']!.enabled, isFalse);
      expect(
        res.notice,
        '한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요. 다른 날 근무시간을 줄인 뒤 토요일을 다시 켜 주세요.',
      );
    });

    test('여유가 있으면 종료 시간을 줄여 켜고 하루 상한 안내를 남긴다', () {
      // 금요일을 끈 폼(주 32시간)에서 토요일 08:00~18:00(휴게 1h → 9시간)을 켜면 8시간으로 맞춰 17:00
      final base = defaultPolicyForm();
      final form = base.withDay(
        'FRIDAY',
        base.days['FRIDAY']!.copyWith(enabled: false),
      );
      final sat = form.days['SATURDAY']!.copyWith(
        start: const TimeValue(8, 0),
        end: const TimeValue(18, 0),
      );
      final form2 = form.withDay('SATURDAY', sat);
      final res = applyDayEnabledEdit(form2, 'SATURDAY', true);
      expect(res.form.days['SATURDAY']!.enabled, isTrue);
      expect(res.form.days['SATURDAY']!.end, const TimeValue(17, 0));
      expect(
        res.notice,
        '하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 토요일 종료 시간을 오후 5:00으로 맞췄어요.',
      );
      expect(weeklyWorkMinutesOf(res.form), 2400);
    });

    test('주 상한에 걸리면 남은 시간만큼 종료 시간을 줄여 켠다 (한 주 상한 안내)', () {
      // 월~목 8시간(32) + 금요일 4시간(09:00~14:00, 휴게 1h) = 36시간, 토요일은 꺼 둔 상태(09:00~18:00)
      final form = _form(
        days: {
          'MONDAY': (9, 0, 18, 0),
          'TUESDAY': (9, 0, 18, 0),
          'WEDNESDAY': (9, 0, 18, 0),
          'THURSDAY': (9, 0, 18, 0),
          'FRIDAY': (9, 0, 14, 0),
        },
      );
      expect(weeklyWorkMinutesOf(form), 36 * 60);
      final res = applyDayEnabledEdit(form, 'SATURDAY', true);
      expect(res.form.days['SATURDAY']!.enabled, isTrue);
      // 남은 4시간 → 09:00 + 4시간 + 휴게 1시간 = 14:00
      expect(res.form.days['SATURDAY']!.end, const TimeValue(14, 0));
      expect(
        res.notice,
        '한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요. 토요일 종료 시간을 오후 2:00으로 맞췄어요.',
      );
      expect(weeklyWorkMinutesOf(res.form), 2400);
    });

    test('일괄 적용 — 평일 전부에 같은 시간을 넣고 하루 상한에 맞게 보정', () {
      final form = defaultPolicyForm();
      final res = applyBulkWeekdayEdit(
        form,
        const TimeValue(9, 0),
        const TimeValue(19, 0),
      );
      for (final k in weekdayKeys) {
        expect(res.form.days[k]!.end, const TimeValue(18, 0), reason: k);
      }
      expect(
        res.notice,
        '하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 월~금 종료 시간을 오후 6:00으로 맞췄어요.',
      );
    });

    test('일괄 적용 — 주말 근무가 주 40시간을 나눠 쓰면 남은 몫으로 보정', () {
      // 월~금 6시간(09~16, 휴게 1h)=30h + 토·일 5시간(09~15, 휴게 1h)=10h → 주 40시간
      final form = _form(
        days: {
          for (final k in weekdayKeys) k: (9, 0, 16, 0),
          'SATURDAY': (9, 0, 15, 0),
          'SUNDAY': (9, 0, 15, 0),
        },
      );
      expect(weeklyWorkMinutesOf(form), 2400);
      final res = applyBulkWeekdayEdit(
        form,
        const TimeValue(9, 0),
        const TimeValue(18, 0),
      );
      // 주말 10시간을 뺀 남은 30시간을 5일로 나누면 하루 6시간 → 종료 09+6+1 = 16:00
      for (final k in weekdayKeys) {
        expect(res.form.days[k]!.end, const TimeValue(16, 0), reason: k);
      }
      expect(
        res.notice,
        '한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요. 월~금 종료 시간을 오후 4:00으로 맞췄어요.',
      );
      // 주말은 그대로 유지
      expect(res.form.days['SATURDAY']!.end, const TimeValue(15, 0));
    });

    test('일괄 적용 — 끈 평일은 켜지 않고 유지, 여유 있으면 그대로 적용', () {
      final base = defaultPolicyForm();
      final form = base.withDay(
        'FRIDAY',
        base.days['FRIDAY']!.copyWith(enabled: false),
      );
      final res = applyBulkWeekdayEdit(
        form,
        const TimeValue(9, 0),
        const TimeValue(12, 0),
      );
      expect(res.notice, isNull);
      expect(res.form.days['FRIDAY']!.enabled, isFalse);
      expect(res.form.days['MONDAY']!.end, const TimeValue(12, 0));
      // 09~12 = 3시간 - 휴게 1시간 = 2시간 × 4일 = 8시간
      expect(weeklyWorkMinutesOf(res.form), 8 * 60);
    });
  });

  group('휴게시간 규칙 (applyBreakEdit)', () {
    test('휴게시간을 끄면 하루 8시간·주 40시간을 넘어 바꿀 수 없다', () {
      final form = defaultPolicyForm();
      final res = applyBreakEdit(form, breakEnabled: false);
      expect(identical(res.form, form), isTrue);
      expect(res.form.breakEnabled, isTrue);
      expect(
        res.notice,
        '휴게시간을 줄이면 하루 8시간·한 주 40시간 소정근로시간을 넘어서 바꿀 수 없어요. 근무시간을 먼저 줄여 주세요.',
      );
    });

    test('하루는 8시간 이하인데 주 40시간만 넘으면 한 주 40시간 안내', () {
      // 월~금 09~17(휴게 1h → 7h ×5=35h) + 토 09~15(휴게 1h → 5h) = 40h
      final form = _form(
        days: {
          for (final k in weekdayKeys) k: (9, 0, 17, 0),
          'SATURDAY': (9, 0, 15, 0),
        },
      );
      expect(weeklyWorkMinutesOf(form), 2400);
      final res = applyBreakEdit(form, breakEnabled: false);
      expect(identical(res.form, form), isTrue);
      expect(
        res.notice,
        '휴게시간을 줄이면 한 주 40시간 소정근로시간을 넘어서 바꿀 수 없어요. 근무시간을 먼저 줄여 주세요.',
      );
    });

    test('휴게 종료가 시작보다 이르면 안내 없이 폼에 반영(검증 문구에 맡김)', () {
      final form = defaultPolicyForm();
      final res = applyBreakEdit(
        form,
        breakStart: const TimeValue(13, 0),
        breakEnd: const TimeValue(12, 0),
      );
      expect(identical(res.form, form), isFalse);
      expect(res.notice, isNull);
      expect(
        validateWorkSchedule(res.form),
        '휴게시간 종료는 시작보다 늦어야 해요.',
      );
    });

    test('휴게시간을 늘리면 그대로 반영', () {
      final form = defaultPolicyForm();
      final res = applyBreakEdit(
        form,
        breakEnd: const TimeValue(13, 30),
      );
      expect(res.notice, isNull);
      expect(res.form.breakEnd, const TimeValue(13, 30));
      expect(avgDailyWorkHoursOf(res.form), 7.5);
    });
  });

  group('검증 문구 (validateWorkSchedule / validatePolicyForm)', () {
    test('근무 요일 없음', () {
      final form = _form(days: {});
      expect(validateWorkSchedule(form), '근무하는 요일을 하나 이상 선택해 주세요.');
    });

    test('휴게시간이 근무시간보다 길면', () {
      final form = _form(
        days: {'MONDAY': (9, 0, 10, 0)},
        breakStart: const TimeValue(10, 0),
        breakEnd: const TimeValue(12, 0),
      );
      expect(validateWorkSchedule(form), '휴게시간이 근무시간보다 길 수 없어요.');
    });

    test('입사일 없음 / 미래 입사일 / 상시 근로자 수 없음', () {
      final base = defaultPolicyForm();
      expect(validatePolicyForm(base, now: DateTime(2027, 1, 1)), '입사일을 선택해 주세요.');
      expect(
        validatePolicyForm(
          base.copyWith(hireDate: DateTime(2027, 1, 2)),
          now: DateTime(2027, 1, 1),
        ),
        '입사일은 오늘 이후로 선택할 수 없어요.',
      );
      expect(
        validatePolicyForm(
          base.copyWith(hireDate: DateTime(2027, 1, 1)),
          now: DateTime(2027, 1, 1),
        ),
        '상시 근로자 수를 입력해 주세요.',
      );
      expect(
        validatePolicyForm(
          base.copyWith(hireDate: DateTime(2027, 1, 1), companySize: 30),
          now: DateTime(2027, 1, 1),
        ),
        isNull,
      );
    });
  });

  group('buildPolicyRequest — 온보딩 저장 요청', () {
    test('1칸 저장 — totalLeave·usedLeave 그대로, acceptedAt 포함', () {
      final form = defaultPolicyForm().copyWith(
        hireDate: DateTime(2025, 3, 2),
        companySize: 30,
        usageType: LeaveUsageType.halfDay,
      );
      final req = buildPolicyRequest(
        form: form,
        nickname: '재윤',
        totalLeave: 15,
        usedLeave: 2.25,
        acceptedAt: '2027-01-01T11:30:00',
      );
      final json = req.toJson();
      expect(json['nickname'], '재윤');
      expect(json['acceptedTerms'], isTrue);
      expect(json['leaveAccrualBasis'], 1);
      expect(json.containsKey('fiscalYearBaseMonth'), isFalse);
      expect(json['hireDate'], '2025-03-02');
      expect((json['workPattern'] as Map).keys.toSet(), weekdayKeys.toSet());
      expect(json['workPattern']['MONDAY'], {'start': '09:00:00', 'end': '18:00:00'});
      expect(json['breakTimePattern']['MONDAY'], {'start': '12:00:00', 'end': '13:00:00'});
      expect(json['companySize'], 30);
      expect(json['totalLeave'], 15);
      expect(json['usedLeave'], 2.25);
      expect(json['leaveUsageType'], 'HALF_DAY');
      expect(json['acceptedAt'], '2027-01-01T11:30:00');
      expect(json.containsKey('initialAccruals'), isFalse);
    });

    test('2칸 저장 — totalLeave·usedLeave null, initialAccruals(월차·연차) 가 실린다', () {
      final form = defaultPolicyForm().copyWith(
        hireDate: DateTime(2026, 1, 2),
        basis: 2,
        fiscalMonth: 3,
        companySize: 30,
      );
      final req = buildPolicyRequest(
        form: form,
        nickname: '재윤',
        totalLeave: null,
        usedLeave: null,
        acceptedAt: '2027-01-01T11:30:00',
        initialAccruals: const [
          InitialAccrualRequest(
            leaveType: LeaveType.monthly,
            totalLeave: 6,
            usedLeave: 2,
          ),
          InitialAccrualRequest(
            leaveType: LeaveType.annual,
            totalLeave: 7.78,
            usedLeave: 0.5,
          ),
        ],
      );
      final json = req.toJson();
      expect(json['totalLeave'], isNull);
      expect(json['usedLeave'], isNull);
      expect(json['leaveAccrualBasis'], 2);
      expect(json['fiscalYearBaseMonth'], 3);
      expect(json['acceptedAt'], '2027-01-01T11:30:00');
      expect(json['initialAccruals'], [
        {'leaveType': 'MONTHLY', 'totalLeave': 6.0, 'usedLeave': 2.0},
        {'leaveType': 'ANNUAL', 'totalLeave': 7.78, 'usedLeave': 0.5},
      ]);
    });

    test('휴게시간을 끄면 breakTimePattern 은 null 로 나간다', () {
      final form = defaultPolicyForm().copyWith(
        hireDate: DateTime(2025, 3, 2),
        breakEnabled: false,
        companySize: 5,
      );
      final json = buildPolicyRequest(
        form: form,
        nickname: null,
        totalLeave: 15,
        usedLeave: 0,
      ).toJson();
      expect(json.containsKey('breakTimePattern'), isTrue);
      expect(json['breakTimePattern'], isNull);
      expect(json.containsKey('acceptedAt'), isFalse);
    });
  });
}

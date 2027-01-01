import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/reauth/reauth_token.dart';
import 'package:lawding_flutter/domain/calendar/calendar_formatters.dart';
import 'package:lawding_flutter/domain/calendar/policy_change_diff.dart';
import 'package:lawding_flutter/domain/calendar/policy_form.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/leave_reset_modal.dart';

LeavePolicy _policy({
  int basis = 2,
  int? fiscalMonth = 1,
  int companySize = 30,
  String hireDate = '2024-05-08',
}) {
  const days = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
  return LeavePolicy(
    userId: 1,
    acceptedAt: '2026-08-01T12:00:00',
    leaveAccrualBasis: basis,
    hireDate: hireDate,
    fiscalYearBaseMonth: fiscalMonth,
    companySize: companySize,
    workPattern: {
      for (final d in days)
        d: const WorkTimeSlot(start: '09:00:00', end: '18:00:00'),
    },
    breakTimePattern: {
      for (final d in days)
        d: const WorkTimeSlot(start: '12:00:00', end: '13:00:00'),
    },
    leaveUsageType: LeaveUsageType.hourly,
  );
}

String _makeJwt(Map<String, dynamic> payload) {
  String b64(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64(payload)}.signature';
}

void main() {
  final now = DateTime(2027, 1, 1, 12, 0, 0);

  group('policyToForm · diffPolicyChanges (웹 policyReauth.ts 1:1)', () {
    test('policyToForm — 근무 요일·시간, 휴게, 상시 근로자 수, 사용 단위를 폼으로 옮긴다', () {
      final policy = _policy();
      final form = policyToForm(policy);
      expect(form.hireDate, DateTime(2024, 5, 8));
      expect(form.basis, 2);
      expect(form.fiscalMonth, 1);
      expect(form.companySize, 30);
      expect(form.usageType, LeaveUsageType.hourly);
      expect(form.days['MONDAY']!.enabled, isTrue);
      expect(form.days['MONDAY']!.start.totalMinutes, 9 * 60);
      expect(form.days['MONDAY']!.end.totalMinutes, 18 * 60);
      expect(form.days['SATURDAY']!.enabled, isFalse);
      expect(form.breakEnabled, isTrue);
      expect(form.breakStart.totalMinutes, 12 * 60);
      expect(form.breakEnd.totalMinutes, 13 * 60);
    });

    test('바뀐 항목이 없으면 calculationAffecting=false, items 비어 있음', () {
      final policy = _policy();
      final form = policyToForm(policy);
      final diff = diffPolicyChanges(policy, form, 30);
      expect(diff.calculationAffecting, isFalse);
      expect(diff.items, isEmpty);
    });

    test('상시 근로자 수 변경 — 라벨과 전→후 표기', () {
      final policy = _policy();
      final form = policyToForm(policy);
      final diff = diffPolicyChanges(policy, form, 50);
      expect(diff.calculationAffecting, isTrue);
      expect(diff.items.single.label, '상시 근로자 수');
      expect(diff.items.single.before, '30명');
      expect(diff.items.single.after, '50명');
    });

    test('입사일·산정 기준·회계연도 시작월 변경 항목', () {
      final policy = _policy();
      final form = policyToForm(policy).copyWith(
        hireDate: DateTime(2020, 3, 2),
        basis: 1,
      );
      final diff = diffPolicyChanges(policy, form, 30);
      final byLabel = {for (final i in diff.items) i.label: i};
      expect(byLabel['입사일']!.before, '2024.05.08');
      expect(byLabel['입사일']!.after, '2020.03.02');
      expect(byLabel['연차 산정 기준']!.before, '회계연도 기준');
      expect(byLabel['연차 산정 기준']!.after, '입사일 기준');
      // 회계연도 기준 → 입사일 기준이면 시작월은 '1월' → '없음'
      expect(byLabel['회계연도 시작월']!.before, '1월');
      expect(byLabel['회계연도 시작월']!.after, '없음');
    });

    test('근무 요일·시간 — 같은 시간이면 "월·화·수·목·금 09:00~18:00"', () {
      final policy = _policy();
      final form = policyToForm(policy);
      final days = Map<String, DayForm>.from(form.days);
      // 화요일 시간을 줄이면 요일별 시간 다름
      days['TUESDAY'] = days['TUESDAY']!.copyWith(
        start: const TimeValue(10, 0),
      );
      final diff = diffPolicyChanges(
        policy,
        form.copyWith(days: days),
        30,
      );
      final item = diff.items.singleWhere((i) => i.label == '근무 요일·시간');
      expect(item.before, '월·화·수·목·금 09:00~18:00');
      expect(item.after, '월·화·수·목·금 · 요일별 시간 다름');
    });

    test('휴게시간 — 끄면 "휴게시간 없음"', () {
      final policy = _policy();
      final form = policyToForm(policy).copyWith(breakEnabled: false);
      final diff = diffPolicyChanges(policy, form, 30);
      final item = diff.items.singleWhere((i) => i.label == '휴게시간');
      expect(item.before, '12:00~13:00');
      expect(item.after, '휴게시간 없음');
    });

    test('연차 사용 단위는 계산 영향 항목이 아니다(서버 PolicyChangeDetector 와 같은 기준)', () {
      final policy = _policy();
      final form = policyToForm(policy).copyWith(
        usageType: LeaveUsageType.halfDay,
      );
      final diff = diffPolicyChanges(policy, form, 30);
      expect(diff.calculationAffecting, isFalse);
      expect(diff.items, isEmpty);
    });

    test('일 울 일괄 직렬화·역직렬화 왕복', () {
      final form = policyToForm(_policy()).copyWith(
        usageType: LeaveUsageType.quarterDay,
        companySize: 100,
      );
      final restored = deserializePolicyForm(serializePolicyForm(form));
      expect(restored.hireDate, form.hireDate);
      expect(restored.basis, form.basis);
      expect(restored.fiscalMonth, form.fiscalMonth);
      expect(restored.companySize, 100);
      expect(restored.usageType, LeaveUsageType.quarterDay);
      expect(restored.breakEnabled, isTrue);
      expect(restored.breakStart, form.breakStart);
      expect(
        restored.days['MONDAY']!.start.totalMinutes,
        form.days['MONDAY']!.start.totalMinutes,
      );
      expect(restored.days['SATURDAY']!.enabled, isFalse);
    });
  });

  group('재인증 확인 토큰(JWT) 읽기', () {
    test('이 사용자의 REAUTH 토큰이고 유효시간 안이면 유효', () {
      final token = _makeJwt({
        'tokenType': 'REAUTH',
        'sub': '1',
        'exp': now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000,
      });
      expect(isReauthTokenValidFor(token, 1, now: now), isTrue);
      expect(reauthRemainingMinutes(token, now: now), 5);
    });

    test('다른 사용자·다른 토큰 종류·만료된 토큰은 무효', () {
      final futureExp = now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;
      expect(
        isReauthTokenValidFor(
          _makeJwt({'tokenType': 'REAUTH', 'sub': '2', 'exp': futureExp}),
          1,
          now: now,
        ),
        isFalse,
      );
      expect(
        isReauthTokenValidFor(
          _makeJwt({'tokenType': 'ACCESS', 'sub': '1', 'exp': futureExp}),
          1,
          now: now,
        ),
        isFalse,
      );
      final expired = _makeJwt({
        'tokenType': 'REAUTH',
        'sub': '1',
        'exp': now.subtract(const Duration(seconds: 1)).millisecondsSinceEpoch ~/ 1000,
      });
      expect(isReauthTokenValidFor(expired, 1, now: now), isFalse);
      expect(reauthRemainingMinutes(expired, now: now), 0);
    });

    test('형식이 아닌 토큰은 null/false, 남은 분은 올림', () {
      expect(decodeJwtPayload('not-a-jwt'), isNull);
      expect(isReauthTokenValidFor('not-a-jwt', 1, now: now), isFalse);
      final token = _makeJwt({
        'tokenType': 'REAUTH',
        'sub': '1',
        'exp': now.add(const Duration(minutes: 4, seconds: 1)).millisecondsSinceEpoch ~/ 1000,
      });
      expect(reauthRemainingMinutes(token, now: now), 5);
    });
  });

  group('initialAccrualPeriod — 미입력 첫 입력 카드 기간(서버 INITIAL 기간 규칙)', () {
    test('월차 — 입사일 ~ 1주년 전날', () {
      final period = initialAccrualPeriod(
        LeaveType.monthly,
        _policy(hireDate: '2026-03-01'),
        DateTime(2027, 1, 1),
      )!;
      expect(period.start, '2026-03-01');
      expect(period.end, '2027-02-28');
    });

    test('연차(입사일 기준) — 마지막 기념일 ~ 다음 기념일 전날', () {
      final period = initialAccrualPeriod(
        LeaveType.annual,
        _policy(basis: 1, hireDate: '2025-03-01'),
        DateTime(2027, 1, 1),
      )!;
      expect(period.start, '2026-03-01');
      expect(period.end, '2027-02-28');
    });

    test('연차(회계연도 기준) — 회계연도 시작일 ~ 말일', () {
      final period = initialAccrualPeriod(
        LeaveType.annual,
        _policy(basis: 2, fiscalMonth: 1, hireDate: '2025-03-01'),
        DateTime(2027, 1, 1),
      )!;
      expect(period.start, '2027-01-01');
      expect(period.end, '2027-12-31');
    });

    test('2/29 입사자는 비윤년에 3/1 로 올린다', () {
      // 2024-02-29 입사 → 1주년은 2025-03-01 → 월차 만료는 그 전날(2025-02-28)
      final period = initialAccrualPeriod(
        LeaveType.monthly,
        _policy(hireDate: '2024-02-29'),
        DateTime(2025, 1, 1),
      )!;
      expect(period.start, '2024-02-29');
      expect(period.end, '2025-02-28');
    });
  });
}

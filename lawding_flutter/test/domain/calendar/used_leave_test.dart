import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/calendar/used_leave.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';

void main() {
  group('단위·안내 문구 (usedLeave.ts 1:1)', () {
    test('usageUnitTitle / usageUnitError', () {
      expect(usageUnitTitle(LeaveUsageType.fullDay), '연차(1일) 단위');
      expect(usageUnitTitle(LeaveUsageType.halfDay), '반차(0.5일) 단위');
      expect(usageUnitTitle(LeaveUsageType.quarterDay), '반반차(0.25일) 단위');
      expect(usageUnitTitle(LeaveUsageType.hourly), '시간(시·분) 단위');
      expect(usageUnitError(LeaveUsageType.fullDay), '연차(1일) 단위로 입력해 주세요. 예: 1, 2, 3');
      expect(usageUnitError(LeaveUsageType.halfDay), '반차(0.5일) 단위로 입력해 주세요. 예: 0.5, 1, 1.5');
      expect(usageUnitError(LeaveUsageType.quarterDay), '반반차(0.25일) 단위로 입력해 주세요. 예: 0.25, 0.5, 0.75, 1');
      expect(usageUnitError(LeaveUsageType.hourly), '일수는 숫자로 입력해 주세요. 예: 0.375');
    });

    test('usageStepDays — FULL 1 / HALF 0.5 / QUARTER 0.25 / HOURLY 0.25', () {
      expect(usageStepDays(LeaveUsageType.fullDay), 1);
      expect(usageStepDays(LeaveUsageType.halfDay), 0.5);
      expect(usageStepDays(LeaveUsageType.quarterDay), 0.25);
      expect(usageStepDays(LeaveUsageType.hourly), 0.25);
      expect(usageStepDays(null), 0.25);
    });

    test('usageInputGuide — 모드·단위별 문구', () {
      expect(
        usageInputGuide(LeaveUsageType.hourly, 8, UsedLeaveMode.hours),
        '시간과 분으로 입력하면 하루 평균 근로시간(8시간) 기준 일수로 바꿔 함께 맞춰요.',
      );
      expect(
        usageInputGuide(LeaveUsageType.fullDay, 8),
        '일수로 입력해요. 1일 단위로 입력하고, 1일 = 8시간이에요.',
      );
      expect(
        usageInputGuide(LeaveUsageType.halfDay, 8),
        '일수로 입력해요. 반차(0.5일) 단위로 입력하고, 0.5일 = 4시간이에요.',
      );
      expect(
        usageInputGuide(LeaveUsageType.quarterDay, 8),
        '일수로 입력해요. 반반차(0.25일) 단위로 입력하고, 0.25일 = 2시간이에요.',
      );
      expect(
        usageInputGuide(LeaveUsageType.hourly, 8),
        '사용한 연차일수를 입력해주세요. - 또는 +버튼으로 입력하거나, 0.375일 처럼 직접 입력할 수도 있어요.',
      );
    });

    test('usageQuickOptions — 단위별 빠른 선택 칩', () {
      expect(
        usageQuickOptions(LeaveUsageType.fullDay, 8).map((e) => e.label).toList(),
        ['1일', '2일', '3일'],
      );
      expect(
        usageQuickOptions(LeaveUsageType.halfDay, 8).map((e) => e.label).toList(),
        ['반차 (0.5일)', '1일', '1.5일'],
      );
      expect(
        usageQuickOptions(LeaveUsageType.quarterDay, 8).map((e) => e.label).toList(),
        ['반반차 (0.25일)', '반차 (0.5일)', '0.75일', '1일'],
      );
      final hourly = usageQuickOptions(LeaveUsageType.hourly, 8);
      expect(hourly.map((e) => e.label).toList(), ['1시간', '2시간', '4시간', '하루 (8시간)']);
      expect(hourly.map((e) => e.days).toList(), [0.125, 0.25, 0.5, 1.0]);
      final hourly75 = usageQuickOptions(LeaveUsageType.hourly, 7.5);
      expect(hourly75.last.label, '하루 (7.5시간)');
    });
  });

  group('parseUsedLeave — 일수 기본', () {
    test('비어 있으면 오류 없음·0일', () {
      final parsed = parseUsedLeave(
        emptyUsedLeaveInput(),
        LeaveUsageType.hourly,
        8,
      );
      expect(parsed.days, 0);
      expect(parsed.minutes, 0);
      expect(parsed.error, isNull);
      expect(parsed.entered, isFalse);
    });

    test('시간 단위 일수 직접 입력 — 0.375일 = 3시간(180분)', () {
      final parsed = parseUsedLeave(
        const UsedLeaveInput(days: '0.375', hours: '', minutes: ''),
        LeaveUsageType.hourly,
        8,
      );
      expect(parsed.error, isNull);
      expect(parsed.days, 0.375);
      expect(parsed.minutes, 180);
      expect(parsed.entered, isTrue);
      expect(usedLeaveSummary(parsed, LeaveUsageType.hourly), '0.375일 = 3시간');
    });

    test('반차·반반차는 단위 배수 검증', () {
      final halfOk = parseUsedLeave(
        const UsedLeaveInput(days: '1.5', hours: '', minutes: ''),
        LeaveUsageType.halfDay,
        8,
      );
      expect(halfOk.error, isNull);
      expect(halfOk.minutes, 720);

      final halfBad = parseUsedLeave(
        const UsedLeaveInput(days: '0.3', hours: '', minutes: ''),
        LeaveUsageType.halfDay,
        8,
      );
      expect(halfBad.error, '반차(0.5일) 단위로 입력해 주세요. 예: 0.5, 1, 1.5');

      final quarterBad = parseUsedLeave(
        const UsedLeaveInput(days: '0.3', hours: '', minutes: ''),
        LeaveUsageType.quarterDay,
        8,
      );
      expect(quarterBad.error, '반반차(0.25일) 단위로 입력해 주세요. 예: 0.25, 0.5, 0.75, 1');

      final fullBad = parseUsedLeave(
        const UsedLeaveInput(days: '0.5', hours: '', minutes: ''),
        LeaveUsageType.fullDay,
        8,
      );
      expect(fullBad.error, '연차(1일) 단위로 입력해 주세요. 예: 1, 2, 3');
    });

    test('음수·숫자가 아니면 오류', () {
      final parsed = parseUsedLeave(
        const UsedLeaveInput(days: 'abc', hours: '', minutes: ''),
        LeaveUsageType.hourly,
        8,
      );
      expect(parsed.error, '사용한 연차를 다시 확인해 주세요.');
      expect(parsed.entered, isTrue);
    });
  });

  group('parseUsedLeave — 시간·분 직접 입력 모드 (HOURLY)', () {
    test('1시간 30분 → 90분, 일수 0.187 (소수 3자리 내림)', () {
      final parsed = parseUsedLeave(
        const UsedLeaveInput(days: '', hours: '1', minutes: '30'),
        LeaveUsageType.hourly,
        8,
        UsedLeaveMode.hours,
      );
      expect(parsed.error, isNull);
      expect(parsed.minutes, 90);
      expect(parsed.days, 0.187);
      expect(usedLeaveSummary(parsed, LeaveUsageType.hourly, UsedLeaveMode.hours), '1시간 30분 = 약 0.187일');
    });

    test('분은 0~59만, 시간·분은 정수만', () {
      final overMin = parseUsedLeave(
        const UsedLeaveInput(days: '', hours: '1', minutes: '60'),
        LeaveUsageType.hourly,
        8,
        UsedLeaveMode.hours,
      );
      expect(overMin.error, '분은 0~59 사이로 입력해 주세요.');

      final decimal = parseUsedLeave(
        const UsedLeaveInput(days: '', hours: '1.5', minutes: '0'),
        LeaveUsageType.hourly,
        8,
        UsedLeaveMode.hours,
      );
      expect(decimal.error, '시간과 분은 숫자로 입력해 주세요.');
    });

    test('시간 모드는 HOURLY 가 아니면 무시하고 일수로 계산', () {
      final parsed = parseUsedLeave(
        const UsedLeaveInput(days: '0.5', hours: '3', minutes: '0'),
        LeaveUsageType.halfDay,
        8,
        UsedLeaveMode.hours,
      );
      expect(parsed.error, isNull);
      expect(parsed.minutes, 240);
    });
  });

  group('일수 ↔ 시간·분 동기화', () {
    test('hoursMinutesTextFromDays — 서버 올림 규칙과 같은 분 기준', () {
      final hm = hoursMinutesTextFromDays('0.25', 8);
      expect(hm.hours, '2');
      expect(hm.minutes, '0');
      final half = hoursMinutesTextFromDays('0.375', 8);
      expect(half.hours, '3');
      expect(half.minutes, '0');
      final oneAndHalf = hoursMinutesTextFromDays('0.187', 8);
      expect(oneAndHalf.hours, '1');
      expect(oneAndHalf.minutes, '30'); // ceil(0.187*480)=90
      expect(hoursMinutesTextFromDays('', 8).hours, '');
      expect(hoursMinutesTextFromDays('0', 8).hours, '0');
    });

    test('daysTextFromHoursMinutes — 소수 3자리 내림', () {
      expect(daysTextFromHoursMinutes('2', '0', 8), '0.25');
      expect(daysTextFromHoursMinutes('1', '30', 8), '0.187');
      expect(daysTextFromHoursMinutes('', '', 8), '');
      expect(daysTextFromHoursMinutes('0', '0', 8), '0');
      expect(daysTextFromHoursMinutes('1', '60', 8), '');
      expect(daysTextFromHoursMinutes('1.5', '0', 8), '');
    });

    test('formatTotalHoursText', () {
      expect(formatTotalHoursText(0), '0시간');
      expect(formatTotalHoursText(180), '3시간');
      expect(formatTotalHoursText(600), '10시간');
      expect(formatTotalHoursText(90), '1시간 30분');
    });
  });
}

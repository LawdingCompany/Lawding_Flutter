import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/calendar/calendar_formatters.dart';

void main() {
  group('날짜·시간 포맷 (calendarUtils 1:1)', () {
    test('toYmd / parseYmd / toLocalDateTimeString', () {
      expect(toYmd(DateTime(2027, 1, 1)), '2027-01-01');
      final parsed = parseYmd('2026-12-30');
      expect(parsed, isNotNull);
      expect(parsed!.year, 2026);
      expect(parsed.month, 12);
      expect(parsed.day, 30);
      expect(parseYmd(null), isNull);
      expect(parseYmd(''), isNull);
      expect(
        toLocalDateTimeString(DateTime(2027, 1, 1, 11, 30, 5)),
        '2027-01-01T11:30:05',
      );
    });

    test('formatMonthDay / formatFullDate / formatYearMonth / weekdayKo', () {
      final d = DateTime(2026, 12, 30);
      expect(weekdayKo(d), '수');
      expect(formatMonthDay(d), '12월 30일 (수)');
      expect(formatFullDate(d), '2026년 12월 30일 (수)');
      expect(formatYearMonth(d), '2026년 12월');
    });

    test('formatTimeKo — 오전/오후 12시 경계', () {
      expect(formatTimeKo(0, 0), '오전 12:00');
      expect(formatTimeKo(9, 0), '오전 9:00');
      expect(formatTimeKo(11, 5), '오전 11:05');
      expect(formatTimeKo(12, 0), '오후 12:00');
      expect(formatTimeKo(13, 30), '오후 1:30');
      expect(formatTimeKo(18, 0), '오후 6:00');
      expect(formatTimeKo(23, 59), '오후 11:59');
    });

    test('parseHHMM / toHHMMSS', () {
      expect(parseHHMM('09:30'), const TimeValue(9, 30));
      expect(parseHHMM('18:00:00'), const TimeValue(18, 0));
      expect(parseHHMM(null), const TimeValue(9, 0));
      expect(parseHHMM('', fallback: const TimeValue(12, 0)),
          const TimeValue(12, 0));
      expect(toHHMMSS(9, 5), '09:05:00');
      expect(toHHMMSS(18, 0), '18:00:00');
    });

    test('trimNumber — 불필요한 0 제거·반올림·-0 처리', () {
      expect(trimNumber(15, 2), '15');
      expect(trimNumber(7.5, 2), '7.5');
      expect(trimNumber(15.25, 3), '15.25');
      expect(trimNumber(0.1875, 2), '0.19');
      expect(trimNumber(0.375, 3), '0.375');
      expect(trimNumber(0, 3), '0');
      expect(trimNumber(-0.0004, 3), '0');
      expect(trimNumber(13.78, 2), '13.78');
    });

    test('dayMinutesOf / daysToMinutesCeil — 서버 올림 기준', () {
      expect(dayMinutesOf(null), 480);
      expect(dayMinutesOf(0), 480);
      expect(dayMinutesOf(7.5), 450);
      expect(daysToMinutesCeil(0.25, 8), 120);
      expect(daysToMinutesCeil(0.375, 8), 180);
      expect(daysToMinutesCeil(1.25, 8), 600);
      expect(daysToMinutesCeil(0.187, 8), 90);
      expect(daysToMinutesCeil(0, 8), 0);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/calendar/calendar_formatters.dart';
import 'package:lawding_flutter/domain/calendar/calendar_math.dart';
import 'package:lawding_flutter/domain/calendar/week_row_model.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';

CalendarEventEntity _ev({
  required int id,
  required String title,
  required DateTime start,
  required DateTime end,
  bool isAllDay = false,
  bool isLeaveEvent = false,
  int usedLeaveMinutes = 0,
  EventColorCode? color,
}) {
  return CalendarEventEntity(
    id: id,
    title: title,
    description: '',
    startDatetime: start,
    endDatetime: end,
    usedLeaveMinutes: usedLeaveMinutes,
    isAllDay: isAllDay,
    isLeaveEvent: isLeaveEvent,
    color: color,
  );
}

void main() {
  // 2027년 1월: 1일(금) 시작 → 앞 빈칸 5칸(12/27 일 ~ 12/31 목), 6주(42칸)
  final grid = buildMonthGrid(2027, 1);

  List<WeekRowModel> rows(
    List<CalendarEventEntity> events, {
    int laneCap = 3,
    Map<String, String> holidays = const {},
  }) {
    return buildWeekRows(
      grid: grid,
      viewYear: 2027,
      viewMonth: 1,
      events: events,
      holidayMap: holidays,
      laneCapOf: (_) => laneCap,
    );
  }

  group('월 그리드', () {
    test('일요일 시작 그리드 — 2027년 1월은 6주(42칸), 첫 칸은 2026-12-27 일요일', () {
      expect(grid.length, 42);
      expect(toYmd(grid.first), '2026-12-27');
      expect(grid.first.weekday, DateTime.sunday);
      expect(toYmd(grid.last), '2027-02-06');
    });

    test('2027년 2월은 1일이 월요일 → 5주(35칸)', () {
      final feb = buildMonthGrid(2027, 2);
      expect(feb.length, 35);
      expect(toYmd(feb.first), '2027-01-31');
      expect(feb.first.weekday, DateTime.sunday);
    });
  });

  group('다일 막대 바 — 레인 분리', () {
    test('같은 주에서 겹치는 두 막대는 lane 0·1 로 갈라지고, 앞 막대가 끝난 뒤 시작하는 막대는 lane 0 재사용', () {
      final events = [
        _ev(
          id: 1,
          title: 'A',
          start: DateTime(2027, 1, 4, 9),
          end: DateTime(2027, 1, 6, 18),
        ),
        _ev(
          id: 2,
          title: 'B',
          start: DateTime(2027, 1, 5, 9),
          end: DateTime(2027, 1, 7, 18),
        ),
        _ev(
          id: 3,
          title: 'C',
          start: DateTime(2027, 1, 7, 9),
          end: DateTime(2027, 1, 8, 18),
        ),
      ];
      final weekRows = rows(events);
      // 1/4~1/10 주는 두 번째 row(인덱스 1)
      final row = weekRows[1];
      final a = row.bars.firstWhere((b) => b.event.id == 1);
      final b = row.bars.firstWhere((b) => b.event.id == 2);
      final c = row.bars.firstWhere((b) => b.event.id == 3);

      expect(a.lane, 0);
      expect(a.colStart, 1); // 월요일
      expect(a.colEnd, 3); // 수요일
      expect(b.lane, 1);
      expect(b.colStart, 2);
      expect(b.colEnd, 4);
      // C 는 B(2~4열)와 4열에서 겹치지만 A(1~3열)가 끝난 뒤라 lane 0 을 다시 쓴다
      expect(c.lane, 0);
      expect(c.colStart, 4);
      expect(c.colEnd, 5);

      // 겹치는 칸(화·수)은 레인 2개
      expect(row.cells[2].laneCount, 2);
      expect(row.cells[3].laneCount, 2);
      // 목요일은 B(lane 1)와 C(lane 0)가 함께 지난다
      expect(row.cells[4].laneCount, 2);
      // 금요일은 C 만 지난다
      expect(row.cells[5].laneCount, 1);
    });

    test('앞 막대와 겹치지 않으면 lane 0 을 다시 쓴다', () {
      final events = [
        _ev(
          id: 1,
          title: 'A',
          start: DateTime(2027, 1, 4, 9),
          end: DateTime(2027, 1, 5, 18),
        ),
        _ev(
          id: 2,
          title: 'B',
          start: DateTime(2027, 1, 6, 9),
          end: DateTime(2027, 1, 7, 18),
        ),
      ];
      final row = rows(events)[1];
      expect(row.bars.firstWhere((b) => b.event.id == 1).lane, 0);
      expect(row.bars.firstWhere((b) => b.event.id == 2).lane, 0);
      expect(row.cells[1].laneCount, 1);
      expect(row.cells[3].laneCount, 1);
    });

    test('레인 상한을 넘은 막대는 그 날 hiddenMulti 로 합산되고 막대로 그리지 않는다', () {
      final events = [
        for (var i = 1; i <= 4; i++)
          _ev(
            id: i,
            title: '겹침$i',
            start: DateTime(2027, 1, 4, 9),
            end: DateTime(2027, 1, 6, 18),
          ),
      ];
      final rows3 = rows(events, laneCap: 3);
      final row = rows3[1];
      expect(row.bars.length, 3);
      expect(row.bars.map((b) => b.lane).toList(), [0, 1, 2]);
      // 막대로 못 그린 1건이 4·5·6일 칸에 hiddenMulti 로 잡힌다
      expect(row.cells[1].hiddenMulti, 1);
      expect(row.cells[2].hiddenMulti, 1);
      expect(row.cells[3].hiddenMulti, 1);
      expect(row.cells[4].hiddenMulti, 0);
      // laneCount 는 그려진 막대 레인만 센다(3)
      expect(row.cells[1].laneCount, 3);

      final rows4 = rows(events, laneCap: 4);
      expect(rows4[1].bars.length, 4);
      expect(rows4[1].cells[1].hiddenMulti, 0);
    });
  });

  group('주 경계 · 월 경계', () {
    test('금~화 일정은 첫 주에서 토요일(colEnd 6)까지 이어지고 다음 주 일요일(0열)부터 계속된다', () {
      final ev = _ev(
        id: 10,
        title: '겨울휴가',
        start: DateTime(2027, 1, 1, 9),
        end: DateTime(2027, 1, 5, 18),
        isAllDay: true,
        isLeaveEvent: true,
      );
      final weekRows = rows([ev]);

      // row 0: 12/27~1/2 — 이 달 칸은 1/1(금, 5열)·1/2(토, 6열)
      final bar0 = weekRows[0].bars.single;
      expect(bar0.colStart, 5);
      expect(bar0.colEnd, 6);
      expect(bar0.continuesLeft, isFalse, reason: '일정 시작일(1/1)에서 시작한다');
      expect(bar0.continuesRight, isTrue, reason: '다음 주로 이어진다');

      // row 1: 1/3~1/9 — 1/3(일, 0열)~1/5(화, 2열)
      final bar1 = weekRows[1].bars.single;
      expect(bar1.colStart, 0);
      expect(bar1.colEnd, 2);
      expect(bar1.continuesLeft, isTrue, reason: '앞 주에서 이어졌다');
      expect(bar1.continuesRight, isFalse);
    });

    test('이 달 밖 칸은 이 달 범위로 잘라 그리고, 밖 칸에는 하루 일정·공휴일이 없다', () {
      // 12/30 ~ 1/2 : 1월 그리드에서는 1/1(금)~1/2(토)만 보인다
      final ev = _ev(
        id: 11,
        title: '연말',
        start: DateTime(2026, 12, 30, 9),
        end: DateTime(2027, 1, 2, 18),
      );
      final weekRows = rows(
        [ev],
        holidays: {'2026-12-31': '밖공휴일', '2027-01-01': '신정'},
      );
      final row0 = weekRows[0];
      final bar = row0.bars.single;
      expect(bar.colStart, 5);
      expect(bar.colEnd, 6);
      // 앞은 이 달 밖(12월)에서 이어졌다 → 왼쪽 직각
      expect(bar.continuesLeft, isTrue);
      expect(bar.continuesRight, isFalse);

      // 이 달 밖(12/31) 칸: 공휴일 이름 없음, 하루 일정 없음
      expect(row0.cells[4].inMonth, isFalse);
      expect(row0.cells[4].holidayName, isNull);
      // 이 달 안(1/1) 칸: 공휴일 이름 있음
      expect(row0.cells[5].inMonth, isTrue);
      expect(row0.cells[5].holidayName, '신정');
      expect(row0.cells[6].holidayName, isNull);
    });

    test('여러 주에 걸친 막대는 주마다 BarSegment key 가 다르다', () {
      final ev = _ev(
        id: 12,
        title: '장기휴가',
        start: DateTime(2027, 1, 4, 9),
        end: DateTime(2027, 1, 19, 18),
      );
      final weekRows = rows([ev]);
      final keys = <String>[];
      for (final row in weekRows) {
        for (final b in row.bars) {
          keys.add(b.key);
        }
      }
      expect(keys.length, greaterThanOrEqualTo(3));
      expect(keys.toSet().length, keys.length);
    });
  });

  group('하루 일정 칩 · +N개 더보기', () {
    test('하루 일정은 종일 먼저, 그다음 시작 시각 오름차순으로 정렬한다', () {
      final events = [
        _ev(
          id: 1,
          title: '오후반차',
          start: DateTime(2027, 1, 4, 13),
          end: DateTime(2027, 1, 4, 18),
        ),
        _ev(
          id: 2,
          title: '종일행사',
          start: DateTime(2027, 1, 4, 0),
          end: DateTime(2027, 1, 4, 23, 59, 59),
          isAllDay: true,
        ),
        _ev(
          id: 3,
          title: '오전반차',
          start: DateTime(2027, 1, 4, 9),
          end: DateTime(2027, 1, 4, 13),
        ),
      ];
      final cell = rows(events)[1].cells[1];
      expect(cell.singles.map((e) => e.title).toList(), ['종일행사', '오전반차', '오후반차']);
    });

    test('칸에 5건이면 3줄 기준 보이는 칩 2건 + 더보기 3건', () {
      final events = [
        for (var i = 0; i < 5; i++)
          _ev(
            id: 100 + i,
            title: '일정$i',
            start: DateTime(2027, 1, 4, 9 + i),
            end: DateTime(2027, 1, 4, 10 + i),
          ),
      ];
      final cell = rows(events)[1].cells[1];
      final visible = visibleSinglesForCell(cell, 3);
      expect(visible.visible.length, 2);
      expect(visible.hiddenCount, 3);
    });

    test('막대 레인이 1개면 하루 칩 자리가 줄어 4건일 때 보이는 칩 1건 + 더보기 3건', () {
      final events = [
        _ev(
          id: 1,
          title: '막대',
          start: DateTime(2027, 1, 4, 9),
          end: DateTime(2027, 1, 6, 18),
        ),
        for (var i = 0; i < 4; i++)
          _ev(
            id: 200 + i,
            title: '하루$i',
            start: DateTime(2027, 1, 5, 9 + i),
            end: DateTime(2027, 1, 5, 10 + i),
          ),
      ];
      final row = rows(events)[1];
      final cell = row.cells[2]; // 화요일: 막대 1개 + 하루 일정 4개
      expect(cell.laneCount, 1);
      final visible = visibleSinglesForCell(cell, 3);
      expect(visible.visible.length, 1);
      expect(visible.hiddenCount, 3);
    });

    test('레인이 꽉 차면(3/3) 칩 자리가 없어 모두 더보기로 넘어간다', () {
      final events = [
        for (var i = 1; i <= 3; i++)
          _ev(
            id: i,
            title: '막대$i',
            start: DateTime(2027, 1, 4, 9),
            end: DateTime(2027, 1, 6, 18),
          ),
        _ev(
          id: 50,
          title: '하루',
          start: DateTime(2027, 1, 5, 9),
          end: DateTime(2027, 1, 5, 10),
        ),
      ];
      final cell = rows(events)[1].cells[2];
      expect(cell.laneCount, 3);
      final visible = visibleSinglesForCell(cell, 3);
      expect(visible.visible, isEmpty);
      expect(visible.hiddenCount, 1);
    });

    test('이번 달 밖 칸에는 하루 일정을 담지 않는다', () {
      final ev = _ev(
        id: 1,
        title: '12월 일정',
        start: DateTime(2026, 12, 28, 9),
        end: DateTime(2026, 12, 28, 10),
      );
      final row = rows([ev])[0];
      expect(row.cells[1].inMonth, isFalse);
      expect(row.cells[1].singles, isEmpty);
    });
  });

  group('일정 유틸', () {
    test('eventOccursOnDay — 종료일을 포함해 하루 단위로 걸친다', () {
      final ev = _ev(
        id: 1,
        title: 'A',
        start: DateTime(2027, 1, 1, 9),
        end: DateTime(2027, 1, 3, 18),
      );
      expect(eventOccursOnDay(ev, DateTime(2026, 12, 31)), isFalse);
      expect(eventOccursOnDay(ev, DateTime(2027, 1, 1)), isTrue);
      expect(eventOccursOnDay(ev, DateTime(2027, 1, 3)), isTrue);
      expect(eventOccursOnDay(ev, DateTime(2027, 1, 4)), isFalse);
    });

    test('eventRangeText — 하루/여러 날, 종일/시간 문구', () {
      final oneDay = _ev(
        id: 1,
        title: 'A',
        start: DateTime(2027, 1, 4, 9),
        end: DateTime(2027, 1, 4, 18),
      );
      expect(eventRangeText(oneDay), '1월 4일 (월) · 오전 9:00 ~ 오후 6:00');

      final allDayMulti = _ev(
        id: 2,
        title: 'B',
        start: DateTime(2027, 1, 4, 0),
        end: DateTime(2027, 1, 5, 23, 59, 59),
        isAllDay: true,
      );
      expect(eventRangeText(allDayMulti), '1월 4일 (월) ~ 1월 5일 (화) · 종일');

      final multi = _ev(
        id: 3,
        title: 'C',
        start: DateTime(2027, 1, 4, 9),
        end: DateTime(2027, 1, 5, 18),
      );
      expect(
        eventRangeText(multi),
        '1월 4일 (월) 09:00 ~ 1월 5일 (화) 18:00',
      );
    });

    test('formatLeaveDuration — 하루 8시간 기준 분→일·시간·분', () {
      expect(formatLeaveDuration(0, 8), '0일');
      expect(formatLeaveDuration(null, 8), '0일');
      expect(formatLeaveDuration(240, 8), '4시간');
      expect(formatLeaveDuration(270, 8), '4시간 30분');
      expect(formatLeaveDuration(480, 8), '1일');
      expect(formatLeaveDuration(1230, 8), '2일 4시간 30분');
      expect(formatLeaveDuration(480, null), '1일');
    });

    test('unitMinutesFor — 사용 단위별 분(시간 단위는 0)', () {
      expect(unitMinutesFor(LeaveUsageType.fullDay, 8), 480);
      expect(unitMinutesFor(LeaveUsageType.halfDay, 8), 240);
      expect(unitMinutesFor(LeaveUsageType.quarterDay, 8), 120);
      expect(unitMinutesFor(LeaveUsageType.hourly, 8), 0);
      expect(unitMinutesFor(null, 8), 0);
    });
  });
}

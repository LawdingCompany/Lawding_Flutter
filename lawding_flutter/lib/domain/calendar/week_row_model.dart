import 'dart:math' as math;

import '../entities/calendar_event.dart';
import 'calendar_formatters.dart';
import 'calendar_math.dart';

/// 웹 `CalendarView.tsx` 의 주(일~토) row 모델 계산을 순수 Dart 로 1:1 이식.
///
/// · 2일 이상 일정은 주 row 마다 칸을 가로지르는 단일 막대 바([BarSegment])로 자른다
/// · 레인(lane)은 주 row 안에서 겹치지 않는 가장 낮은 줄에 배정한다
/// · 하루 일정은 그 날의 [WeekCellModel.singles] 에 정렬해 담는다(종일 먼저 → 시작 시각 순)
/// · 레인 상한을 넘은 막대는 그 날의 `+N개 더보기`(hiddenMulti)에 합산한다

/// 주 row 에서 막대가 걸치는 구간 1개
class BarSegment {
  final String key;
  final CalendarEventEntity event;

  /// 이번 주 row 에서 막대가 걸치는 첫/끝 열(0=일 … 6=토) — 이 달 칸으로 잘라 낸 범위
  final int colStart;
  final int colEnd;

  /// 세로 줄 — 0부터 겹치지 않게 쌓는다
  final int lane;

  /// 앞 주(또는 앞 달)에서 이어짐 → 왼쪽 끝 직각
  final bool continuesLeft;

  /// 다음 주(또는 다음 달)로 이어짐 → 오른쪽 끝 직각
  final bool continuesRight;

  const BarSegment({
    required this.key,
    required this.event,
    required this.colStart,
    required this.colEnd,
    required this.lane,
    required this.continuesLeft,
    required this.continuesRight,
  });
}

/// 주 row 안의 칸 1개(날짜)
class WeekCellModel {
  final DateTime date;
  final String ymd;
  final bool inMonth;
  final String? holidayName;

  /// 그 날 하루짜리 일정 (다일 일정은 막대 바로 표시)
  final List<CalendarEventEntity> singles;

  /// 그 날을 가로지르는 막대 레인 수 — 하루 일정 칩은 이 아래에서 시작한다
  final int laneCount;

  /// 레인 상한을 넘어 막대로 못 그린 다일 일정 수
  final int hiddenMulti;

  /// 그 날에 걸친 전체 일정 수(막대 + 하루 일정) — 접근성 라벨용
  final int eventCount;

  const WeekCellModel({
    required this.date,
    required this.ymd,
    required this.inMonth,
    required this.holidayName,
    required this.singles,
    required this.laneCount,
    required this.hiddenMulti,
    required this.eventCount,
  });
}

/// 주 row 1개
class WeekRowModel {
  final List<WeekCellModel> cells;
  final List<BarSegment> bars;

  const WeekRowModel({required this.cells, required this.bars});
}

/// 하루 일정 정렬 — 종일 먼저, 그다음 시작 시각 오름차순
int compareDayEvents(CalendarEventEntity a, CalendarEventEntity b) {
  if (a.isAllDay != b.isAllDay) return a.isAllDay ? -1 : 1;
  return a.startDatetime.compareTo(b.startDatetime);
}

/// 하루 칸에 보여 줄 하루 일정과 `+N개 더보기` 수
class VisibleSingles {
  final List<CalendarEventEntity> visible;
  final int hiddenCount;

  const VisibleSingles({required this.visible, required this.hiddenCount});
}

/// 칸 하나(하루)에 들어가는 하루 일정 칩 수 계산 — 웹 `CalendarView.tsx` 와 동일한 규칙
///
/// `capacity` = 그 줄에 들어가는 전체 칩 줄 수(막대 레인 포함, 모바일 3)
/// `singleCapacity = capacity - laneCount`
/// 넘치면 `+N개 더보기` 한 줄을 남기고 `shownCount = max(0, singleCapacity - 1)`
VisibleSingles visibleSinglesForCell(WeekCellModel cell, int capacity) {
  final singleCapacity = math.max(0, capacity - cell.laneCount);
  final shownCount = cell.singles.length <= singleCapacity
      ? cell.singles.length
      : math.max(0, singleCapacity - 1);
  final visible = cell.singles.take(shownCount).toList();
  final hiddenCount = cell.singles.length - shownCount + cell.hiddenMulti;
  return VisibleSingles(visible: visible, hiddenCount: hiddenCount);
}

/// 한 달 그리드를 주 row 모델로 변환한다.
///
/// [laneCapOf] 는 주 row 인덱스별 막대 레인 상한(모바일·태블릿 3, 데스크톱은 칸 높이에서 계산).
List<WeekRowModel> buildWeekRows({
  required List<DateTime> grid,
  required int viewYear,
  required int viewMonth,
  required List<CalendarEventEntity> events,
  required Map<String, String> holidayMap,
  required int Function(int rowIndex) laneCapOf,
  Map<String, int> eventCountByDay = const {},
}) {
  final gridRows = grid.length ~/ 7;

  final spans = events.map((ev) {
    final startYmd = toYmd(startOfDay(ev.startDatetime));
    final endYmd = toYmd(startOfDay(ev.endDatetime));
    return (
      event: ev,
      startYmd: startYmd,
      endYmd: endYmd,
      multi: endYmd.compareTo(startYmd) > 0,
    );
  }).toList();

  final singlesByDay = <String, List<CalendarEventEntity>>{};
  for (final sp in spans) {
    if (sp.multi) continue;
    singlesByDay.putIfAbsent(sp.startYmd, () => []).add(sp.event);
  }
  for (final list in singlesByDay.values) {
    list.sort(compareDayEvents);
  }

  // 레인 배정 순서: 먼저 시작하는 일정 → 더 긴 일정 → id 순 (안정적)
  final multiSpans = spans.where((s) => s.multi).toList()
    ..sort((a, b) {
      final byStart = a.startYmd.compareTo(b.startYmd);
      if (byStart != 0) return byStart;
      final byEnd = b.endYmd.compareTo(a.endYmd);
      if (byEnd != 0) return byEnd;
      return a.event.id.compareTo(b.event.id);
    });

  final rows = <WeekRowModel>[];
  for (var r = 0; r < gridRows; r++) {
    final rowDays = grid.sublist(r * 7, r * 7 + 7);
    final inMonthCols = <int>[];
    for (var i = 0; i < rowDays.length; i++) {
      final d = rowDays[i];
      if (d.year == viewYear && d.month == viewMonth) inMonthCols.add(i);
    }
    final firstIn = inMonthCols.isEmpty ? 0 : inMonthCols.first;
    final lastIn = inMonthCols.isEmpty ? -1 : inMonthCols.last;
    final laneCap = laneCapOf(r);

    final laneEnds = <int>[];
    final bars = <BarSegment>[];
    final coveringByCol = List.generate(rowDays.length, (_) => <int>[]);
    final hiddenMultiByCol = <int, int>{};

    if (lastIn >= 0) {
      final firstYmd = toYmd(rowDays[firstIn]);
      final lastYmd = toYmd(rowDays[lastIn]);
      for (final sp in multiSpans) {
        if (sp.endYmd.compareTo(firstYmd) < 0 ||
            sp.startYmd.compareTo(lastYmd) > 0) {
          continue;
        }
        var colStart = -1;
        var colEnd = -1;
        for (var c = firstIn; c <= lastIn; c++) {
          final ymd = toYmd(rowDays[c]);
          if (sp.startYmd.compareTo(ymd) <= 0 && ymd.compareTo(sp.endYmd) <= 0) {
            if (colStart < 0) colStart = c;
            colEnd = c;
          }
        }
        if (colStart < 0) continue;
        // 이 주 row 에서 겹치지 않는 가장 낮은 레인을 고른다
        var lane = 0;
        while (lane < laneEnds.length && laneEnds[lane] >= colStart) {
          lane += 1;
        }
        if (lane == laneEnds.length) {
          laneEnds.add(colEnd);
        } else {
          laneEnds[lane] = colEnd;
        }
        if (lane >= laneCap) {
          for (var c = colStart; c <= colEnd; c++) {
            hiddenMultiByCol[c] = (hiddenMultiByCol[c] ?? 0) + 1;
          }
          continue;
        }
        bars.add(
          BarSegment(
            key: '${sp.event.id}-$r',
            event: sp.event,
            colStart: colStart,
            colEnd: colEnd,
            lane: lane,
            continuesLeft: sp.startYmd.compareTo(toYmd(rowDays[colStart])) < 0,
            continuesRight: sp.endYmd.compareTo(toYmd(rowDays[colEnd])) > 0,
          ),
        );
        for (var c = colStart; c <= colEnd; c++) {
          coveringByCol[c].add(lane);
        }
      }
    }

    final cells = <WeekCellModel>[];
    for (var c = 0; c < rowDays.length; c++) {
      final d = rowDays[c];
      final ymd = toYmd(d);
      final inMonth = d.year == viewYear && d.month == viewMonth;
      cells.add(
        WeekCellModel(
          date: d,
          ymd: ymd,
          inMonth: inMonth,
          holidayName: inMonth ? holidayMap[ymd] : null,
          singles: inMonth ? (singlesByDay[ymd] ?? const []) : const [],
          laneCount: coveringByCol[c].length,
          hiddenMulti: hiddenMultiByCol[c] ?? 0,
          eventCount: eventCountByDay[ymd] ?? 0,
        ),
      );
    }
    rows.add(WeekRowModel(cells: cells, bars: bars));
  }
  return rows;
}

/// 그리드의 모든 날짜(앞뒤 빈칸 포함)에 걸친 일정 목록 — 웹 `eventsByDay`
Map<String, List<CalendarEventEntity>> eventsByDayMap(
  List<DateTime> grid,
  List<CalendarEventEntity> events,
) {
  final map = <String, List<CalendarEventEntity>>{};
  for (final day in grid) {
    final list = events.where((ev) => eventOccursOnDay(ev, day)).toList()
      ..sort(compareDayEvents);
    if (list.isNotEmpty) map[toYmd(day)] = list;
  }
  return map;
}

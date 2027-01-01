import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../domain/calendar/calendar_formatters.dart';
import '../../../../domain/calendar/calendar_math.dart';
import '../../../../domain/calendar/week_row_model.dart';
import '../../../../domain/entities/calendar_event.dart';
import '../../../../shared/theme/event_colors.dart';
import '../../../../shared/theme/web_tokens.dart';
import '../../../../shared/widgets/web_error_banner.dart';
import '../../../../shared/widgets/web_spinner.dart';

/// 달력 그리드 실측값 — 웹 `GridMetrics` 의 Flutter 대응.
///
/// 웹은 `[data-chip-probe]` 로 칩 높이를 실측하지만, Flutter 는 고정 치수로 같은 결과를 만든다.
/// · compact(<640): 셀 padding 4, 날짜 24, 칩 16·글자 9.5, 공휴일 9, 최소 높이 76, 레인 3
/// · regular(≥640): 셀 padding 8, 날짜 28, 칩 18·글자 11, 공휴일 10.5, 최소 높이 106(넓은 화면은 화면 높이로 채움)
class CalendarGridMetrics {
  final double chipFont;
  final double chipH;
  final double chipGap;

  /// 날짜 칸의 좌우 padding — 막대 바도 시작·종료 칸에서 이만큼 안쪽으로 들어와 하루 칩과 시작선이 같다
  final double padX;

  /// 날짜 칸의 상하 padding
  final double cellPadV;

  /// 날짜 줄 ↔ 아래 블록 사이 간격(웹 `rowGap`)
  final double dayGap;
  final double dateH;
  final double dateFont;
  final double holidayFont;
  final double holidayLineHeight;
  final double minCellH;
  final double chipPadX;

  const CalendarGridMetrics({
    required this.chipFont,
    required this.chipH,
    required this.chipGap,
    required this.padX,
    required this.cellPadV,
    required this.dayGap,
    required this.dateH,
    required this.dateFont,
    required this.holidayFont,
    required this.holidayLineHeight,
    required this.minCellH,
    required this.chipPadX,
  });

  /// 칩 한 줄 피치 = 칩 높이 + 칩 간격
  double get pitch => chipH + chipGap;

  static const CalendarGridMetrics compact = CalendarGridMetrics(
    chipFont: 9.5,
    chipH: 16,
    chipGap: 2,
    padX: 4,
    cellPadV: 4,
    dayGap: 2,
    dateH: 24,
    dateFont: 12,
    holidayFont: 9,
    holidayLineHeight: 1.15,
    minCellH: 76,
    chipPadX: 4,
  );

  static const CalendarGridMetrics regular = CalendarGridMetrics(
    chipFont: 11,
    chipH: 18,
    chipGap: 2,
    padX: 8,
    cellPadV: 8,
    dayGap: 4,
    dateH: 28,
    dateFont: 13,
    holidayFont: 10.5,
    holidayLineHeight: 1.25,
    minCellH: 106,
    chipPadX: 6,
  );

  static CalendarGridMetrics forWidth(double width) =>
      width >= 640 ? regular : compact;

  TextStyle chipTextStyle(EventColorSpec spec) => WebTypography.text(
    size: chipFont,
    weight: 700,
    color: spec.text,
    height: 1.2,
  );

  TextStyle get holidayStyle => WebTypography.text(
    size: holidayFont,
    weight: 700,
    color: WebColors.sunday,
    height: holidayLineHeight,
  );

  TextStyle get moreLabelStyle => WebTypography.text(
    size: chipFont,
    weight: 800,
    color: WebColors.brandDeep,
    height: 1.2,
  );
}

const double _colGap = 4;
const double _rowGap = 4;

/// 달력 카드 — 월 헤더 · 요일 머리 · 주 row 그리드(막대 바·하루 칩·+N개 더보기) · 범례(공휴일만).
class CalendarGridCard extends StatelessWidget {
  final DateTime viewMonth;
  final DateTime today;
  final DateTime selectedDate;
  final List<CalendarEventEntity> events;
  final Map<String, String> holidayMap;
  final bool loading;
  final String error;
  final bool canCreate;
  final bool isWide;
  final double viewportHeight;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onToday;
  final VoidCallback onAddEvent;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<CalendarEventEntity> onEditEvent;
  final ValueChanged<DateTime> onRevealDay;
  final VoidCallback onRetry;

  const CalendarGridCard({
    super.key,
    required this.viewMonth,
    required this.today,
    required this.selectedDate,
    required this.events,
    required this.holidayMap,
    required this.loading,
    required this.error,
    required this.canCreate,
    required this.isWide,
    required this.viewportHeight,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onToday,
    required this.onAddEvent,
    required this.onSelectDay,
    required this.onEditEvent,
    required this.onRevealDay,
    required this.onRetry,
  });

  static const List<String> weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  @override
  Widget build(BuildContext context) {
    final viewYear = viewMonth.year;
    final viewMonthNum = viewMonth.month;
    final grid = buildMonthGrid(viewYear, viewMonthNum);
    final gridRows = grid.length ~/ 7;
    final isCurrentMonth =
        viewYear == today.year && viewMonthNum == today.month;
    final textScaler = MediaQuery.textScalerOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final metrics = CalendarGridMetrics.forWidth(screenWidth);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cardPad = constraints.maxWidth >= 600 ? 20.0 : 12.0;
        // 카드 테두리 1px 이 좌우로 안쪽 여백을 먹으므로 2px 를 뺀다
        final gridWidth = constraints.maxWidth - cardPad * 2 - 2;
        final cellW = (gridWidth - _colGap * 6) / 7;

        // 주 row 별 공휴일 슬롯 높이 실측(공휴일이 없는 주는 0) — 막대 레인·하루 칩 줄 정렬에 쓴다
        final reserves = <double>[];
        for (var r = 0; r < gridRows; r++) {
          reserves.add(
            _measureRowReserve(
              grid.sublist(r * 7, r * 7 + 7),
              viewYear,
              viewMonthNum,
              holidayMap,
              cellW - metrics.padX * 2 - 2,
              metrics,
              textScaler,
            ),
          );
        }

        final rowCaps = <int>[];
        final rowHeights = <double>[];
        if (isWide) {
          // 넓은 화면: 웹 `.ld-cal-grid { height: clamp(480px, calc(100dvh - 266px), 820px) }`
          final gridHeight = (viewportHeight - 266).clamp(480.0, 820.0);
          final rowH = (gridHeight - (gridRows - 1) * _rowGap) / gridRows;
          for (var r = 0; r < gridRows; r++) {
            final inner =
                rowH - metrics.cellPadV * 2 - metrics.dateH - metrics.dayGap;
            final cap = math.max(
              1,
              ((inner - reserves[r] + metrics.chipGap) / metrics.pitch).floor(),
            );
            rowCaps.add(cap);
            rowHeights.add(rowH);
          }
        } else {
          for (var r = 0; r < gridRows; r++) {
            rowCaps.add(3);
          }
        }

        final weekRows = buildWeekRows(
          grid: grid,
          viewYear: viewYear,
          viewMonth: viewMonthNum,
          events: events,
          holidayMap: holidayMap,
          laneCapOf: (r) => rowCaps[r],
          eventCountByDay: {
            for (final entry in eventsByDayMap(grid, events).entries)
              entry.key: entry.value.length,
          },
        );

        if (!isWide) {
          for (var r = 0; r < gridRows; r++) {
            rowHeights.add(
              _contentRowHeight(
                weekRows[r],
                metrics,
                reserves[r],
                rowCaps[r],
              ),
            );
          }
        }

        final todayYmd = toYmd(today);
        final selectedYmd = toYmd(selectedDate);

        return Container(
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.card),
            border: Border.all(color: WebColors.line),
            boxShadow: WebShadows.card,
          ),
          clipBehavior: Clip.antiAlias,
          padding: EdgeInsets.all(cardPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildHeader(context, isCurrentMonth, screenWidth),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildWeekdayHead(metrics, screenWidth),
              ),
              const SizedBox(height: 4),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 16,
                  ),
                  child: WebErrorBanner(message: error, onRetry: onRetry),
                )
              else
                Stack(
                  children: [
                    Column(
                      children: [
                        for (var r = 0; r < gridRows; r++) ...[
                          if (r > 0) const SizedBox(height: _rowGap),
                          SizedBox(
                            height: rowHeights[r],
                            width: gridWidth,
                            child: _WeekRow(
                              row: weekRows[r],
                              rowIndex: r,
                              metrics: metrics,
                              rowHeight: rowHeights[r],
                              cellW: cellW,
                              reserve: reserves[r],
                              capacity: rowCaps[r],
                              todayYmd: todayYmd,
                              selectedYmd: selectedYmd,
                              onSelectDay: onSelectDay,
                              onEditEvent: onEditEvent,
                              onRevealDay: onRevealDay,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (loading)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xB3FFFFFF),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          alignment: Alignment.center,
                          child: const WebSpinner(size: 24),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              // 범례 — 2027-01-01 최신 웹 기준 「공휴일」 하나만
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: WebColors.sunday,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '공휴일',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 600,
                        color: WebColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isCurrentMonth,
    double screenWidth,
  ) {
    final compact = screenWidth < 640;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              _RoundIconButton(
                buttonKey: const ValueKey('cal-prev-month'),
                icon: Icons.chevron_left_rounded,
                semanticLabel: '이전 달',
                onTap: onPrevMonth,
              ),
              Flexible(
                child: SizedBox(
                  width: compact ? 92 : 118,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatYearMonth(viewMonth),
                        maxLines: 1,
                        style: WebTypography.text(
                          size: compact ? 16.5 : 19,
                          weight: 900,
                          color: WebColors.ink,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _RoundIconButton(
                buttonKey: const ValueKey('cal-next-month'),
                icon: Icons.chevron_right_rounded,
                semanticLabel: '다음 달',
                onTap: onNextMonth,
              ),
              if (!isCurrentMonth) ...[
                const SizedBox(width: 4),
                InkWell(
                  key: const ValueKey('cal-today'),
                  onTap: onToday,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: WebColors.surface,
                      borderRadius: BorderRadius.circular(WebRadius.pill),
                      border: Border.all(color: WebColors.brandLine),
                    ),
                    child: Text(
                      '오늘',
                      style: WebTypography.text(
                        size: compact ? 11.5 : 12,
                        weight: 800,
                        color: WebColors.brandDeep,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 6),
        _AddEventCta(
          enabled: canCreate,
          height: compact ? 36 : 40,
          onTap: onAddEvent,
        ),
      ],
    );
  }

  Widget _buildWeekdayHead(CalendarGridMetrics metrics, double screenWidth) {
    final fontSize = screenWidth >= 1536 ? 13.0 : 12.0;
    return Row(
      children: [
        for (var i = 0; i < weekdays.length; i++)
          Expanded(
            child: SizedBox(
              height: 32,
              child: Center(
                child: Text(
                  weekdays[i],
                  style: WebTypography.text(
                    size: fontSize,
                    weight: 800,
                    color: i == 0
                        ? WebColors.sunday
                        : i == 6
                        ? WebColors.saturday
                        : WebColors.weekdayHeader,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 주 row 공휴일 슬롯 예약 높이 — 웹 실측과 같은 규칙:
  /// 공휴일 이름 최대 높이(2줄) + dayGap, 0.5px 올림. 없으면 0.
  static double _measureRowReserve(
    List<DateTime> rowDays,
    int viewYear,
    int viewMonth,
    Map<String, String> holidayMap,
    double maxTextWidth,
    CalendarGridMetrics metrics,
    TextScaler textScaler,
  ) {
    var maxH = 0.0;
    for (final d in rowDays) {
      if (d.year != viewYear || d.month != viewMonth) continue;
      final name = holidayMap[toYmd(d)];
      if (name == null || name.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: name, style: metrics.holidayStyle),
        maxLines: 2,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout(maxWidth: math.max(1.0, maxTextWidth));
      if (painter.height > maxH) maxH = painter.height;
      painter.dispose();
    }
    if (maxH <= 0) return 0;
    return ((maxH + metrics.dayGap) * 2).ceilToDouble() / 2;
  }

  /// 넓지 않은 화면(스크롤)에서 주 row 높이 — 내용이 가장 긴 칸에 맞춘다(최소 높이 보장)
  static double _contentRowHeight(
    WeekRowModel row,
    CalendarGridMetrics m,
    double reserve,
    int capacity,
  ) {
    final slotH = reserve > 0 ? math.max(0.0, reserve - m.dayGap) : 0.0;
    var maxH = m.minCellH;
    for (final cell in row.cells) {
      final res = visibleSinglesForCell(cell, capacity);
      final slotRendered =
          cell.inMonth && (slotH > 0 || cell.holidayName != null);
      final base =
          m.cellPadV +
          m.dateH +
          m.dayGap +
          (slotRendered ? slotH + m.dayGap : 0);
      final children =
          res.visible.length +
          ((cell.inMonth && res.hiddenCount > 0) ? 1 : 0);
      final blockH = children == 0
          ? 0.0
          : children * m.chipH + (children - 1) * m.chipGap;
      final h = base + cell.laneCount * m.pitch + blockH + m.cellPadV;
      if (h > maxH) maxH = h;
    }
    return maxH;
  }
}

class _WeekRow extends StatelessWidget {
  final WeekRowModel row;
  final int rowIndex;
  final CalendarGridMetrics metrics;
  final double rowHeight;
  final double cellW;
  final double reserve;
  final int capacity;
  final String todayYmd;
  final String selectedYmd;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<CalendarEventEntity> onEditEvent;
  final ValueChanged<DateTime> onRevealDay;

  const _WeekRow({
    required this.row,
    required this.rowIndex,
    required this.metrics,
    required this.rowHeight,
    required this.cellW,
    required this.reserve,
    required this.capacity,
    required this.todayYmd,
    required this.selectedYmd,
    required this.onSelectDay,
    required this.onEditEvent,
    required this.onRevealDay,
  });

  @override
  Widget build(BuildContext context) {
    final slotH = reserve > 0 ? math.max(0.0, reserve - metrics.dayGap) : 0.0;
    final laneTop = metrics.cellPadV + metrics.dateH + metrics.dayGap + reserve;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < row.cells.length; i++) ...[
              if (i > 0) const SizedBox(width: _colGap),
              _DayCell(
                cell: row.cells[i],
                metrics: metrics,
                rowHeight: rowHeight,
                cellW: cellW,
                slotH: slotH,
                laneTop: laneTop,
                capacity: capacity,
                todayYmd: todayYmd,
                selectedYmd: selectedYmd,
                onSelectDay: onSelectDay,
                onEditEvent: onEditEvent,
                onRevealDay: onRevealDay,
              ),
            ],
          ],
        ),
        // 다일(2일 이상) 일정 막대 바 — 주 row 위에 칸을 가로질러 겹쳐 그린다
        for (final bar in row.bars)
          Positioned(
            left: bar.colStart * (cellW + _colGap) + metrics.padX,
            top: laneTop + bar.lane * metrics.pitch,
            width:
                (bar.colEnd - bar.colStart + 1) * cellW +
                (bar.colEnd - bar.colStart) * _colGap -
                2 * metrics.padX,
            height: metrics.chipH,
            child: _EventBar(
              bar: bar,
              rowIndex: rowIndex,
              metrics: metrics,
              onTap: () => onEditEvent(bar.event),
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  final WeekCellModel cell;
  final CalendarGridMetrics metrics;
  final double rowHeight;
  final double cellW;
  final double slotH;

  /// 막대 레인 0 의 top — 공휴일 슬롯 예약 높이까지 반영한 값(하루 칩도 이 아래에서 시작한다)
  final double laneTop;
  final int capacity;
  final String todayYmd;
  final String selectedYmd;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<CalendarEventEntity> onEditEvent;
  final ValueChanged<DateTime> onRevealDay;

  const _DayCell({
    required this.cell,
    required this.metrics,
    required this.rowHeight,
    required this.cellW,
    required this.slotH,
    required this.laneTop,
    required this.capacity,
    required this.todayYmd,
    required this.selectedYmd,
    required this.onSelectDay,
    required this.onEditEvent,
    required this.onRevealDay,
  });

  @override
  Widget build(BuildContext context) {
    final day = cell.date;
    final ymd = cell.ymd;
    final isToday = ymd == todayYmd;
    final isSelected = ymd == selectedYmd;
    final isRed = day.weekday == DateTime.sunday || cell.holidayName != null;

    final Color bgColor;
    if (isSelected) {
      bgColor = WebColors.selectedDate;
    } else if (cell.inMonth) {
      bgColor = WebColors.surface;
    } else {
      bgColor = WebColors.cellOutOfMonth;
    }

    final Color textColor;
    if (isToday) {
      textColor = Colors.white;
    } else if (!cell.inMonth) {
      textColor = WebColors.disabledText;
    } else if (isSelected) {
      textColor = WebColors.brandDeep;
    } else if (isRed) {
      textColor = WebColors.sunday;
    } else if (day.weekday == DateTime.saturday) {
      textColor = WebColors.saturday;
    } else {
      textColor = WebColors.inkSoft;
    }

    final badgeSize = metrics.dateH;
    final slotRendered =
        cell.inMonth && (slotH > 0 || cell.holidayName != null);
    final visible = visibleSinglesForCell(cell, capacity);
    final showMore = cell.inMonth && visible.hiddenCount > 0;

    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${formatMonthDay(day)}${isToday ? ' 오늘' : ''}, 일정 ${cell.eventCount}개',
      child: SizedBox(
        key: ValueKey('cal-cell-$ymd'),
        width: cellW,
        height: rowHeight,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(WebRadius.dayCell),
          child: Material(
            color: bgColor,
            child: InkWell(
              onTap: () => onSelectDay(day),
              hoverColor: isSelected ? WebColors.selectedDate : WebColors.cellHover,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned(
                    top: metrics.cellPadV,
                    left: metrics.padX,
                    right: metrics.padX,
                    height: metrics.dateH,
                    child: Center(
                      child: Container(
                        width: badgeSize,
                        height: badgeSize,
                        alignment: Alignment.center,
                        decoration: isToday
                            ? const BoxDecoration(
                                color: WebColors.brandDeep,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x4D0057B8),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              )
                            : null,
                        child: Text(
                          '${day.day}',
                          style: WebTypography.text(
                            size: metrics.dateFont,
                            weight: 800,
                            color: textColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (slotRendered)
                    Positioned(
                      top: metrics.cellPadV + metrics.dateH + metrics.dayGap,
                      left: metrics.padX,
                      right: metrics.padX,
                      height: slotH > 0 ? slotH : null,
                      child: ClipRect(
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: cell.holidayName == null
                              ? null
                              : Text(
                                  cell.holidayName!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: metrics.holidayStyle,
                                ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: laneTop + cell.laneCount * metrics.pitch,
                    left: metrics.padX,
                    right: metrics.padX,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < visible.visible.length; i++) ...[
                          if (i > 0) SizedBox(height: metrics.chipGap),
                          _DayEventChip(
                            event: visible.visible[i],
                            metrics: metrics,
                            onTap: () => onEditEvent(visible.visible[i]),
                          ),
                        ],
                        if (showMore) ...[
                          if (visible.visible.isNotEmpty)
                            SizedBox(height: metrics.chipGap),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _MoreButton(
                              ymd: ymd,
                              day: day,
                              hiddenCount: visible.hiddenCount,
                              totalCount: cell.eventCount,
                              metrics: metrics,
                              onTap: () => onRevealDay(day),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayEventChip extends StatelessWidget {
  final CalendarEventEntity event;
  final CalendarGridMetrics metrics;
  final VoidCallback onTap;

  const _DayEventChip({
    required this.event,
    required this.metrics,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final spec = EventColors.resolve(
      color: event.color,
      isLeaveEvent: event.isLeaveEvent,
    );
    return GestureDetector(
      key: ValueKey('event-chip-${event.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: metrics.chipH,
        padding: EdgeInsets.symmetric(horizontal: metrics.chipPadX),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: spec.bg,
          borderRadius: BorderRadius.circular(WebRadius.chip),
          border: Border.all(color: spec.line),
        ),
        child: Text(
          event.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: metrics.chipTextStyle(spec),
        ),
      ),
    );
  }
}

class _EventBar extends StatelessWidget {
  final BarSegment bar;
  final int rowIndex;
  final CalendarGridMetrics metrics;
  final VoidCallback onTap;

  const _EventBar({
    required this.bar,
    required this.rowIndex,
    required this.metrics,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final spec = EventColors.resolve(
      color: bar.event.color,
      isLeaveEvent: bar.event.isLeaveEvent,
    );
    const radius = Radius.circular(WebRadius.chip);
    final borderRadius = BorderRadius.only(
      topLeft: bar.continuesLeft ? Radius.zero : radius,
      bottomLeft: bar.continuesLeft ? Radius.zero : radius,
      topRight: bar.continuesRight ? Radius.zero : radius,
      bottomRight: bar.continuesRight ? Radius.zero : radius,
    );
    return Semantics(
      button: true,
      label: '${bar.event.title}, ${eventRangeText(bar.event)}',
      child: GestureDetector(
        key: ValueKey('event-bar-${bar.event.id}-$rowIndex'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: metrics.chipPadX),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: spec.bg,
            borderRadius: borderRadius,
            border: Border.all(color: spec.line),
          ),
          child: Text(
            bar.event.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metrics.chipTextStyle(spec),
          ),
        ),
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  final String ymd;
  final DateTime day;
  final int hiddenCount;
  final int totalCount;
  final CalendarGridMetrics metrics;
  final VoidCallback onTap;

  const _MoreButton({
    required this.ymd,
    required this.day,
    required this.hiddenCount,
    required this.totalCount,
    required this.metrics,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final compact = metrics.chipFont < 10;
    return Semantics(
      button: true,
      label: '${formatMonthDay(day)} 일정 $totalCount개 모두 보기',
      child: GestureDetector(
        key: ValueKey('more-$ymd'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: metrics.chipH,
          padding: EdgeInsets.symmetric(horizontal: metrics.chipPadX),
          alignment: Alignment.centerLeft,
          child: Text(
            // sm 이상에서만 「개 더보기」를 붙인다(모바일은 +N)
            '+$hiddenCount${compact ? '' : '개 더보기'}',
            maxLines: 1,
            style: metrics.moreLabelStyle,
          ),
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final Key? buttonKey;
  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  const _RoundIconButton({
    this.buttonKey,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        customBorder: const CircleBorder(),
        hoverColor: WebColors.chipBg,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Icon(icon, size: 20, color: WebColors.gray),
        ),
      ),
    );
  }
}

class _AddEventCta extends StatelessWidget {
  final bool enabled;
  final double height;
  final VoidCallback onTap;

  const _AddEventCta({
    required this.enabled,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: InkWell(
          key: const ValueKey('cal-add-event'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(WebRadius.pill),
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: WebGradients.brand,
              borderRadius: BorderRadius.circular(WebRadius.pill),
              boxShadow: WebShadows.cta,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
                Text(
                  '일정 추가',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

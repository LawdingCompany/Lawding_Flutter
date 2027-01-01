import 'package:flutter/material.dart';

import '../../domain/calendar/calendar_formatters.dart';
import '../theme/web_tokens.dart';

/// 웹 `components/pickers.tsx` 의 `MiniCalendar` 1:1 이식 — 월 이동·오늘 강조·min/max 제한.
///
/// · 헤더: 이전 해 · 이전 달 · `YYYY년 M월` · 다음 달 · 다음 해
/// · 요일 머리 일(빨강)·토(파랑)·평일(회색), 일요일 시작
/// · 선택일 `--brand-deep` 원 + 흰 글자, 오늘은 `--brand-sky` 1px 링
/// · min/max 밖 날짜는 비활성(`#C9CED6`)
class WebMiniCalendar extends StatefulWidget {
  final DateTime? value;
  final ValueChanged<DateTime> onSelect;
  final DateTime? minDate;
  final DateTime? maxDate;
  final DateTime? initialMonth;
  final bool small;

  const WebMiniCalendar({
    super.key,
    required this.value,
    required this.onSelect,
    this.minDate,
    this.maxDate,
    this.initialMonth,
    this.small = false,
  });

  @override
  State<WebMiniCalendar> createState() => _WebMiniCalendarState();
}

class _WebMiniCalendarState extends State<WebMiniCalendar> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final base = widget.value ?? widget.initialMonth ?? DateTime.now();
    _month = DateTime(base.year, base.month, 1);
  }

  @override
  void didUpdateWidget(covariant WebMiniCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value;
    if (value == null) return;
    if (oldWidget.value != null && toYmd(oldWidget.value!) == toYmd(value)) {
      return;
    }
    if (_month.year != value.year || _month.month != value.month) {
      _month = DateTime(value.year, value.month, 1);
    }
  }

  void _move(int yearDelta, int monthDelta) {
    setState(() {
      _month = DateTime(_month.year + yearDelta, _month.month + monthDelta, 1);
    });
  }

  Widget _navButton({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required double width,
    Color color = WebColors.mutedLight,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: SizedBox(
          width: width,
          height: 32,
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final todayYmd = toYmd(DateTime.now());
    final selectedYmd = widget.value != null ? toYmd(widget.value!) : '';
    final minYmd = widget.minDate != null ? toYmd(widget.minDate!) : null;
    final maxYmd = widget.maxDate != null ? toYmd(widget.maxDate!) : null;

    final year = _month.year;
    final mon = _month.month;
    final firstWeekday = DateTime(year, mon, 1).weekday % 7; // 일요일=0
    final daysInMonth = DateTime(year, mon + 1, 0).day;
    final total = ((firstWeekday + daysInMonth) / 7).ceil() * 7;
    final cellHeight = widget.small ? 36.0 : 40.0;

    final rows = <Widget>[];
    for (var row = 0; row < total ~/ 7; row++) {
      final cells = <Widget>[];
      for (var col = 0; col < 7; col++) {
        final i = row * 7 + col;
        final day = DateTime(year, mon, 1 - firstWeekday + i);
        final ymd = toYmd(day);
        final inMonth = day.month == mon;
        final selected = ymd == selectedYmd;
        final isToday = ymd == todayYmd;
        final disabled = (minYmd != null && ymd.compareTo(minYmd) < 0) ||
            (maxYmd != null && ymd.compareTo(maxYmd) > 0);
        final weekendColor = day.weekday == DateTime.sunday
            ? WebColors.sunday
            : day.weekday == DateTime.saturday
                ? WebColors.saturday
                : WebColors.inkSoft;

        Color color;
        if (selected) {
          color = Colors.white;
        } else if (disabled) {
          color = const Color(0xFFC9CED6);
        } else if (inMonth) {
          color = weekendColor;
        } else {
          color = const Color(0xFFC9CED6);
        }

        cells.add(
          Expanded(
            child: Center(
              child: Semantics(
                button: true,
                selected: selected,
                label: '${day.year}년 ${day.month}월 ${day.day}일',
                child: GestureDetector(
                  key: ValueKey('mini-cal-$ymd'),
                  behavior: HitTestBehavior.opaque,
                  onTap: disabled ? null : () => widget.onSelect(day),
                  child: Container(
                    width: 36,
                    height: cellHeight,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                          selected ? WebColors.brandDeep : Colors.transparent,
                      shape: BoxShape.circle,
                      border: !selected && isToday
                          ? Border.all(color: WebColors.brandSky)
                          : null,
                      boxShadow: selected
                          ? const [
                              BoxShadow(
                                color: Color(0x4D0057B8),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      '${day.day}',
                      style: WebTypography.text(
                        size: widget.small ? 12.5 : 13,
                        weight: 600,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      rows.add(Row(children: cells));
    }

    const weekdayHeaders = ['일', '월', '화', '수', '목', '금', '토'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
          child: Row(
            children: [
              _navButton(
                label: '이전 해',
                icon: Icons.keyboard_double_arrow_left_rounded,
                onTap: () => _move(-1, 0),
                width: 28,
              ),
              _navButton(
                label: '이전 달',
                icon: Icons.chevron_left_rounded,
                onTap: () => _move(0, -1),
                width: 32,
                color: WebColors.gray,
              ),
              Expanded(
                child: Center(
                  child: Text(
                    formatYearMonth(_month),
                    style: WebTypography.text(
                      size: 13.5,
                      weight: 800,
                      color: WebColors.ink,
                      letterSpacing: -0.135,
                    ),
                  ),
                ),
              ),
              _navButton(
                label: '다음 달',
                icon: Icons.chevron_right_rounded,
                onTap: () => _move(0, 1),
                width: 32,
                color: WebColors.gray,
              ),
              _navButton(
                label: '다음 해',
                icon: Icons.keyboard_double_arrow_right_rounded,
                onTap: () => _move(1, 0),
                width: 28,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              for (var i = 0; i < weekdayHeaders.length; i++)
                Expanded(
                  child: SizedBox(
                    height: 24,
                    child: Center(
                      child: Text(
                        weekdayHeaders[i],
                        style: WebTypography.text(
                          size: 11,
                          weight: 700,
                          color: i == 0
                              ? WebColors.sunday
                              : i == 6
                                  ? WebColors.saturday
                                  : WebColors.mutedLight,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...rows,
      ],
    );
  }
}

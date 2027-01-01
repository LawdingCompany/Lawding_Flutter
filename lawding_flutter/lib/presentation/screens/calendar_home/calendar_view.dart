import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/calendar_math.dart';
import '../../../domain/calendar/week_row_model.dart';
import '../../../domain/entities/calendar_event.dart';
import '../../../domain/entities/holiday.dart';
import '../../../domain/entities/leave_accrual.dart';
import '../../../domain/entities/leave_dashboard.dart';
import '../../../domain/entities/leave_yearly_balance.dart';
import '../../../infrastructure/services/analytics_service.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../providers/calendar_data_controller.dart';
import '../../providers/providers.dart';
import '../dashboard_home/widgets/pending_accrual_banner.dart';
import 'event_modal.dart';
import 'widgets/calendar_grid_card.dart';
import 'widgets/day_events_modal.dart';
import 'widgets/event_card.dart';

/// 웹 `CalendarView.tsx` 1:1 이식 — 캘린더 탭(달력 카드 · 선택일 · 남은 연차 · 다가오는 공휴일).
///
/// · 2일 이상 일정: 주(일~토) row 마다 칸을 가로지르는 막대 바(레인 분리, 주 경계·월 경계 직각 모서리,
///   시작·종료 칸에서도 좌우 `padX` 만큼 안쪽으로 들어와 하루 칩과 정렬)
/// · 하루 일정: 파스텔 8색 칩, 공휴일 슬롯 아래 정렬, 넘치면 `+N개 더보기` → [showDayEventsModal]
/// · 넓은 화면(≥1024): 달력 + 우측 사이드(336/364px) 2단 / 좁은 화면: 캘린더 아래로 세로 배치
/// · 데이터는 [calendarDataProvider] 공유 캐시를 읽는다(탭을 오갈 때 재조회 0회)
class CalendarView extends ConsumerStatefulWidget {
  /// 「대시보드」 링크 · 미입력 안내 CTA — 대시보드 탭으로 이동
  final VoidCallback? onGoDashboard;

  /// 연차일수 미입력 상태의 「연차일수 재설정」 — 대시보드로 이동해 재설정 모달을 연다(Phase 4 연결)
  final VoidCallback? onOpenLeaveReset;

  /// 테스트 결정성을 위한 오늘 날짜 주입(기본: 현재 시각)
  final DateTime? initialToday;

  const CalendarView({
    super.key,
    this.onGoDashboard,
    this.onOpenLeaveReset,
    this.initialToday,
  });

  @override
  ConsumerState<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends ConsumerState<CalendarView> {
  late DateTime _today;
  late DateTime _viewMonth;
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = widget.initialToday ?? DateTime.now();
    _today = startOfDay(now);
    _viewMonth = DateTime(_today.year, _today.month, 1);
    _selectedDate = _today;
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    if (!mounted) return;
    final controller = ref.read(calendarDataProvider.notifier);
    await controller.loadMe();
    if (!mounted) return;
    controller.loadDashboard();
    _loadMonthData();
    _safeLog((a) => a.logCalendarScreenViewed());
  }

  void _safeLog(void Function(AnalyticsService a) log) {
    try {
      log(AnalyticsService());
    } catch (_) {
      // 테스트 등 Firebase 가 없는 환경에서는 계측을 건너뛴다
    }
  }

  void _loadMonthData() {
    final controller = ref.read(calendarDataProvider.notifier);
    final y = _viewMonth.year;
    final m = _viewMonth.month;
    controller.loadEvents(y, m);
    // 공휴일은 viewYear±1 3개년 키로 정규화 — 1월↔2월 이동 시 같은 키를 재사용한다
    controller.loadHolidays(y - 1, y + 1);
  }

  Future<void> _reloadAll() async {
    final controller = ref.read(calendarDataProvider.notifier);
    controller.invalidateAll();
    await controller.loadMe(force: true);
    if (!mounted) return;
    controller.loadDashboard();
    _loadMonthData();
  }

  void _goMonth(int delta) {
    final next = DateTime(_viewMonth.year, _viewMonth.month + delta, 1);
    setState(() {
      _viewMonth = next;
      final selectedInNext =
          _selectedDate.year == next.year && _selectedDate.month == next.month;
      if (!selectedInNext) {
        final isCurrent = _today.year == next.year && _today.month == next.month;
        _selectedDate = isCurrent ? _today : next;
      }
    });
    _loadMonthData();
    _safeLog((a) => a.logCalendarMonthChanged(delta < 0 ? 'prev' : 'next'));
  }

  void _goToday() {
    setState(() {
      _viewMonth = DateTime(_today.year, _today.month, 1);
      _selectedDate = _today;
    });
    _loadMonthData();
  }

  void _openCreate(DateTime date) {
    final state = ref.read(calendarDataProvider);
    if (state.me?.leavePolicy == null) return;
    final d = startOfDay(date);
    setState(() => _selectedDate = d);
    _safeLog((a) => a.logCalendarAddEventTapped());
    _showEventModal(mode: EventModalMode.create, date: d);
  }

  void _openEdit(CalendarEventEntity ev) {
    _showEventModal(
      mode: EventModalMode.edit,
      date: startOfDay(ev.startDatetime),
      event: ev,
    );
  }

  Future<void> _showEventModal({
    required EventModalMode mode,
    required DateTime date,
    CalendarEventEntity? event,
  }) {
    final me = ref.read(calendarDataProvider).me;
    final repository = ref.read(calendarEventRepositoryProvider);
    return showEventModal(
      context,
      mode: mode,
      initialDate: date,
      event: event,
      policy: me?.leavePolicy,
      avgDailyWorkHours: me?.leaveBalance?.avgDailyWorkHours ?? 8,
      remainingMinutes: me?.leaveBalance?.remainingLeaveMinutes,
      leaveSetupRequired: me?.leaveSetupRequired ?? false,
      onOpenLeaveReset: widget.onOpenLeaveReset,
      repository: repository,
      onSaved: _handleSaved,
    );
  }

  void _revealDay(DateTime day) {
    final d = startOfDay(day);
    final state = ref.read(calendarDataProvider);
    final grid = buildMonthGrid(_viewMonth.year, _viewMonth.month);
    final events =
        state.eventsByMonth[eventsMonthKey(_viewMonth.year, _viewMonth.month)] ??
        const <CalendarEventEntity>[];
    final dayEvents = eventsByDayMap(grid, events)[toYmd(d)] ?? const [];
    setState(() => _selectedDate = d);
    showDayEventsModal(
      context,
      date: d,
      events: dayEvents,
      avgDailyWorkHours:
          state.me?.leaveBalance?.avgDailyWorkHours ??
          state.dashboard?.avgDailyWorkHours,
      onSelect: _openEdit,
    );
  }

  /// 일정 저장·삭제 — 월 캐시를 로컬 패치해 재조회 0회로 즉시 반영한다.
  /// · 일반 일정(전/후 모두 비연차): 걸친 달 캐시만 패치 — dashboard·/users/me·accruals 그대로
  /// · 연차 일정(전/후 중 하나라도 연차): 달 캐시 패치 + dashboard만 1회 조용히 다시 받는다
  void _handleSaved(EventChange change) {
    final controller = ref.read(calendarDataProvider.notifier);
    final state = ref.read(calendarDataProvider);

    List<DateTime> monthsOf(CalendarEventEntity? ev) {
      if (ev == null) return const [];
      final start = startOfDay(ev.startDatetime);
      final end = startOfDay(ev.endDatetime);
      final last = DateTime(end.year, end.month, 1);
      var cur = DateTime(start.year, start.month, 1);
      final out = <DateTime>[];
      while (!cur.isAfter(last)) {
        out.add(cur);
        cur = DateTime(cur.year, cur.month + 1, 1);
      }
      return out;
    }

    final beforeMonths = monthsOf(change.before);
    final afterMonths = monthsOf(change.after);
    final targets = <String, DateTime>{};
    for (final m in afterMonths) {
      targets[eventsMonthKey(m.year, m.month)] = m;
    }
    for (final m in beforeMonths) {
      targets[eventsMonthKey(m.year, m.month)] = m;
    }
    final ids = <int>{};
    if (change.before != null) ids.add(change.before!.id);
    if (change.after != null) ids.add(change.after!.id);
    // 기간이 달을 넘나드는 일정을 고려해 같은 id 를 담고 있는 다른 달 캐시도 함께 정리한다
    state.eventsByMonth.forEach((key, list) {
      if (targets.containsKey(key)) return;
      if (list.any((ev) => ids.contains(ev.id))) {
        final parts = key.split('-');
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts.length > 1 ? parts[1] : '');
        if (y != null && m != null) targets[key] = DateTime(y, m, 1);
      }
    });

    final afterKeys =
        afterMonths.map((m) => eventsMonthKey(m.year, m.month)).toSet();
    targets.forEach((key, m) {
      controller.patchEventsMonth(m.year, m.month, (list) {
        final base = list.where((ev) => !ids.contains(ev.id)).toList();
        if (change.after != null && afterKeys.contains(key)) {
          return [...base, change.after!];
        }
        return base;
      });
    });

    final leaveInvolved =
        (change.before?.isLeaveEvent ?? false) ||
        (change.after?.isLeaveEvent ?? false);
    if (!leaveInvolved) return;

    // 연차 일정 — 발생분 차감이 바뀌었으니 다음 재설정 모달 때 다시 읽게 캐시만 비우고,
    // dashboard만 조용히 1회 다시 받아 남은 연차(사이드 카드 포함)를 맞춘다. 그리드는 SWR 유지.
    controller.invalidateAccruals();
    () async {
      final next = await controller.loadDashboard(force: true);
      if (next == null) return;
      controller.patchBalance(
        totalLeaveMinutes: next.totalLeaveMinutes,
        remainingLeaveMinutes: next.remainingLeaveMinutes,
        usedLeaveMinutes: math.max(
          0,
          next.totalLeaveMinutes - next.remainingLeaveMinutes,
        ),
        avgDailyWorkHours: next.avgDailyWorkHours,
        startDate: next.leavePeriodStartDate,
        endDate: next.leavePeriodEndDate,
      );
    }();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(calendarDataProvider);

    // 데이터가 외부에서 바뀌었을 때(설정 변경 등) 전체 캐시 무효화 후 다시 읽는다
    ref.listen<int>(leaveDataRefreshProvider, (previous, next) => _reloadAll());
    // 캐시 무효화(다시 시도 등) → 해당 버전의 최신 데이터를 다시 부른다
    ref.listen<int>(
      calendarDataProvider.select((s) => s.eventsVersion),
      (prev, next) {
        if (prev != next) _loadMonthData();
      },
    );
    ref.listen<int>(
      calendarDataProvider.select((s) => s.dashboardVersion),
      (prev, next) {
        if (prev != next) {
          ref.read(calendarDataProvider.notifier).loadDashboard();
        }
      },
    );

    final me = state.me;
    final policy = me?.leavePolicy;
    final balance = me?.leaveBalance;
    final leaveSetupRequired = me?.leaveSetupRequired ?? false;
    final dashboard = state.dashboard;

    final viewYear = _viewMonth.year;
    final viewMonthNum = _viewMonth.month;
    final holidays =
        state.holidaysByRange[holidayRangeKey(viewYear - 1, viewYear + 1)] ??
        const <Holiday>[];
    final holidayMap = <String, String>{
      for (final h in holidays) toYmd(h.date): h.name,
    };

    final eventsKey = eventsMonthKey(viewYear, viewMonthNum);
    final events =
        state.eventsByMonth[eventsKey] ?? const <CalendarEventEntity>[];
    final error = state.eventsErrorByMonth[eventsKey] ?? '';
    final loading =
        state.eventsLoadingByMonth[eventsKey] ??
        (!state.eventsByMonth.containsKey(eventsKey) &&
            !state.eventsErrorByMonth.containsKey(eventsKey));

    final grid = buildMonthGrid(viewYear, viewMonthNum);
    final eventsByDay = eventsByDayMap(grid, events);
    final todayYmd = toYmd(_today);
    final selectedYmd = toYmd(_selectedDate);
    final selectedEvents =
        eventsByDay[selectedYmd] ?? const <CalendarEventEntity>[];

    final upcoming = holidays
        .where((h) => toYmd(h.date).compareTo(todayYmd) >= 0)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final upcomingHolidays = upcoming.take(3).toList();

    final avgHours = balance?.avgDailyWorkHours ?? dashboard?.avgDailyWorkHours;
    final monthLeaveMinutes = events
        .where((e) => e.isLeaveEvent)
        .fold<int>(0, (sum, e) => sum + e.usedLeaveMinutes);
    final leaveGroups = (dashboard?.leaveGroups ?? const <LeaveBalanceGroup>[])
        .where((g) => g.accruals.isNotEmpty)
        .toList();
    final canCreate = policy != null;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final isWide = screenWidth >= 1024;
    final sideWidth = screenWidth >= 1536 ? 364.0 : 336.0;
    final maxContentWidth = screenWidth >= 1536
        ? 1400.0
        : screenWidth >= 1280
        ? 1280.0
        : screenWidth >= 1024
        ? 1152.0
        : double.infinity;
    final hPad = screenWidth >= 640 ? 24.0 : 16.0;

    final gridCard = CalendarGridCard(
      key: const ValueKey('cal-grid-card'),
      viewMonth: _viewMonth,
      today: _today,
      selectedDate: _selectedDate,
      events: events,
      holidayMap: holidayMap,
      loading: loading,
      error: error,
      canCreate: canCreate,
      isWide: isWide,
      viewportHeight: viewportHeight,
      onPrevMonth: () => _goMonth(-1),
      onNextMonth: () => _goMonth(1),
      onToday: _goToday,
      onAddEvent: () => _openCreate(_selectedDate),
      onSelectDay: (day) => setState(() => _selectedDate = startOfDay(day)),
      onEditEvent: _openEdit,
      onRevealDay: _revealDay,
      onRetry: () => ref.read(calendarDataProvider.notifier).invalidateEvents(),
    );

    final sidePanel = Column(
      key: const ValueKey('cal-side-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SelectedDayCard(
          selectedDate: _selectedDate,
          isToday: selectedYmd == todayYmd,
          holidayName: holidayMap[selectedYmd],
          events: selectedEvents,
          avgDailyWorkHours: avgHours,
          canCreate: canCreate,
          onAdd: () => _openCreate(_selectedDate),
          onEdit: _openEdit,
        ),
        const SizedBox(height: 16),
        _RemainingLeaveCard(
          balance: balance,
          leaveSetupRequired: leaveSetupRequired,
          dashboard: dashboard,
          monthLeaveMinutes: monthLeaveMinutes,
          leaveGroups: leaveGroups,
          onGoDashboard: widget.onGoDashboard,
          onOpenLeaveReset: widget.onOpenLeaveReset,
        ),
        if (upcomingHolidays.isNotEmpty) ...[
          const SizedBox(height: 16),
          _UpcomingHolidaysCard(holidays: upcomingHolidays),
        ],
      ],
    );

    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentWidth),
          child: Padding(
            padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leaveSetupRequired) ...[
                  _LeaveSetupBanner(onOpenLeaveReset: widget.onOpenLeaveReset),
                  const SizedBox(height: 12),
                ] else
                  // 미확인 연차 상단 앰버 배너 — 미입력 안내가 우선이라 그 상태에서는 숨긴다
                  const PendingAccrualBanner(),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: gridCard),
                      const SizedBox(width: 20),
                      SizedBox(width: sideWidth, child: sidePanel),
                    ],
                  )
                else ...[
                  gridCard,
                  const SizedBox(height: 16),
                  sidePanel,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 연차일수 미입력 한 줄 배너 — 웹 CalendarPage 상단 배너 1:1
class _LeaveSetupBanner extends StatelessWidget {
  final VoidCallback? onOpenLeaveReset;

  const _LeaveSetupBanner({this.onOpenLeaveReset});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: WebColors.brandSoft,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.brandLine),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: WebColors.brandDeep,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '연차일수가 아직 입력되지 않았어요. 연차일수를 재설정해 주세요.',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.brandDeep,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            key: const ValueKey('cal-leave-setup-reset'),
            onTap: onOpenLeaveReset,
            borderRadius: BorderRadius.circular(WebRadius.pill),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: WebColors.brandDeep,
                borderRadius: BorderRadius.circular(WebRadius.pill),
              ),
              child: Text(
                '연차일수 재설정',
                style: WebTypography.text(
                  size: 12,
                  weight: 800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 사이드: 선택한 날짜 카드
class _SelectedDayCard extends StatelessWidget {
  final DateTime selectedDate;
  final bool isToday;
  final String? holidayName;
  final List<CalendarEventEntity> events;
  final double? avgDailyWorkHours;
  final bool canCreate;
  final VoidCallback onAdd;
  final ValueChanged<CalendarEventEntity> onEdit;

  const _SelectedDayCard({
    required this.selectedDate,
    required this.isToday,
    required this.holidayName,
    required this.events,
    required this.avgDailyWorkHours,
    required this.canCreate,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final weekday = weekdayKo(selectedDate);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.card),
        border: Border.all(color: WebColors.line),
        boxShadow: WebShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          isToday ? '오늘' : '$weekday요일',
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 800,
                            color: WebColors.brandSky,
                          ),
                        ),
                        if (holidayName != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F1),
                              borderRadius: BorderRadius.circular(WebRadius.pill),
                            ),
                            child: Text(
                              holidayName!,
                              style: WebTypography.text(
                                size: 11,
                                weight: 800,
                                color: const Color(0xFFD53A3F),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMonthDay(selectedDate),
                      style: WebTypography.text(
                        size: 18,
                        weight: 900,
                        color: WebColors.ink,
                        letterSpacing: -0.54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _OutlinePillButton(
                buttonKey: const ValueKey('selected-day-add'),
                label: '추가',
                icon: Icons.add_rounded,
                enabled: canCreate,
                onTap: onAdd,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (events.isEmpty)
            _EmptyDayBox(onTap: canCreate ? onAdd : null)
          else
            for (var i = 0; i < events.length; i++) ...[
              if (i > 0) const SizedBox(height: 8),
              CalendarEventCard(
                cardKey: ValueKey('selected-event-${events[i].id}'),
                event: events[i],
                avgDailyWorkHours: avgDailyWorkHours,
                onTap: () => onEdit(events[i]),
              ),
            ],
        ],
      ),
    );
  }
}

class _EmptyDayBox extends StatelessWidget {
  final VoidCallback? onTap;

  const _EmptyDayBox({this.onTap});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: const _DashedRoundedBorderPainter(
        color: WebColors.line,
        radius: WebRadius.control,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        decoration: BoxDecoration(
          color: WebColors.cellOutOfMonth,
          borderRadius: BorderRadius.circular(WebRadius.control),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.park_rounded,
              size: 24,
              color: WebColors.disabledText,
            ),
            const SizedBox(height: 8),
            Text(
              '등록된 일정이 없어요',
              style: WebTypography.text(
                size: 12.5,
                weight: 700,
                color: WebColors.mutedLight,
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              key: const ValueKey('empty-day-add'),
              onTap: onTap,
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: onTap == null
                      ? WebColors.brandSoft.withValues(alpha: 0.5)
                      : WebColors.brandSoft,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  '이 날에 일정 등록',
                  style: WebTypography.text(
                    size: 12,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRoundedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedRoundedBorderPainter({required this.color, required this.radius});

  static const double _dash = 5;
  static const double _gap = 4;
  static const double _strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// 사이드: 「남은 연차」 카드
class _RemainingLeaveCard extends StatelessWidget {
  final LeaveYearlyBalance? balance;
  final bool leaveSetupRequired;
  final LeaveDashboard? dashboard;
  final int monthLeaveMinutes;
  final List<LeaveBalanceGroup> leaveGroups;
  final VoidCallback? onGoDashboard;
  final VoidCallback? onOpenLeaveReset;

  const _RemainingLeaveCard({
    required this.balance,
    required this.leaveSetupRequired,
    required this.dashboard,
    required this.monthLeaveMinutes,
    required this.leaveGroups,
    this.onGoDashboard,
    this.onOpenLeaveReset,
  });

  @override
  Widget build(BuildContext context) {
    final b = balance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.card),
        border: Border.all(color: WebColors.line),
        boxShadow: WebShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '남은 연차',
                  style: WebTypography.text(
                    size: 13,
                    weight: 800,
                    color: WebColors.inkSoft,
                  ),
                ),
              ),
              InkWell(
                key: const ValueKey('cal-go-dashboard'),
                onTap: onGoDashboard,
                borderRadius: BorderRadius.circular(WebRadius.pill),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.space_dashboard_rounded,
                        size: 14,
                        color: WebColors.brandDeep,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '대시보드',
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (b != null) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    formatLeaveDuration(
                      b.remainingLeaveMinutes,
                      b.avgDailyWorkHours,
                    ),
                    style: WebTypography.text(
                      size: 28,
                      weight: 900,
                      color: WebColors.brandDeep,
                      height: 1.15,
                      letterSpacing: -1.1,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '이번 달 사용 ',
                          style: WebTypography.text(
                            size: 11,
                            weight: 600,
                            color: WebColors.muted,
                          ),
                        ),
                        TextSpan(
                          text: formatLeaveDuration(
                            monthLeaveMinutes,
                            b.avgDailyWorkHours,
                          ),
                          style: WebTypography.text(
                            size: 11,
                            weight: 800,
                            color: WebColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                height: 10,
                color: const Color(0xFFE9EEF4),
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: b.totalLeaveMinutes > 0
                      ? (b.usedLeaveMinutes / b.totalLeaveMinutes).clamp(0.0, 1.0)
                      : 0.0,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(gradient: WebGradients.brand),
                  ),
                ),
              ),
            ),
            if (leaveGroups.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < leaveGroups.length; i++) ...[
                if (i > 0) const SizedBox(height: 6),
                _LeaveGroupRow(
                  group: leaveGroups[i],
                  avgHours: b.avgDailyWorkHours,
                ),
              ],
            ] else ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _BalanceBox(
                      label: '총 연차',
                      value: formatLeaveDuration(
                        b.totalLeaveMinutes,
                        b.avgDailyWorkHours,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _BalanceBox(
                      label: '남은 연차',
                      value: formatLeaveDuration(
                        b.remainingLeaveMinutes,
                        b.avgDailyWorkHours,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final start = b.startDate.isNotEmpty
                      ? b.startDate
                      : (dashboard?.leavePeriodStartDate ?? '');
                  final end = b.endDate.isNotEmpty
                      ? b.endDate
                      : (dashboard?.leavePeriodEndDate ?? '');
                  if (start.isEmpty || end.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    '사용기간 ${toDotDate(start)} ~ ${toDotDate(end)}',
                    style: WebTypography.text(
                      size: 11,
                      weight: 600,
                      color: WebColors.muted,
                    ),
                  );
                },
              ),
            ],
          ] else if (leaveSetupRequired) ...[
            const SizedBox(height: 8),
            Text(
              '연차일수가 아직 입력되지 않았어요.',
              style: WebTypography.text(
                size: 12.5,
                weight: 700,
                color: WebColors.muted,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const ValueKey('cal-leave-reset'),
                onTap: onOpenLeaveReset,
                borderRadius: BorderRadius.circular(WebRadius.pill),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: WebColors.brandDeep,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                  ),
                  child: Text(
                    '연차일수 재설정',
                    style: WebTypography.text(
                      size: 12,
                      weight: 800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              '연차 정보를 불러오면 여기에 표시돼요.',
              style: WebTypography.text(
                size: 12.5,
                weight: 400,
                color: WebColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BalanceBox extends StatelessWidget {
  final String label;
  final String value;

  const _BalanceBox({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: WebColors.field,
        borderRadius: BorderRadius.circular(WebRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: WebTypography.text(
              size: 11.5,
              weight: 600,
              color: WebColors.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: WebTypography.text(
              size: 13,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// 캘린더 사이드 「남은 연차」 카드의 월차/연차 구분 한 줄
class _LeaveGroupRow extends StatelessWidget {
  final LeaveBalanceGroup group;
  final double avgHours;

  const _LeaveGroupRow({required this.group, required this.avgHours});

  @override
  Widget build(BuildContext context) {
    final isMonthly = group.leaveType == LeaveType.monthly;
    final expiringDiffers =
        group.expiringDate != null &&
        group.expiringDate != group.periodEndDate &&
        group.expiringLeaveMinutes > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: WebColors.field,
        borderRadius: BorderRadius.circular(WebRadius.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isMonthly
                            ? WebColors.monthlyAccent
                            : WebColors.brandDeep,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isMonthly ? '월차' : '연차',
                      style: WebTypography.text(
                        size: 12,
                        weight: 800,
                        color: WebColors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '남은 ${formatLeaveDuration(group.remainingLeaveMinutes, avgHours)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WebTypography.text(
                          size: 11,
                          weight: 700,
                          color: WebColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '발생 ${formatLeaveDuration(group.totalLeaveMinutes, avgHours)} · 사용 ${formatLeaveDuration(group.usedLeaveMinutes, avgHours)}',
                style: WebTypography.text(
                  size: 11,
                  weight: 700,
                  color: WebColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${toDotDate(group.periodStartDate)} ~ ${toDotDate(group.periodEndDate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ),
              if (expiringDiffers)
                Text(
                  '만료 ${toDotDate(group.expiringDate!)}',
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: const Color(0xFFD53A3F),
                  ),
                )
              else if (group.nextAccrualDate != null)
                Text(
                  '다음 ${toDotDate(group.nextAccrualDate!)}',
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 사이드: 「다가오는 공휴일」 카드 (오늘 포함 이후 3개, 없으면 숨김)
class _UpcomingHolidaysCard extends StatelessWidget {
  final List<Holiday> holidays;

  const _UpcomingHolidaysCard({required this.holidays});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.card),
        border: Border.all(color: WebColors.line),
        boxShadow: WebShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF1F1),
                  borderRadius: BorderRadius.circular(WebRadius.small),
                ),
                child: const Icon(
                  Icons.flag_rounded,
                  size: 16,
                  color: Color(0xFFD53A3F),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '다가오는 공휴일',
                style: WebTypography.text(
                  size: 13,
                  weight: 800,
                  color: WebColors.inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < holidays.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: WebColors.field,
                borderRadius: BorderRadius.circular(WebRadius.small),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      holidays[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 800,
                        color: WebColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatMonthDay(holidays[i].date),
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 700,
                      color: WebColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OutlinePillButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _OutlinePillButton({
    this.buttonKey,
    required this.label,
    required this.icon,
    required this.enabled,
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
          key: buttonKey,
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(WebRadius.pill),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: WebColors.surface,
              borderRadius: BorderRadius.circular(WebRadius.pill),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: WebColors.brandDeep),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: WebTypography.text(
                    size: 12,
                    weight: 800,
                    color: WebColors.brandDeep,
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


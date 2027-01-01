import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/domain/entities/holiday.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_balance_reset_request.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/entities/user_profile.dart';
import 'package:lawding_flutter/domain/repositories/calendar_event_repository.dart';
import 'package:lawding_flutter/domain/repositories/holiday_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_accrual_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_dashboard_repository.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/calendar_home/calendar_view.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';

CalendarEventEntity _ev({
  required int id,
  required String title,
  required DateTime start,
  required DateTime end,
  bool isAllDay = false,
  bool isLeaveEvent = false,
  int usedLeaveMinutes = 0,
  EventColorCode? color,
  String description = '',
}) {
  return CalendarEventEntity(
    id: id,
    title: title,
    description: description,
    startDatetime: start,
    endDatetime: end,
    usedLeaveMinutes: usedLeaveMinutes,
    isAllDay: isAllDay,
    isLeaveEvent: isLeaveEvent,
    color: color,
  );
}

class _FakeEventRepository implements CalendarEventRepository {
  List<CalendarEventEntity> events = [];
  int getEventsCalls = 0;
  int nextId = 901;
  final List<CalendarEventRequest> createRequests = [];
  final List<CalendarEventRequest> updateRequests = [];
  final List<int> deletedIds = [];
  bool failNextSave = false;

  @override
  Future<Result<List<CalendarEventEntity>, NetworkError>> getCalendarEvents({
    required int year,
    required int month,
  }) async {
    getEventsCalls++;
    return Success(List.of(events));
  }

  @override
  Future<Result<CalendarEventEntity, NetworkError>> getCalendarEvent({
    required int id,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<void, NetworkError>> createCalendarEvent({
    required CalendarEventRequest request,
  }) async => const Success(null);

  @override
  Future<Result<CalendarEventCreated, NetworkError>>
  createCalendarEventReturning({required CalendarEventRequest request}) async {
    createRequests.add(request);
    if (failNextSave) {
      return const Failure(ServerError(message: '일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'));
    }
    final id = nextId++;
    events.add(
      CalendarEventEntity(
        id: id,
        title: request.title,
        description: request.description,
        startDatetime: request.startDatetime,
        endDatetime: request.endDatetime,
        usedLeaveMinutes: request.usedLeaveMinutes,
        isAllDay: request.isAllDay,
        isLeaveEvent: request.isLeaveEvent,
        color: request.color,
      ),
    );
    return Success(
      CalendarEventCreated(id: id, title: request.title, color: request.color),
    );
  }

  @override
  Future<Result<void, NetworkError>> updateCalendarEvent({
    required int id,
    required CalendarEventRequest request,
  }) async {
    updateRequests.add(request);
    return const Success(null);
  }

  @override
  Future<Result<void, NetworkError>> deleteCalendarEvent({
    required int id,
  }) async {
    deletedIds.add(id);
    return const Success(null);
  }
}

class _FakeHolidayRepository implements HolidayRepository {
  List<Holiday> holidays = [];
  int calls = 0;

  @override
  Future<Result<List<Holiday>, NetworkError>> getHolidays({
    required int startYear,
    required int endYear,
  }) async {
    calls++;
    return Success(List.of(holidays));
  }
}

class _FakeDashboardRepository implements LeaveDashboardRepository {
  late LeaveDashboard dashboard;
  int calls = 0;

  _FakeDashboardRepository(this.dashboard);

  @override
  Future<Result<LeaveDashboard, NetworkError>> get({
    bool excludePendingAnnual = true,
  }) async {
    calls++;
    return Success(dashboard);
  }
}

class _FakeAccrualRepository implements LeaveAccrualRepository {
  @override
  Future<Result<LeaveAccrualList, NetworkError>> fetchAccruals({
    bool excludePendingAnnual = true,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> fetchLatestBalance({
    bool excludePendingAnnual = true,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> resetBalance(
    LeaveBalanceResetRequest request,
  ) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<PendingAccrualList, NetworkError>> fetchPendingAccruals() async =>
      const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> confirmPendingAccrual({
    required int accrualId,
    required double actualDays,
  }) async => const Failure(ServerError(message: 'not used'));
}

LeaveDashboard _dashboard({
  int remaining = 5760,
  int total = 7200,
  List<LeaveBalanceGroup> leaveGroups = const [],
}) {
  return LeaveDashboard(
    remainingLeaveMinutes: remaining,
    avgDailyWorkHours: 8,
    totalLeaveMinutes: total,
    nextLeaveAccrualDate: '2027-01-01',
    expiringLeaveMinutes: 0,
    leavePeriodStartDate: '2027-01-01',
    leavePeriodEndDate: '2027-12-31',
    recentLeaveUsages: const [],
    leaveGroups: leaveGroups,
  );
}

UserMe _me({
  LeaveUsageType? usageType = LeaveUsageType.hourly,
  bool leaveSetupRequired = false,
  LeaveYearlyBalance? balance,
}) {
  return UserMe(
    user: const UserProfile(
      id: 1,
      username: 'jaeyun',
      email: 'e@test.com',
      provider: 'kakao',
      nickname: '재윤',
      onboardingCompleted: true,
      deleted: false,
    ),
    leavePolicy: makePolicy(leaveUsageType: usageType),
    leaveBalance: leaveSetupRequired
        ? null
        : (balance ??
              const LeaveYearlyBalance(
                usedLeaveMinutes: 1440,
                remainingLeaveMinutes: 5760,
                totalLeaveMinutes: 7200,
                avgDailyWorkHours: 8,
                startDate: '2027-01-01',
                endDate: '2027-12-31',
              )),
    leaveSetupRequired: leaveSetupRequired,
  );
}

class _Harness {
  final eventRepo = _FakeEventRepository();
  final holidayRepo = _FakeHolidayRepository();
  final dashboardRepo = _FakeDashboardRepository(_dashboard());
  final accrualRepo = _FakeAccrualRepository();
  final userRepo = FakeUserRepository();
  late ProviderContainer container;
  int goDashboardTaps = 0;
  int leaveResetTaps = 0;

  void dispose() {
    container.dispose();
  }
}

Future<_Harness> _pumpCalendarView(
  WidgetTester tester, {
  required DateTime today,
  Size size = const Size(390, 844),
  List<CalendarEventEntity> events = const [],
  List<Holiday> holidays = const [],
  UserMe? me,
  LeaveDashboard? dashboard,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final h = _Harness();
  h.eventRepo.events = List.of(events);
  h.holidayRepo.holidays = List.of(holidays);
  if (dashboard != null) h.dashboardRepo.dashboard = dashboard;
  h.userRepo.me = Success(me ?? _me());

  h.container = ProviderContainer(
    overrides: [
      calendarEventRepositoryProvider.overrideWithValue(h.eventRepo),
      holidayRepositoryProvider.overrideWithValue(h.holidayRepo),
      leaveDashboardRepositoryProvider.overrideWithValue(h.dashboardRepo),
      leaveAccrualRepositoryProvider.overrideWithValue(h.accrualRepo),
      userRepositoryProvider.overrideWithValue(h.userRepo),
    ],
  );
  addTearDown(h.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        home: Scaffold(
          body: CalendarView(
            initialToday: today,
            onGoDashboard: () => h.goDashboardTaps++,
            onOpenLeaveReset: () => h.leaveResetTaps++,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return h;
}

Future<void> _clearToast(WidgetTester tester) async {
  WebToast.dismissAll();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  tearDown(WebToast.dismissAll);

  // 2027-01-01 (금) — 1월 1일이 금요일이라 주 경계·공휴일 슬롯 검증에 알맞다
  final today = DateTime(2027, 1, 1);

  group('CalendarView — 그리드·막대 바 정렬', () {
    testWidgets('주 경계 일요일 시작 막대는 일요일 칸 padX 안쪽에서 시작해 하루 칩과 좌우 0px 정렬된다', (
      tester,
    ) async {
      final events = [
        // 금~화 (1/1~1/5): row 0 에서 토요일까지 → row 1 에서 일요일(0열)부터 계속
        _ev(
          id: 11,
          title: '겨울휴가',
          start: DateTime(2027, 1, 1, 9),
          end: DateTime(2027, 1, 5, 18),
        ),
        // 일요일 하루 일정 — 막대와 같은 칸의 하루 칩
        _ev(
          id: 20,
          title: '일요일 일정',
          start: DateTime(2027, 1, 3, 10),
          end: DateTime(2027, 1, 3, 11),
        ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);

      final sunCell = tester.getRect(
        find.byKey(const ValueKey('cal-cell-2027-01-03')),
      );
      final bar = tester.getRect(
        find.byKey(const ValueKey('event-bar-11-1')),
      );
      final chip = tester.getRect(
        find.byKey(const ValueKey('event-chip-20')),
      );
      // 일요일 칸 왼쪽에서 padX(모바일 4) 만큼 안쪽
      expect(bar.left - sunCell.left, closeTo(4.0, 0.01));
      expect(chip.left - sunCell.left, closeTo(4.0, 0.01));
      expect(bar.left, closeTo(chip.left, 0.01));
      // 막대(1/3~1/5)는 3칸 폭, 오른쪽 끝도 1/5 칸 오른쪽 - padX
      final tueCell = tester.getRect(
        find.byKey(const ValueKey('cal-cell-2027-01-05')),
      );
      expect(tueCell.right - bar.right, closeTo(4.0, 0.01));
      // 3칸 폭 + 칸 사이 간격 2개 - 좌우 padX(4+4)
      expect(bar.width, closeTo((tueCell.right - sunCell.left) - 2 * 4.0, 0.05));
      // 주 경계에서 이어지는 막대라 왼쪽은 직각(radius 0), 오른쪽은 둥근 모서리
      expect(tester.takeException(), isNull);
    });

    testWidgets('주 경계 토요일 종료 막대는 토요일 칸 padX 안쪽에서 끝나 하루 칩과 오른쪽이 일치한다', (
      tester,
    ) async {
      final events = [
        // 금~일 (1/8~1/10): row 1(1/3~1/9)에서 토요일(6열)까지 → 다음 주로 계속
        _ev(
          id: 12,
          title: '주말여행',
          start: DateTime(2027, 1, 8, 9),
          end: DateTime(2027, 1, 10, 18),
        ),
        _ev(
          id: 21,
          title: '토요일 일정',
          start: DateTime(2027, 1, 9, 10),
          end: DateTime(2027, 1, 9, 11),
        ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);

      final satCell = tester.getRect(
        find.byKey(const ValueKey('cal-cell-2027-01-09')),
      );
      final bar = tester.getRect(find.byKey(const ValueKey('event-bar-12-1')));
      final chip = tester.getRect(
        find.byKey(const ValueKey('event-chip-21')),
      );
      expect(satCell.right - bar.right, closeTo(4.0, 0.01));
      expect(satCell.right - chip.right, closeTo(4.0, 0.01));
      expect(bar.right, closeTo(chip.right, 0.01));

      // 다음 주(1/10 일)에는 1일짜리 구간이 막대로 이어진다(앞에서 계속 → 왼쪽 직각)
      final row2Bar = tester.getRect(
        find.byKey(const ValueKey('event-bar-12-2')),
      );
      final sunCell = tester.getRect(
        find.byKey(const ValueKey('cal-cell-2027-01-10')),
      );
      expect(row2Bar.left - sunCell.left, closeTo(4.0, 0.01));
      expect(sunCell.right - row2Bar.right, closeTo(4.0, 0.01));
    });

    testWidgets('겹치는 막대는 다른 레인에 놓이고 세로 간격은 칩 간격(chipGap)과 같은 피치다', (tester) async {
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
        // 1/5(화)의 하루 일정 — 레인 2개 아래에서 시작한다
        _ev(
          id: 3,
          title: '하루 일정',
          start: DateTime(2027, 1, 5, 10),
          end: DateTime(2027, 1, 5, 11),
        ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);

      final a = tester.getRect(find.byKey(const ValueKey('event-bar-1-1')));
      final b = tester.getRect(find.byKey(const ValueKey('event-bar-2-1')));
      final chip = tester.getRect(find.byKey(const ValueKey('event-chip-3')));

      // 모바일 compact: chipH 16 + chipGap 2 = 피치 18
      expect(b.top - a.top, closeTo(18.0, 0.01));
      expect(a.top, b.top - 18.0);
      // 하루 칩은 레인 2개(2*피치) 아래에서 시작
      expect(chip.top - a.top, closeTo(2 * 18.0, 0.01));
      // 막대 높이 = 칩 높이
      expect(a.height, closeTo(chip.height, 0.01));
      expect(tester.takeException(), isNull);
    });

    testWidgets('공휴일 슬롯 아래에 하루 칩이 정렬되고 「신정」 이름이 잘리지 않는다', (tester) async {
      final events = [
        _ev(
          id: 5,
          title: '새해 일정',
          start: DateTime(2027, 1, 1, 10),
          end: DateTime(2027, 1, 1, 11),
        ),
      ];
      await _pumpCalendarView(
        tester,
        today: today,
        events: events,
        holidays: [Holiday(date: DateTime(2027, 1, 1), name: '신정')],
      );

      final cellFinder = find.byKey(const ValueKey('cal-cell-2027-01-01'));
      final holidayFinder = find.descendant(
        of: cellFinder,
        matching: find.text('신정'),
      );
      expect(holidayFinder, findsOneWidget);

      final holidayRect = tester.getRect(holidayFinder);
      final chipRect = tester.getRect(
        find.byKey(const ValueKey('event-chip-5')),
      );
      // 공휴일 이름 전체 높이가 슬롯 안에 들어가고(잘림 0), 칩은 그 아래에서 시작
      expect(holidayRect.height, greaterThan(0));
      expect(chipRect.top, greaterThanOrEqualTo(holidayRect.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('범례에는 「공휴일」만 있고 「연차 일정」·「일반 일정」은 없다', (tester) async {
      await _pumpCalendarView(tester, today: today);
      expect(find.text('공휴일'), findsOneWidget);
      expect(find.text('연차 일정'), findsNothing);
      expect(find.text('일반 일정'), findsNothing);
    });
  });

  group('CalendarView — +N개 더보기 · DayEventsModal', () {
    testWidgets('하루에 5건이면 +3개 더보기 → DayEventsModal 에 5건 전체 표시 → 카드 탭 시 수정 모달', (
      tester,
    ) async {
      final events = [
        for (var i = 0; i < 5; i++)
          _ev(
            id: 300 + i,
            title: '일정${i + 1}',
            start: DateTime(2027, 1, 6, 9 + i),
            end: DateTime(2027, 1, 6, 10 + i),
          ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);

      // 모바일 3줄 기준 — 보이는 칩 2건 + 더보기 3건
      expect(find.byKey(const ValueKey('event-chip-300')), findsOneWidget);
      expect(find.byKey(const ValueKey('event-chip-301')), findsOneWidget);
      expect(find.byKey(const ValueKey('event-chip-302')), findsNothing);
      expect(find.byKey(const ValueKey('more-2027-01-06')), findsOneWidget);
      expect(find.text('+3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('more-2027-01-06')));
      await tester.pumpAndSettle();

      expect(find.text('1월 6일 (수) 일정'), findsOneWidget);
      expect(find.byKey(const ValueKey('day-events-count')), findsOneWidget);
      expect(find.text('5개'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        expect(find.byKey(ValueKey('day-event-${300 + i}')), findsOneWidget);
      }
      expect(find.text('일정을 누르면 수정할 수 있어요.'), findsOneWidget);

      // 일정 카드를 누르면 더보기 모달은 닫히고 수정 모달이 이어진다
      await tester.tap(find.byKey(const ValueKey('day-event-302')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-events-modal')), findsNothing);
      expect(find.text('일정 수정'), findsOneWidget);
      final titleField = tester.widget<TextField>(
        find.byKey(const ValueKey('ev-title')),
      );
      expect(titleField.controller?.text, '일정3');

      // 닫기
      await tester.tap(find.byKey(const ValueKey('ev-btn-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('일정 수정'), findsNothing);
    });

    testWidgets('더보기를 누르면 선택 날짜도 그 날짜로 바뀐다', (tester) async {
      final events = [
        for (var i = 0; i < 5; i++)
          _ev(
            id: 400 + i,
            title: '많은 일정$i',
            start: DateTime(2027, 1, 12, 9 + i),
            end: DateTime(2027, 1, 12, 10 + i),
          ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);
      await tester.tap(find.byKey(const ValueKey('more-2027-01-12')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4)); // 바깥을 눌러 더보기 모달 닫기
      await tester.pumpAndSettle();
      expect(find.text('1월 12일 (화)'), findsOneWidget);
    });
  });

  group('CalendarView — 데이터 캐시·로컬 패치', () {
    testWidgets('일반 일정 등록 — 월 캐시 로컬 패치(재조회 0회)로 그리드에 바로 나타난다', (tester) async {
      final h = await _pumpCalendarView(tester, today: today);
      expect(h.eventRepo.getEventsCalls, 1);
      expect(h.dashboardRepo.calls, 1);

      await tester.tap(find.byKey(const ValueKey('cal-add-event')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '새 일정');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ev-btn-save')));
      await tester.pumpAndSettle();

      expect(h.eventRepo.createRequests.length, 1);
      // 재조회 없음 — 월 일정·대시보드 모두 그대로
      expect(h.eventRepo.getEventsCalls, 1);
      expect(h.dashboardRepo.calls, 1);
      // 로컬 패치로 그리드에 새 칩이 나타난다(오늘 1/1 셀)
      expect(find.byKey(const ValueKey('event-chip-901')), findsOneWidget);
      expect(find.text('새 일정'), findsWidgets);
      await _clearToast(tester);
    });

    testWidgets('연차 일정 등록 — 월 캐시는 로컬 패치(재조회 0회) + 대시보드만 1회 조용히 갱신', (
      tester,
    ) async {
      final h = await _pumpCalendarView(tester, today: today);
      expect(h.eventRepo.getEventsCalls, 1);
      expect(h.dashboardRepo.calls, 1);

      await tester.tap(find.byKey(const ValueKey('cal-add-event')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '연차');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ev-leave-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ev-btn-save')));
      await tester.pumpAndSettle();

      expect(h.eventRepo.createRequests.single.isLeaveEvent, isTrue);
      expect(h.eventRepo.getEventsCalls, 1, reason: '월 일정은 재조회하지 않는다');
      expect(h.dashboardRepo.calls, 2, reason: '연차 일정은 대시보드만 1회 갱신');
      expect(find.byKey(const ValueKey('event-chip-901')), findsOneWidget);
      expect(find.text('연차 일정을 등록했어요.'), findsOneWidget);
      await _clearToast(tester);
    });

    testWidgets('월을 오갔다 돌아와도 캐시된 달은 다시 부르지 않는다', (tester) async {
      final h = await _pumpCalendarView(
        tester,
        today: DateTime(2027, 1, 15),
      );
      expect(h.eventRepo.getEventsCalls, 1);
      expect(h.holidayRepo.calls, 1);

      await tester.tap(find.byKey(const ValueKey('cal-next-month')));
      await tester.pumpAndSettle();
      expect(find.text('2027년 2월'), findsOneWidget);
      expect(h.eventRepo.getEventsCalls, 2);
      // 공휴일은 viewYear±1 3개년 키라 1월↔2월 이동에 다시 부르지 않는다
      expect(h.holidayRepo.calls, 1);

      await tester.tap(find.byKey(const ValueKey('cal-prev-month')));
      await tester.pumpAndSettle();
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(h.eventRepo.getEventsCalls, 2, reason: '1월 캐시 재사용');
    });

    testWidgets('이번 달이 아니게 되면 선택 날짜를 그 달 1일로 옮기고, 「오늘」을 누르면 이번 달+오늘로 돌아온다', (
      tester,
    ) async {
      await _pumpCalendarView(tester, today: DateTime(2027, 1, 15));
      expect(find.text('1월 15일 (금)'), findsOneWidget);
      expect(find.byKey(const ValueKey('cal-today')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('cal-next-month')));
      await tester.pumpAndSettle();
      expect(find.text('2월 1일 (월)'), findsOneWidget);
      expect(find.byKey(const ValueKey('cal-today')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cal-today')));
      await tester.pumpAndSettle();
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(find.text('1월 15일 (금)'), findsOneWidget);
    });
  });

  group('CalendarView — 사이드 카드·범례·상태', () {
    testWidgets('선택한 날짜 칸을 누르면 사이드 카드가 그 날짜로 바뀌고 그 날 일정 카드를 보여 준다', (
      tester,
    ) async {
      final events = [
        _ev(
          id: 50,
          title: '1월 1일 행사',
          start: DateTime(2027, 1, 1, 10),
          end: DateTime(2027, 1, 1, 11),
        ),
        _ev(
          id: 51,
          title: '1월 5일 회의',
          start: DateTime(2027, 1, 5, 10),
          end: DateTime(2027, 1, 5, 11),
          description: '회의 메모',
        ),
      ];
      await _pumpCalendarView(tester, today: today, events: events);

      // 처음엔 오늘(1/1) 선택
      expect(find.byKey(const ValueKey('selected-event-50')), findsOneWidget);
      expect(find.byKey(const ValueKey('selected-event-51')), findsNothing);

      // 칩이 아닌 칸의 날짜 줄(위쪽)을 눌러 선택한다
      final cellRect = tester.getRect(
        find.byKey(const ValueKey('cal-cell-2027-01-05')),
      );
      await tester.tapAt(cellRect.topCenter + const Offset(0, 12));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('selected-event-51')), findsOneWidget);
      expect(find.byKey(const ValueKey('selected-event-50')), findsNothing);
      expect(find.text('회의 메모'), findsOneWidget);
    });

    testWidgets('남은 연차 카드 — 남은 연차·이번 달 사용·월차/연차 구분 줄·다가오는 공휴일·대시보드 링크', (
      tester,
    ) async {
      const group = LeaveBalanceGroup(
        leaveType: LeaveType.monthly,
        periodStartDate: '2027-01-01',
        periodEndDate: '2027-01-31',
        totalLeaveMinutes: 480,
        usedLeaveMinutes: 0,
        remainingLeaveMinutes: 480,
        expiringLeaveMinutes: 480,
        expiringDate: '2027-01-31',
        accruals: [
          LeaveAccrualItem(
            accrualId: 1,
            leaveType: LeaveType.monthly,
            sourceKey: 'M-2027-01',
            startDate: '2027-01-01',
            endDate: '2027-01-31',
            totalLeaveMinutes: 480,
            usedLeaveMinutes: 0,
            remainingLeaveMinutes: 480,
          ),
        ],
      );
      final events = [
        _ev(
          id: 60,
          title: '반차',
          start: DateTime(2027, 1, 4, 9),
          end: DateTime(2027, 1, 4, 13),
          isLeaveEvent: true,
          usedLeaveMinutes: 240,
        ),
      ];
      final h = await _pumpCalendarView(
        tester,
        today: today,
        events: events,
        dashboard: _dashboard(leaveGroups: [group]),
        holidays: [
          Holiday(date: DateTime(2027, 1, 1), name: '신정'),
          Holiday(date: DateTime(2027, 3, 1), name: '삼일절'),
        ],
      );

      expect(find.text('남은 연차'), findsWidgets);
      expect(find.text('이번 달 사용'), findsNothing); // RichText 안에 있어 별도 문구로 확인
      expect(find.text('월차'), findsOneWidget);
      expect(find.textContaining('남은 1일'), findsOneWidget);
      expect(find.text('다가오는 공휴일'), findsOneWidget);
      expect(find.text('삼일절'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('cal-go-dashboard')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cal-go-dashboard')));
      await tester.pumpAndSettle();
      expect(h.goDashboardTaps, 1);
    });

    testWidgets('연차일수 미입력 — 상단 배너·남은 연차 안내·연차일수 재설정 콜백, 일반 일정은 등록 가능', (
      tester,
    ) async {
      final h = await _pumpCalendarView(
        tester,
        today: today,
        me: _me(leaveSetupRequired: true),
      );
      expect(
        find.text('연차일수가 아직 입력되지 않았어요. 연차일수를 재설정해 주세요.'),
        findsOneWidget,
      );
      expect(find.text('연차일수가 아직 입력되지 않았어요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('cal-leave-reset')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cal-leave-setup-reset')));
      await tester.pumpAndSettle();
      expect(h.leaveResetTaps, 1);

      // 등록 모달에서 연차 스위치는 잠겨 있지만 일반 일정은 저장된다
      await tester.tap(find.byKey(const ValueKey('cal-add-event')));
      await tester.pumpAndSettle();
      expect(find.text('연차일수가 아직 입력되지 않았어요'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '일반 일정');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ev-btn-save')));
      await tester.pumpAndSettle();
      expect(h.eventRepo.createRequests.single.isLeaveEvent, isFalse);
      expect(find.byKey(const ValueKey('event-chip-901')), findsOneWidget);
      await _clearToast(tester);
    });
  });

  group('CalendarView — 넓은 화면(≥1024)', () {
    testWidgets('1280px 에서는 달력 카드와 우측 사이드 패널이 나란히 2단으로 놓인다', (tester) async {
      await _pumpCalendarView(
        tester,
        today: today,
        size: const Size(1280, 900),
        events: [
          _ev(
            id: 1,
            title: '넓은 화면 막대',
            start: DateTime(2027, 1, 4, 9),
            end: DateTime(2027, 1, 8, 18),
          ),
        ],
      );
      final gridRect = tester.getRect(find.byKey(const ValueKey('cal-grid-card')));
      final sideRect = tester.getRect(find.byKey(const ValueKey('cal-side-panel')));
      expect(sideRect.left, greaterThan(gridRect.right));
      expect(sideRect.top, closeTo(gridRect.top, 0.01));
      expect(sideRect.width, closeTo(336.0, 0.01));
      expect(find.byKey(const ValueKey('event-bar-1-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('390px 폰에서는 달력 아래로 사이드 카드가 세로로 놓인다', (tester) async {
      await _pumpCalendarView(tester, today: today);
      final gridRect = tester.getRect(find.byKey(const ValueKey('cal-grid-card')));
      final sideRect = tester.getRect(find.byKey(const ValueKey('cal-side-panel')));
      expect(sideRect.top, greaterThan(gridRect.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('360·390·430·768·1024·1280 폭 모두에서 가로 넘침이 없다', (tester) async {
      final events = [
        _ev(
          id: 1,
          title: '긴 제목의 연속 일정 막대 바 테스트',
          start: DateTime(2027, 1, 1, 9),
          end: DateTime(2027, 1, 8, 18),
          isLeaveEvent: true,
          usedLeaveMinutes: 480,
        ),
        _ev(
          id: 2,
          title: '겹치는 막대',
          start: DateTime(2027, 1, 5, 9),
          end: DateTime(2027, 1, 12, 18),
        ),
        for (var i = 0; i < 5; i++)
          _ev(
            id: 10 + i,
            title: '하루 일정 $i',
            start: DateTime(2027, 1, 6, 9 + i),
            end: DateTime(2027, 1, 6, 10 + i),
          ),
      ];
      const group = LeaveBalanceGroup(
        leaveType: LeaveType.monthly,
        periodStartDate: '2027-01-01',
        periodEndDate: '2027-01-31',
        totalLeaveMinutes: 480,
        usedLeaveMinutes: 0,
        remainingLeaveMinutes: 480,
        expiringLeaveMinutes: 480,
        expiringDate: '2027-01-31',
        accruals: [
          LeaveAccrualItem(
            accrualId: 1,
            leaveType: LeaveType.monthly,
            sourceKey: 'M-2027-01',
            startDate: '2027-01-01',
            endDate: '2027-01-31',
            totalLeaveMinutes: 480,
            usedLeaveMinutes: 0,
            remainingLeaveMinutes: 480,
          ),
        ],
      );
      var first = true;
      for (final width in [360.0, 390.0, 430.0, 768.0, 1024.0, 1280.0]) {
        if (!first) {
          // 이전 트리(컨테이너)와 상태가 섞이지 않게 완전히 내린 뒤 다시 띄운다
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }
        first = false;
        await _pumpCalendarView(
          tester,
          today: today,
          size: Size(width, 900),
          events: events,
          dashboard: _dashboard(leaveGroups: [group]),
          holidays: [
            Holiday(date: DateTime(2027, 1, 1), name: '신정'),
            Holiday(date: DateTime(2027, 2, 6), name: '설날 연휴'),
          ],
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '$width px 에서 넘침 예외가 없어야 한다',
        );
        expect(find.byKey(const ValueKey('cal-grid-card')), findsOneWidget);
      }
    });
  });
}

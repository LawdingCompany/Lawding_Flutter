import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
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
import 'package:lawding_flutter/domain/repositories/user_repository.dart';
import 'package:lawding_flutter/presentation/providers/calendar_data_controller.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';

import '../helpers/fake_leave_policy_repositories.dart';

class _EventsRepo implements CalendarEventRepository {
  final Map<String, List<CalendarEventEntity>> byMonth = {};
  int getCalls = 0;
  NetworkError? failOnce;

  @override
  Future<Result<List<CalendarEventEntity>, NetworkError>> getCalendarEvents({
    required int year,
    required int month,
  }) async {
    getCalls++;
    final f = failOnce;
    if (f != null) {
      failOnce = null;
      return Failure(f);
    }
    return Success(List.of(byMonth['$year-$month'] ?? const []));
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
  Future<Result<CalendarEventCreated, NetworkError>> createCalendarEventReturning({
    required CalendarEventRequest request,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<void, NetworkError>> updateCalendarEvent({
    required int id,
    required CalendarEventRequest request,
  }) async => const Success(null);

  @override
  Future<Result<void, NetworkError>> deleteCalendarEvent({
    required int id,
  }) async => const Success(null);
}

class _HolidayRepo implements HolidayRepository {
  int calls = 0;
  bool failOnce = false;

  @override
  Future<Result<List<Holiday>, NetworkError>> getHolidays({
    required int startYear,
    required int endYear,
  }) async {
    calls++;
    if (failOnce) {
      failOnce = false;
      return const Failure(ServerError(message: '공휴일 오류'));
    }
    return Success([
      Holiday(date: DateTime(startYear, 1, 1), name: '신정'),
    ]);
  }
}

class _DashboardRepo implements LeaveDashboardRepository {
  int calls = 0;
  LeaveDashboard dashboard = const LeaveDashboard(
    remainingLeaveMinutes: 2880,
    avgDailyWorkHours: 8,
    totalLeaveMinutes: 4800,
    nextLeaveAccrualDate: '2027-01-01',
    expiringLeaveMinutes: 0,
    leavePeriodStartDate: '2027-01-01',
    leavePeriodEndDate: '2027-12-31',
    recentLeaveUsages: [],
  );
  NetworkError? failOnce;

  @override
  Future<Result<LeaveDashboard, NetworkError>> get({
    bool excludePendingAnnual = true,
  }) async {
    calls++;
    final f = failOnce;
    if (f != null) {
      failOnce = null;
      return Failure(f);
    }
    return Success(dashboard);
  }
}

class _AccrualRepo implements LeaveAccrualRepository {
  int calls = 0;

  @override
  Future<Result<LeaveAccrualList, NetworkError>> fetchAccruals({
    bool excludePendingAnnual = true,
  }) async {
    calls++;
    return const Success(
      LeaveAccrualList(
        totalLeaveMinutes: 4800,
        usedLeaveMinutes: 0,
        remainingLeaveMinutes: 4800,
        deductedLeaveMinutes: 0,
        avgDailyWorkHours: 8,
        periodStartDate: '2027-01-01',
        periodEndDate: '2027-12-31',
        accruals: [],
      ),
    );
  }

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

class _UserRepo implements UserRepository {
  int calls = 0;
  int userId = 1;
  NetworkError? failOnce;

  UserMe _me(int id) => UserMe(
    user: UserProfile(
      id: id,
      username: 'u$id',
      email: 'e@test.com',
      provider: 'kakao',
      nickname: '재윤',
      onboardingCompleted: true,
      deleted: false,
    ),
    leavePolicy: makePolicy(leaveUsageType: LeaveUsageType.hourly),
    leaveBalance: const LeaveYearlyBalance(
      usedLeaveMinutes: 960,
      remainingLeaveMinutes: 3840,
      totalLeaveMinutes: 4800,
      avgDailyWorkHours: 8,
      startDate: '2027-01-01',
      endDate: '2027-12-31',
    ),
    leaveSetupRequired: false,
  );

  @override
  Future<Result<UserMe, NetworkError>> getMe({
    bool excludePendingAnnual = true,
  }) async {
    calls++;
    final f = failOnce;
    if (f != null) {
      failOnce = null;
      return Failure(f);
    }
    return Success(_me(userId));
  }

  @override
  Future<Result<UserProfile?, NetworkError>> updateProfile({
    required String nickname,
  }) async => Success(UserProfile(
    id: userId,
    username: 'u$userId',
    email: 'e@test.com',
    provider: 'kakao',
    nickname: nickname,
    onboardingCompleted: true,
    deleted: false,
  ));

  @override
  Future<Result<void, NetworkError>> deleteAccount() async =>
      const Success(null);

  @override
  Future<Result<void, NetworkError>> updateRemainingLeaveMinutes({
    required int remainingLeaveMinutes,
  }) async => const Success(null);
}

void main() {
  late _EventsRepo eventsRepo;
  late _HolidayRepo holidayRepo;
  late _DashboardRepo dashboardRepo;
  late _AccrualRepo accrualRepo;
  late _UserRepo userRepo;
  late ProviderContainer container;

  CalendarDataController controller() =>
      container.read(calendarDataProvider.notifier);

  setUp(() {
    eventsRepo = _EventsRepo();
    holidayRepo = _HolidayRepo();
    dashboardRepo = _DashboardRepo();
    accrualRepo = _AccrualRepo();
    userRepo = _UserRepo();
    container = ProviderContainer(
      overrides: [
        calendarEventRepositoryProvider.overrideWithValue(eventsRepo),
        holidayRepositoryProvider.overrideWithValue(holidayRepo),
        leaveDashboardRepositoryProvider.overrideWithValue(dashboardRepo),
        leaveAccrualRepositoryProvider.overrideWithValue(accrualRepo),
        userRepositoryProvider.overrideWithValue(userRepo),
      ],
    );
    addTearDown(container.dispose);
  });

  CalendarEventEntity ev(int id, String title) => CalendarEventEntity(
    id: id,
    title: title,
    description: '',
    startDatetime: DateTime(2027, 1, 4, 9),
    endDatetime: DateTime(2027, 1, 4, 10),
    usedLeaveMinutes: 0,
    isAllDay: false,
    isLeaveEvent: false,
  );

  group('월별 일정 캐시', () {
    test('같은 달은 한 번만 불러오고, 다른 달은 따로 불러온다', () async {
      eventsRepo.byMonth['2027-1'] = [ev(1, '일정')];
      await controller().loadEvents(2027, 1);
      await controller().loadEvents(2027, 1);
      expect(eventsRepo.getCalls, 1);
      expect(container.read(calendarDataProvider).eventsByMonth['2027-1']!.length, 1);

      await controller().loadEvents(2027, 2);
      expect(eventsRepo.getCalls, 2);
    });

    test('불러온 달만 로컬 패치하고, 불러오지 않은 달은 건드리지 않는다', () async {
      eventsRepo.byMonth['2027-1'] = [ev(1, '기존')];
      await controller().loadEvents(2027, 1);

      // 2월은 아직 캐시 없음 → 패치해도 무시
      controller().patchEventsMonth(2027, 2, (list) => [ev(2, '무시')]);
      var state = container.read(calendarDataProvider);
      expect(state.eventsByMonth.containsKey('2027-2'), isFalse);

      controller().patchEventsMonth(2027, 1, (list) => [...list, ev(3, '추가')]);
      state = container.read(calendarDataProvider);
      expect(state.eventsByMonth['2027-1']!.map((e) => e.id), [1, 3]);
      expect(eventsRepo.getCalls, 1, reason: '로컬 패치는 재조회하지 않는다');
    });

    test('invalidateEvents 는 캐시를 비우고 버전을 올려 다음 호출에 다시 부르게 한다', () async {
      await controller().loadEvents(2027, 1);
      final before = container.read(calendarDataProvider).eventsVersion;
      controller().invalidateEvents();
      final state = container.read(calendarDataProvider);
      expect(state.eventsByMonth, isEmpty);
      expect(state.eventsVersion, before + 1);

      await controller().loadEvents(2027, 1);
      expect(eventsRepo.getCalls, 2);
    });

    test('실패하면 그 달의 오류 메시지를 남기고, 다시 시도하면 성공 결과로 덮는다', () async {
      eventsRepo.failOnce = const ServerError(message: '일정을 불러오지 못했어요.');
      await controller().loadEvents(2027, 1);
      var state = container.read(calendarDataProvider);
      expect(state.eventsErrorByMonth['2027-1'], '일정을 불러오지 못했어요.');
      expect(state.eventsLoadingByMonth['2027-1'], isFalse);

      await controller().loadEvents(2027, 1);
      state = container.read(calendarDataProvider);
      expect(state.eventsErrorByMonth.containsKey('2027-1'), isFalse);
      expect(state.eventsByMonth.containsKey('2027-1'), isTrue);
      expect(eventsRepo.getCalls, 2);
    });
  });

  group('공휴일 캐시', () {
    test('연도 범위 키로 캐시하고, 실패는 캐시하지 않아 다음에 다시 시도한다', () async {
      holidayRepo.failOnce = true;
      await controller().loadHolidays(2026, 2028);
      expect(container.read(calendarDataProvider).holidaysByRange['2026-2028'], isNull);
      expect(holidayRepo.calls, 1);

      await controller().loadHolidays(2026, 2028);
      await controller().loadHolidays(2026, 2028);
      expect(holidayRepo.calls, 2);
      expect(
        container.read(calendarDataProvider).holidaysByRange['2026-2028']!.length,
        1,
      );
    });
  });

  group('대시보드 캐시', () {
    test('캐시가 살아 있으면 다시 부르지 않고, force=true 면 다시 부른다', () async {
      final first = await controller().loadDashboard();
      expect(first, isNotNull);
      await controller().loadDashboard();
      expect(dashboardRepo.calls, 1);

      await controller().loadDashboard(force: true);
      expect(dashboardRepo.calls, 2);
    });

    test('applyDashboard 는 캐시를 바로 바꾸고 곧바로 다시 부르지 않는다', () async {
      await controller().loadDashboard();
      final updated = await _DashboardRepo().get();
      final next = (updated as Success<LeaveDashboard, NetworkError>).value;
      controller().applyDashboard(
        LeaveDashboard(
          remainingLeaveMinutes: 123,
          avgDailyWorkHours: next.avgDailyWorkHours,
          totalLeaveMinutes: next.totalLeaveMinutes,
          nextLeaveAccrualDate: next.nextLeaveAccrualDate,
          expiringLeaveMinutes: next.expiringLeaveMinutes,
          leavePeriodStartDate: next.leavePeriodStartDate,
          leavePeriodEndDate: next.leavePeriodEndDate,
          recentLeaveUsages: next.recentLeaveUsages,
        ),
      );
      expect(container.read(calendarDataProvider).dashboard!.remainingLeaveMinutes, 123);
      await controller().loadDashboard();
      expect(dashboardRepo.calls, 1);
    });

    test('invalidateDashboard 는 버전을 올리고 다음 loadDashboard 에서 다시 부른다', () async {
      await controller().loadDashboard();
      controller().invalidateDashboard();
      expect(container.read(calendarDataProvider).dashboardVersion, 1);
      await controller().loadDashboard();
      expect(dashboardRepo.calls, 2);
    });

    test('실패하면 오류 메시지를 남긴다', () async {
      dashboardRepo.failOnce = const ServerError(message: '대시보드 오류');
      final result = await controller().loadDashboard();
      expect(result, isNull);
      expect(container.read(calendarDataProvider).dashboardError, '대시보드 오류');
    });
  });

  group('내 정보·잔액 패치', () {
    test('loadMe 는 캐시 후 다시 부르지 않고, force 로 다시 받는다', () async {
      await controller().loadMe();
      await controller().loadMe();
      expect(userRepo.calls, 1);
      expect(container.read(calendarDataProvider).me!.user.id, 1);

      await controller().loadMe(force: true);
      expect(userRepo.calls, 2);
    });

    test('patchBalance 는 /users/me 재호출 없이 잔액을 국소 반영한다', () async {
      await controller().loadMe();
      controller().patchBalance(
        totalLeaveMinutes: 7200,
        remainingLeaveMinutes: 5000,
        usedLeaveMinutes: 2200,
        avgDailyWorkHours: 8,
        startDate: '2027-01-01',
        endDate: '2027-12-31',
      );
      final me = container.read(calendarDataProvider).me!;
      expect(me.leaveBalance!.remainingLeaveMinutes, 5000);
      expect(me.leaveBalance!.usedLeaveMinutes, 2200);
      expect(me.leavePolicy, isNotNull, reason: '정책은 그대로 유지');
      expect(userRepo.calls, 1);
    });

    test('다른 계정으로 바뀌면 사용자 범위 캐시를 비운다', () async {
      await controller().loadMe();
      await controller().loadEvents(2027, 1);
      await controller().loadDashboard();
      expect(container.read(calendarDataProvider).eventsByMonth, isNotEmpty);

      userRepo.userId = 2;
      await controller().loadMe(force: true);
      final state = container.read(calendarDataProvider);
      expect(state.me!.user.id, 2);
      expect(state.eventsByMonth, isEmpty);
      expect(state.dashboard, isNull);
    });

    test('연차 발생분 캐시는 한 번만 불러오고 invalidateAccruals 뒤 다시 부른다', () async {
      await controller().loadAccruals();
      await controller().loadAccruals();
      expect(accrualRepo.calls, 1);
      controller().invalidateAccruals();
      expect(container.read(calendarDataProvider).accruals, isNull);
      await controller().loadAccruals();
      expect(accrualRepo.calls, 2);
    });
  });
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_settlement.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/repositories/leave_policy_repository.dart';
import 'package:lawding_flutter/presentation/providers/calendar_data_controller.dart';
import 'package:lawding_flutter/presentation/providers/phase4_providers.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/dashboard_view.dart';
import 'package:lawding_flutter/shared/theme/event_colors.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';
import '../../helpers/phase4_fakes.dart';

class _ControllablePolicyRepository implements LeavePolicyRepository {
  final List<bool> expiryCalls = [];
  Completer<Result<void, NetworkError>>? expiryCompleter;
  bool failExpiry = false;
  final List<LeavePolicyRequest> updateRequests = [];
  String? lastReauthToken;

  @override
  Future<Result<LeavePolicy, NetworkError>> fetch() async =>
      Success(makePolicy());

  @override
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request) async =>
      const Success(null);

  @override
  Future<Result<void, NetworkError>> delete() async => const Success(null);

  @override
  Future<Result<void, NetworkError>> update(
    LeavePolicyRequest request, {
    String? reauthToken,
  }) async {
    updateRequests.add(request);
    lastReauthToken = reauthToken;
    return const Success(null);
  }

  @override
  Future<Result<void, NetworkError>> updateMonthlyExpiry({
    required bool useFiscalYearExpiry,
  }) {
    expiryCalls.add(useFiscalYearExpiry);
    final completer = expiryCompleter;
    if (completer != null) {
      expiryCompleter = null;
      return completer.future;
    }
    if (failExpiry) {
      return Future.value(
        const Failure(ServerError(message: '월차 만료일 설정을 바꾸지 못했어요.')),
      );
    }
    return Future.value(const Success(null));
  }
}

LeaveAccrualItem _monthlyAccrual({String? effectiveEnd}) => LeaveAccrualItem(
  accrualId: 1,
  leaveType: LeaveType.monthly,
  grantType: LeaveGrantType.batch,
  sourceKey: 'm1',
  startDate: '2026-01-01',
  endDate: '2026-12-31',
  effectiveEndDate: effectiveEnd,
  fiscalYearEndDate: '2027-12-31',
  totalLeaveMinutes: 6 * 480,
  usedLeaveMinutes: 3 * 480,
  remainingLeaveMinutes: 3 * 480,
);

LeaveAccrualItem _annualAccrual() => const LeaveAccrualItem(
  accrualId: 2,
  leaveType: LeaveType.annual,
  grantType: LeaveGrantType.initial,
  sourceKey: 'a1',
  startDate: '2027-01-01',
  endDate: '2027-06-30',
  totalLeaveMinutes: 15 * 480,
  usedLeaveMinutes: 10 * 480,
  remainingLeaveMinutes: 5 * 480,
);

LeaveDashboard _dashboard({
  bool on = false,
  bool withMonthly = true,
  bool withAnnual = true,
  int basis = 2,
  bool leaveSetupRequired = false,
  List<RecentLeaveUsage> recent = const [],
}) {
  final groups = <LeaveBalanceGroup>[];
  if (withMonthly) {
    groups.add(
      LeaveBalanceGroup(
        leaveType: LeaveType.monthly,
        periodStartDate: '2026-01-01',
        periodEndDate: on ? '2027-12-31' : '2026-12-31',
        totalLeaveMinutes: 6 * 480,
        usedLeaveMinutes: 3 * 480,
        remainingLeaveMinutes: 3 * 480,
        expiringLeaveMinutes: 3 * 480,
        expiringDate: on ? '2027-12-31' : '2026-12-31',
        accruals: [_monthlyAccrual(effectiveEnd: on ? '2027-12-31' : null)],
      ),
    );
  }
  if (withAnnual) {
    groups.add(
      LeaveBalanceGroup(
        leaveType: LeaveType.annual,
        periodStartDate: '2027-01-01',
        periodEndDate: '2027-06-30',
        totalLeaveMinutes: 15 * 480,
        usedLeaveMinutes: 10 * 480,
        remainingLeaveMinutes: 5 * 480,
        expiringLeaveMinutes: 5 * 480,
        expiringDate: '2027-06-30',
        accruals: [_annualAccrual()],
      ),
    );
  }
  final total = leaveSetupRequired
      ? 0
      : groups.fold<int>(0, (s, g) => s + g.totalLeaveMinutes);
  final remaining = leaveSetupRequired
      ? 0
      : groups.fold<int>(0, (s, g) => s + g.remainingLeaveMinutes);
  return LeaveDashboard(
    remainingLeaveMinutes: remaining,
    avgDailyWorkHours: 8,
    totalLeaveMinutes: total,
    nextLeaveAccrualDate: '2028-01-01',
    expiringLeaveMinutes: leaveSetupRequired
        ? 0
        : groups.fold<int>(0, (s, g) => s + g.expiringLeaveMinutes),
    leavePeriodStartDate: '2026-01-01',
    leavePeriodEndDate: '2026-12-31',
    recentLeaveUsages: recent,
    leaveAccrualBasis: basis,
    fiscalYearBaseMonth: basis == 2 ? 1 : null,
    expiringLeaveDate: leaveSetupRequired
        ? null
        : (on ? '2027-06-30' : (withMonthly ? '2026-12-31' : '2027-06-30')),
    leaveGroups: groups,
    useFiscalYearMonthlyExpiry: on,
    leaveSetupRequired: leaveSetupRequired,
  );
}

UserMe _me({
  int basis = 2,
  bool leaveSetupRequired = false,
}) {
  final base = makeUserMe(
    leaveAccrualBasis: basis,
    fiscalYearBaseMonth: basis == 2 ? 1 : null,
  );
  return UserMe(
    user: base.user,
    leavePolicy: base.leavePolicy,
    leaveBalance: leaveSetupRequired ? null : base.leaveBalance,
    leaveSetupRequired: leaveSetupRequired,
  );
}

class _Harness {
  final eventRepo = FakeCalendarEventRepository();
  final holidayRepo = FakeHolidayRepository();
  final userRepo = FakeUserRepository();
  final accrualRepo = FakeAccrualRepository();
  final settlementRepo = FakeLeaveSettlementRepository();
  final policyRepo = _ControllablePolicyRepository();
  late FakeDashboardRepository dashboardRepo;
  late ProviderContainer container;
  int leaveResetTaps = 0;
}

Future<_Harness> _pumpDashboard(
  WidgetTester tester, {
  required LeaveDashboard dashboard,
  UserMe? me,
  Size size = const Size(390, 844),
  bool auth = true,
  DateTime? initialToday,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final h = _Harness();
  h.dashboardRepo = FakeDashboardRepository(dashboard);
  h.container = ProviderContainer(
    overrides: [
      calendarEventRepositoryProvider.overrideWithValue(h.eventRepo),
      holidayRepositoryProvider.overrideWithValue(h.holidayRepo),
      leaveDashboardRepositoryProvider.overrideWithValue(h.dashboardRepo),
      leaveAccrualRepositoryProvider.overrideWithValue(h.accrualRepo),
      userRepositoryProvider.overrideWithValue(h.userRepo),
      leavePolicyRepositoryProvider.overrideWithValue(h.policyRepo),
      leaveSettlementRepositoryProvider.overrideWithValue(h.settlementRepo),
    ],
  );
  addTearDown(h.container.dispose);
  h.container.read(calendarDataProvider.notifier).applyMe(me ?? _me());
  h.container.read(calendarAuthStateProvider.notifier).state = auth;

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: WebDashboardView(
            enableWidgetSync: false,
            initialToday: initialToday,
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
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  tearDown(WebToast.dismissAll);

  group('WebDashboardView — 연차별 현황 (월차/연차/혼합)', () {
    testWidgets('연차 전용 — 연차 카드 1개만, 월차 문구 0', (tester) async {
      await _pumpDashboard(
        tester,
        dashboard: _dashboard(withMonthly: false, basis: 1),
        me: _me(basis: 1),
      );
      expect(find.text('연차별 현황'), findsOneWidget);
      expect(find.text('발생분 기준으로 계산했어요'), findsOneWidget);
      expect(find.text('연차'), findsOneWidget);
      expect(find.text('근속 1년마다 발생'), findsOneWidget);
      expect(find.textContaining('월차'), findsNothing);
      expect(find.byKey(const ValueKey('dash-monthly-expiry-card')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('연차 전용(회계연도 기준) — 월차가 없으니 월차 만료일 카드도 없다', (tester) async {
      await _pumpDashboard(
        tester,
        dashboard: _dashboard(withMonthly: false, basis: 2),
        me: _me(basis: 2),
      );
      expect(find.textContaining('월차'), findsNothing);
      expect(find.byKey(const ValueKey('dash-monthly-expiry-card')), findsNothing);
    });

    testWidgets('월차+연차 혼합(회계연도 기준) — 두 카드 + 월차 만료일 2칸 세그먼트', (tester) async {
      await _pumpDashboard(tester, dashboard: _dashboard(), me: _me());
      expect(find.text('연차별 현황'), findsOneWidget);
      expect(find.text('월차'), findsWidgets);
      expect(find.text('연차'), findsWidgets);
      expect(find.text('입사 1년 미만 동안 매월 지급'), findsOneWidget);
      expect(find.text('근속 1년마다 발생'), findsOneWidget);
      expect(find.text('발생 내역 '), findsWidgets);
      expect(find.byKey(const ValueKey('dash-monthly-expiry-card')), findsOneWidget);
      expect(find.text('월차 만료일'), findsOneWidget);
      expect(find.text('회사가 월차도 회계연도 말일까지 쓰게 해 줘요'), findsOneWidget);
      expect(find.byKey(const ValueKey('monthly-expiry-legal')), findsOneWidget);
      expect(find.byKey(const ValueKey('monthly-expiry-fiscal')), findsOneWidget);
      expect(find.text('법정 만료일'), findsOneWidget);
      expect(find.text('회계연도 말일'), findsOneWidget);
      expect(find.text('2026.12.31'), findsWidgets);
      expect(find.text('2027.12.31'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('월차 전용 — 월차 카드 1개, 연차 카드 없음', (tester) async {
      final dash = _dashboard(withAnnual: false);
      await _pumpDashboard(tester, dashboard: dash, me: _me());
      expect(find.text('연차별 현황'), findsOneWidget);
      expect(find.text('월차'), findsWidgets);
      // 카드 제목 '연차' 는 없어야 한다(헤더의 다른 문구와 별개로 정확히 '연차' 텍스트 없음)
      expect(find.text('연차'), findsNothing);
      expect(find.text('근속 1년마다 발생'), findsNothing);
      expect(find.byKey(const ValueKey('dash-monthly-expiry-card')), findsOneWidget);
    });

    testWidgets('360·390·430·768·1024·1280px 가로 넘침 0', (tester) async {
      for (final width in [360.0, 390.0, 430.0, 768.0, 1024.0, 1280.0]) {
        await _pumpDashboard(
          tester,
          dashboard: _dashboard(),
          me: _me(),
          size: Size(width, 900),
        );
        expect(tester.takeException(), isNull, reason: 'width=$width');
      }
    });
  });

  group('WebDashboardView — 히어로·KPI·안내', () {
    testWidgets('히어로 남은 연차 + 4 KPI + 실제 발생분 기간', (tester) async {
      await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        size: const Size(1280, 1000),
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dash-hero-remaining'))).data,
        '8일',
      );
      expect(find.text('총 21일 중 13일 사용'), findsOneWidget);
      expect(find.text('총 연차의 62%'), findsOneWidget);
      expect(find.text('남은 연차'), findsWidgets);
      expect(find.text('지금 바로 사용할 수 있어요'), findsOneWidget);
      expect(find.text('만료 예정 연차'), findsOneWidget);
      // resolveLeavePeriod — 가장 이른 발생일 ~ 가장 늦은 적용 만료일
      expect(find.text('2026.01.01 ~ 2027.06.30'), findsWidgets);
      expect(find.text('2026.12.31 만료'), findsOneWidget);
      // 연차 정보 4행
      expect(find.text('연차 정보'), findsOneWidget);
      expect(find.text('연차 산정 기준'), findsOneWidget);
      expect(find.text('회계연도 기준 (1월 시작)'), findsOneWidget);
      expect(find.text('다음 연차 발생일'), findsOneWidget);
      expect(find.text('2028.01.01'), findsOneWidget);
      expect(find.text('하루 평균 근무시간'), findsOneWidget);
      expect(find.text('8시간'), findsOneWidget);
    });

    testWidgets('미입력 상태 — 안내 카드 + 재설정 CTA, 요약·연차별 현황 숨김', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(leaveSetupRequired: true),
        me: _me(leaveSetupRequired: true),
      );
      expect(find.text('아직 연차일수가 입력되지 않았어요'), findsOneWidget);
      expect(
        find.textContaining('연차 정책이 바뀌어 기존 연차 정보가 초기화됐어요'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('dash-setup-reset')), findsOneWidget);
      expect(find.text('연차별 현황'), findsNothing);
      expect(find.text('남은 연차'), findsNothing); // 히어로·KPI 숨김
      expect(find.text('퇴사할 때 내 연차수당 챙기기'), findsNothing);
      expect(find.text('최근 연차 사용 내역'), findsOneWidget);
      expect(find.text('내 연차, 이렇게 남아 있어요'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dash-setup-reset')));
      await tester.pump();
      expect(h.leaveResetTaps, 1);
    });

    testWidgets('헤더 「연차일수 재설정」 버튼 → 콜백, 새로고침 → 강제 재조회', (tester) async {
      final h = await _pumpDashboard(tester, dashboard: _dashboard(), me: _me());
      expect(h.dashboardRepo.calls, 1);
      await tester.tap(find.byKey(const ValueKey('dash-refresh')));
      await tester.pumpAndSettle();
      expect(h.dashboardRepo.calls, 2);
      await tester.tap(find.byKey(const ValueKey('dash-leave-reset')));
      await tester.pump();
      expect(h.leaveResetTaps, 1);
      expect(h.dashboardRepo.excludePendingAnnual, isTrue);
    });

    testWidgets('오류 배너 + 다시 시도', (tester) async {
      final h = await _pumpDashboard(tester, dashboard: _dashboard(), me: _me());
      // 강제 재조회가 실패하도록 바꾼다
      h.dashboardRepo.failure = const Failure(ServerError(message: '대시보드 오류'));
      await tester.tap(find.byKey(const ValueKey('dash-refresh')));
      await tester.pumpAndSettle();
      expect(find.text('대시보드 오류'), findsOneWidget);
      h.dashboardRepo.failure = null;
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(find.text('대시보드 오류'), findsNothing);
    });
  });

  group('WebDashboardView — 월차 만료일 0ms 낙관적 토글', () {
    testWidgets('누르는 즉시 화면이 먼저 바뀌고 PATCH 응답은 뒤에서 기다린다', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        size: const Size(1280, 1800),
      );
      expect(find.text('2026.01.01 ~ 2027.06.30'), findsWidgets);
      final completer = Completer<Result<void, NetworkError>>();
      h.policyRepo.expiryCompleter = completer;

      await tester.tap(find.byKey(const ValueKey('monthly-expiry-fiscal')));
      await tester.pump(); // 응답 전 프레임 — 낙관적 반영 확인

      expect(h.policyRepo.expiryCalls, [true]);
      // resolveLeavePeriod 가 즉시 회계연도 말일(2027.12.31)까지로 바뀐다
      expect(find.text('2026.01.01 ~ 2027.12.31'), findsWidgets);

      completer.complete(const Success(null));
      await tester.pumpAndSettle();
      expect(find.text('2026.01.01 ~ 2027.12.31'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('실패하면 마지막 저장값으로 롤백 + 오류 토스트', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        size: const Size(1280, 1800),
      );
      final completer = Completer<Result<void, NetworkError>>();
      h.policyRepo.expiryCompleter = completer;

      await tester.tap(find.byKey(const ValueKey('monthly-expiry-fiscal')));
      await tester.pump();
      // 낙관적 반영은 먼저 됐다
      expect(find.text('2026.01.01 ~ 2027.12.31'), findsWidgets);

      completer.complete(
        const Failure(ServerError(message: '월차 만료일 설정을 바꾸지 못했어요.')),
      );
      await tester.pumpAndSettle();
      // 실패 → 마지막 저장값(법정 만료일)으로 롤백
      expect(find.text('2026.01.01 ~ 2027.06.30'), findsWidgets);
      expect(find.text('월차 만료일 설정을 바꾸지 못했어요.'), findsOneWidget);
      await _clearToast(tester);
    });

    testWidgets('연타하면 마지막 값만 남기고 이어서 저장한다', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        size: const Size(1280, 1800),
      );
      final first = Completer<Result<void, NetworkError>>();
      final second = Completer<Result<void, NetworkError>>();
      h.policyRepo.expiryCompleter = first;

      await tester.tap(find.byKey(const ValueKey('monthly-expiry-fiscal')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('monthly-expiry-legal')));
      await tester.pump();
      expect(h.policyRepo.expiryCalls, [true]);
      // 두 번째 클릭으로 화면은 즉시 법정으로 돌아갔다
      expect(find.text('2026.01.01 ~ 2027.06.30'), findsWidgets);

      first.complete(const Success(null));
      await tester.pump();
      await tester.pump();
      // 첫 요청 성공 뒤 원하는 값(false)을 이어서 저장
      expect(h.policyRepo.expiryCalls, [true, false]);
      h.policyRepo.expiryCompleter = second;
      second.complete(const Success(null));
      await tester.pumpAndSettle();
      expect(find.text('2026.01.01 ~ 2027.06.30'), findsWidgets);
    });
  });

  group('WebDashboardView — 최근 연차 사용 내역', () {
    testWidgets('일정 색 도트(EventColors)와 날짜·사용시간 배지', (tester) async {
      const recent = [
        RecentLeaveUsage(
          startDatetime: '2026-12-30T09:00:00',
          endDatetime: '2026-12-30T18:00:00',
          usedLeaveMinutes: 480,
          color: EventColorCode.rose,
        ),
        RecentLeaveUsage(
          startDatetime: '2026-12-24T09:00:00',
          endDatetime: '2026-12-25T18:00:00',
          usedLeaveMinutes: 960,
        ),
      ];
      await _pumpDashboard(
        tester,
        dashboard: _dashboard(recent: recent),
        me: _me(),
      );
      expect(find.text('최근 연차 사용 내역'), findsOneWidget);
      expect(find.text('2건'), findsOneWidget);
      expect(find.text('12월 30일 (수)'), findsOneWidget);
      expect(find.text('2026.12.30 ~ 2026.12.30'), findsOneWidget);
      expect(find.text('12월 24일 (목) ~ 12월 25일 (금)'), findsOneWidget);
      expect(find.text('1일'), findsOneWidget);
      expect(find.text('2일'), findsOneWidget);
      final dot = tester.widget<Container>(
        find.byKey(const ValueKey('usage-dot-0')),
      );
      final decoration = dot.decoration! as BoxDecoration;
      expect(decoration.color, EventColors.of(EventColorCode.rose).dot);
      final dot1 = tester.widget<Container>(
        find.byKey(const ValueKey('usage-dot-1')),
      );
      expect(
        (dot1.decoration! as BoxDecoration).color,
        EventColors.of(EventColorCode.blue).dot,
      );
    });

    testWidgets('사용 내역이 없으면 빈 상태 문구', (tester) async {
      await _pumpDashboard(tester, dashboard: _dashboard(), me: _me());
      expect(find.text('아직 사용한 연차가 없어요'), findsOneWidget);
      expect(find.text('캘린더에서 연차 일정을 등록하면 여기에 보여요.'), findsOneWidget);
    });
  });

  group('WebDashboardView — 퇴사 정산 배너 → 모달', () {
    testWidgets('배너 문구(2017.5.30 이후 입사자) → 모달 요약·차이·주의문구·행정해석 토글', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        initialToday: DateTime(2027, 1, 1),
      );
      expect(find.text('퇴사할 때 내 연차수당 챙기기'), findsOneWidget);
      expect(
        find.textContaining('(2017.5.30 이후 입사자)'),
        findsOneWidget,
      );
      h.settlementRepo.settlement = const LeaveSettlement(
        hireDate: '2020-01-01',
        resignDate: '2027-01-01',
        fiscalYearStartMonth: 1,
        policyBasis: 'HIRE_DATE',
        hireDateTotalDays: 17,
        fiscalYearTotalDays: 15,
        gapDays: 2,
        recommendedBasis: 'HIRE_DATE',
        hireDateBreakdown: [
          LeaveSettlementItem(
            kind: 'MONTHLY',
            label: '월차 1년차',
            serviceYears: 1,
            startDate: '2020-01-01',
            endDate: '2020-12-31',
            days: 11,
          ),
          LeaveSettlementItem(
            kind: 'ANNUAL',
            label: '연차 2년차',
            serviceYears: 2,
            startDate: '2021-01-01',
            endDate: '2021-12-31',
            days: 6,
          ),
        ],
        fiscalYearBreakdown: [
          LeaveSettlementItem(
            kind: 'ANNUAL',
            label: '회계연도 연차',
            serviceYears: 2,
            startDate: '2027-01-01',
            endDate: '2027-12-31',
            days: 15,
          ),
        ],
        notice: 'notice',
      );

      await tester.tap(find.byKey(const ValueKey('open-leave-settlement')));
      await tester.pumpAndSettle();

      expect(h.settlementRepo.requestedDates, ['2027-01-01']);
      // 모달 내용
      expect(find.text('입사일 기준'), findsOneWidget);
      expect(find.text('회계연도 기준'), findsOneWidget);
      expect(find.text('내 설정 기준'), findsWidgets);
      expect(find.text('17일'), findsWidgets);
      expect(find.text('15일'), findsWidgets);
      expect(find.textContaining('입사일 2020.01.01 기준'), findsOneWidget);
      expect(find.textContaining('1월 1일 시작'), findsOneWidget);
      expect(find.text('+2일'), findsOneWidget);
      expect(find.textContaining('더 많아요'), findsOneWidget);
      expect(
        find.textContaining('실제 연차수당은 사내 취업규칙'),
        findsOneWidget,
      );
      // 기본 접힘 → 토글하면 행정해석 문단이 보인다
      expect(find.textContaining('연차유급휴가는 입사일을 기준으로'), findsNothing);
      expect(find.text('행정해석 포함 자세히 보기'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('settlement-law-guide-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settlement-law-guide-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('접기'), findsOneWidget);
      expect(find.textContaining('연차유급휴가는 입사일을 기준으로'), findsOneWidget);
      expect(
        find.textContaining('※ 관련 행정해석: 근기 68207-620'),
        findsOneWidget,
      );
      // 탭 전환 — 회계연도 기준 발생 내역
      await tester.tap(find.byKey(const ValueKey('settlement-tab-fiscal')));
      await tester.pumpAndSettle();
      expect(find.text('회계연도 연차'), findsOneWidget);
      expect(find.text('월차 1년차'), findsNothing);
      // 닫기
      await tester.tap(find.byKey(const ValueKey('settlement-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settlement-close')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('두 기준이 같으면 차이 스트립 문구가 "두 기준이 같아요"', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        initialToday: DateTime(2027, 1, 1),
      );
      h.settlementRepo.settlement = const LeaveSettlement(
        hireDate: '2020-01-01',
        resignDate: '2027-01-01',
        fiscalYearStartMonth: 1,
        policyBasis: 'FISCAL_YEAR',
        hireDateTotalDays: 15,
        fiscalYearTotalDays: 15,
        gapDays: 0,
        recommendedBasis: 'SAME',
      );
      await tester.tap(find.byKey(const ValueKey('open-leave-settlement')));
      await tester.pumpAndSettle();
      expect(find.text('두 기준이 같아요'), findsOneWidget);
      expect(find.text('어느 기준으로 계산해도 발생 연차가 같아요.'), findsOneWidget);
      expect(find.text('아직 발생한 연차가 없어요'), findsOneWidget);
    });

    testWidgets('존재하지 않는 날짜를 입력하면 오류 문구를 보여 준다', (tester) async {
      final h = await _pumpDashboard(
        tester,
        dashboard: _dashboard(),
        me: _me(),
        initialToday: DateTime(2027, 1, 1),
      );
      h.settlementRepo.settlement = const LeaveSettlement(
        hireDate: '2020-01-01',
        resignDate: '2027-01-01',
        fiscalYearStartMonth: 1,
        policyBasis: 'HIRE_DATE',
        hireDateTotalDays: 15,
        fiscalYearTotalDays: 15,
        gapDays: 0,
        recommendedBasis: 'SAME',
      );
      await tester.tap(find.byKey(const ValueKey('open-leave-settlement')));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('settlement-resign-input'));
      await tester.enterText(input, '2027.02.30');
      await tester.pumpAndSettle();
      expect(find.text('존재하지 않는 날짜예요. 다시 확인해 주세요.'), findsOneWidget);
      // 서버 재요청은 일어나지 않는다(잘못된 날짜)
      expect(h.settlementRepo.requestedDates, ['2027-01-01']);
    });
  });
}

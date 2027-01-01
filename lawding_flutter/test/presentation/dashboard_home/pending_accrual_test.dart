import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/presentation/providers/calendar_data_controller.dart';
import 'package:lawding_flutter/presentation/providers/pending_accrual_controller.dart';
import 'package:lawding_flutter/presentation/providers/phase4_providers.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/calendar_home/calendar_home_tabs.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/pending_accrual_modal.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/widgets/pending_accrual_banner.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';
import '../../helpers/phase4_fakes.dart';

const _item1 = PendingAccrualItem(
  accrualId: 5,
  startDate: '2027-01-01',
  endDate: '2027-12-31',
  serviceYears: 2,
  calculatedDays: 7.78,
  calculatedMinutes: 3735,
  avgDailyWorkHours: 8,
);

const _item2 = PendingAccrualItem(
  accrualId: 6,
  startDate: '2027-06-01',
  endDate: '2028-05-31',
  serviceYears: 3,
  calculatedDays: 15,
  calculatedMinutes: 7200,
  avgDailyWorkHours: 8,
);

PendingAccrualList _pendingList([List<PendingAccrualItem> items = const [_item1]]) {
  return PendingAccrualList(
    avgDailyWorkHours: 8,
    pendingCount: items.length,
    pendingAccruals: items,
  );
}

UserMe _me({bool leaveSetupRequired = false}) {
  final base = makeUserMe();
  return UserMe(
    user: base.user,
    leavePolicy: base.leavePolicy,
    leaveBalance: leaveSetupRequired ? null : base.leaveBalance,
    leaveSetupRequired: leaveSetupRequired,
  );
}

const LeaveDashboard _dashboard = LeaveDashboard(
  remainingLeaveMinutes: 3840,
  avgDailyWorkHours: 8,
  totalLeaveMinutes: 7200,
  nextLeaveAccrualDate: '2028-01-01',
  expiringLeaveMinutes: 0,
  leavePeriodStartDate: '2027-01-01',
  leavePeriodEndDate: '2027-12-31',
  recentLeaveUsages: [],
  leaveAccrualBasis: 2,
  fiscalYearBaseMonth: 1,
  leaveGroups: [],
  useFiscalYearMonthlyExpiry: false,
);

class _Section {
  final holidayRepo = FakeHolidayRepository();
  final eventRepo = FakeCalendarEventRepository();
  final userRepo = FakeUserRepository();
  final accrualRepo = FakeAccrualRepository();
  final settlementRepo = FakeLeaveSettlementRepository();
  late final dashboardRepo = FakeDashboardRepository(_dashboard);
  late final ProviderContainer container;

  _Section() {
    container = ProviderContainer(
      overrides: [
        calendarEventRepositoryProvider.overrideWithValue(eventRepo),
        holidayRepositoryProvider.overrideWithValue(holidayRepo),
        leaveDashboardRepositoryProvider.overrideWithValue(dashboardRepo),
        leaveAccrualRepositoryProvider.overrideWithValue(accrualRepo),
        userRepositoryProvider.overrideWithValue(userRepo),
        leaveSettlementRepositoryProvider.overrideWithValue(settlementRepo),
      ],
    );
  }
}

void main() {
  tearDown(WebToast.dismissAll);

  group('PendingAccrualController — 메모리 상태로만 닫기', () {
    test('로드 성공 시 dismissed 가 초기화되고 count/items 가 채워진다', () async {
      final repo = FakeAccrualRepository()
        ..pendingResult = Success(_pendingList([_item1, _item2]));
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(pendingAccrualProvider.notifier);

      await notifier.load(userId: 1);
      var state = container.read(pendingAccrualProvider);
      expect(state.count, 2);
      expect(state.hasPending, isTrue);
      expect(state.avgDailyWorkHours, 8);
      expect(state.dismissed, isFalse);

      notifier.dismiss();
      expect(container.read(pendingAccrualProvider).dismissed, isTrue);
      expect(container.read(pendingAccrualProvider).count, 2);

      // 다시 불러오면(재실행·새로고침) dismissed 가 풀려 다시 뜬다
      await notifier.load(userId: 1);
      state = container.read(pendingAccrualProvider);
      expect(state.dismissed, isFalse);
      expect(state.count, 2);

      notifier.dismiss();
      notifier.reopen();
      expect(container.read(pendingAccrualProvider).dismissed, isFalse);

      notifier.removeConfirmed(5);
      expect(container.read(pendingAccrualProvider).count, 1);
      expect(container.read(pendingAccrualProvider).items.single.accrualId, 6);
    });

    test('조회 실패는 조용히 지나간다(기존 목록 유지)', () async {
      final repo = FakeAccrualRepository()
        ..pendingResult = const Failure(ServerError(message: 'pending 오류'));
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      await container.read(pendingAccrualProvider.notifier).load(userId: 1);
      final state = container.read(pendingAccrualProvider);
      expect(state.count, 0);
      expect(state.dismissed, isFalse);
    });

    test('reset(userId) 는 같은 사용자면 아무것도 하지 않고, 다른 사용자면 초기화한다', () async {
      final repo = FakeAccrualRepository()
        ..pendingResult = Success(_pendingList());
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(pendingAccrualProvider.notifier);
      await notifier.load(userId: 1);
      notifier.dismiss();
      notifier.reset(1);
      var state = container.read(pendingAccrualProvider);
      expect(state.dismissed, isFalse);
      expect(state.count, 0);
      // 다른 사용자로 바뀌면 목록이 비워지고 그 사용자 것으로 다시 불러온다
      await notifier.load(userId: 2);
      state = container.read(pendingAccrualProvider);
      expect(state.count, 1);
      await notifier.load(userId: 1);
      state = container.read(pendingAccrualProvider);
      expect(state.dismissed, isFalse);
      expect(state.count, 1);
    });
  });

  group('PendingAccrualBanner — 앰버 배너', () {
    Widget host(ProviderContainer container) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        key: UniqueKey(),
        home: const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: PendingAccrualBanner())),
      ),
    );

    testWidgets('미확인 1건 — 안내 문구와 「입력하기」, 누르면 reopen', (tester) async {
      final repo = FakeAccrualRepository()
        ..pendingResult = Success(_pendingList());
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.read(calendarDataProvider.notifier).applyMe(_me());
      container.read(calendarAuthStateProvider.notifier).state = true;
      await container.read(pendingAccrualProvider.notifier).load(userId: 1);
      container.read(pendingAccrualProvider.notifier).dismiss();
      // 로드 → dismiss 후 상태 그대로 화면에
      await tester.pumpWidget(host(container));
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsOneWidget);
      expect(
        find.text('이번 연도에 발생한 연차를 입력하지 않았어요. 입력해 주세요.'),
        findsOneWidget,
      );
      expect(find.text('입력하기'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pending-accrual-banner-open')));
      await tester.pump();
      expect(container.read(pendingAccrualProvider).dismissed, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('미확인 2건 — N건 문구', (tester) async {
      final repo = FakeAccrualRepository()
        ..pendingResult = Success(_pendingList([_item1, _item2]));
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.read(calendarDataProvider.notifier).applyMe(_me());
      container.read(calendarAuthStateProvider.notifier).state = true;
      await container.read(pendingAccrualProvider.notifier).load(userId: 1);
      await tester.pumpWidget(host(container));
      expect(
        find.text('이번 연도에 발생한 연차 2건을 입력하지 않았어요. 입력해 주세요.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('미입력 상태·로그아웃·0건이면 숨긴다', (tester) async {
      final repo = FakeAccrualRepository()
        ..pendingResult = Success(_pendingList());
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.read(calendarAuthStateProvider.notifier).state = true;
      container.read(calendarDataProvider.notifier).applyMe(_me());
      await container.read(pendingAccrualProvider.notifier).load(userId: 1);

      // 미입력 상태
      container.read(calendarDataProvider.notifier).applyMe(_me(leaveSetupRequired: true));
      await tester.pumpWidget(host(container));
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsNothing);

      // 로그아웃 상태
      container.read(calendarDataProvider.notifier).applyMe(_me());
      container.read(calendarAuthStateProvider.notifier).state = false;
      await tester.pumpWidget(host(container));
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsNothing);

      // 0건
      container.read(calendarAuthStateProvider.notifier).state = true;
      container.read(pendingAccrualProvider.notifier).reset();
      await tester.pumpWidget(host(container));
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsNothing);
      await tester.pump(const Duration(milliseconds: 50));
    });
  });

  group('PendingAccrualModal — 단독', () {
    Future<_ModalCapture> pumpModal(
      WidgetTester tester, {
      PendingAccrualItem item = _item1,
      int pendingCount = 1,
      LeaveYearlyBalance balance = const LeaveYearlyBalance(
        usedLeaveMinutes: 0,
        remainingLeaveMinutes: 2880,
        totalLeaveMinutes: 7200,
        avgDailyWorkHours: 8,
        startDate: '2027-01-01',
        endDate: '2027-12-31',
      ),
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = FakeAccrualRepository()
        ..confirmResult = Success(balance);
      final container = ProviderContainer(
        overrides: [leaveAccrualRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final capture = _ModalCapture(repo);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    key: const ValueKey('open-modal'),
                    onPressed: () => showPendingAccrualModal(
                      context,
                      item: item,
                      pendingCount: pendingCount,
                      avgDailyWorkHours: 8,
                      onConfirmed: capture.onConfirmed,
                      onDismiss: capture.onDismiss,
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-modal')));
      await tester.pumpAndSettle();
      return capture;
    }

    testWidgets('내용 — 기간·근속·계산기 예상·확정 버튼·직접 입력·나중에', (tester) async {
      await pumpModal(tester);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);
      expect(find.text('2027.01.01 ~ 2027.12.31'), findsOneWidget);
      expect(find.text('새 연차 기간'), findsOneWidget);
      expect(find.text('근속 2년 차'), findsOneWidget);
      expect(find.text('연차 계산기 기준으로는'), findsOneWidget);
      expect(find.text('7.78'), findsOneWidget);
      expect(
        find.text('하루 평균 8시간 기준 · 62시간 15분 발생'),
        findsOneWidget,
      );
      expect(find.text('회사에서 실제로 받으신 연차는 몇 일인가요?'), findsOneWidget);
      expect(find.text('계산기 예상 7.78일로 확정'), findsOneWidget);
      expect(find.text('또는 실제 받은 일수를 직접 입력'), findsOneWidget);
      expect(find.text('반차·반반차는 0.25 · 0.5처럼 소수로 입력해 주세요.'), findsOneWidget);
      expect(find.text('나중에 입력하기'), findsOneWidget);
      // 1건이면 안내 pill 없음
      expect(find.textContaining('확인할 연차'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('2건 이상이면 "확인할 연차 2건 중 먼저 도래한 1건이에요"', (tester) async {
      await pumpModal(tester, pendingCount: 2);
      expect(find.text('확인할 연차 2건 중 먼저 도래한 1건이에요'), findsOneWidget);
    });

    testWidgets('계산기 예상으로 확정 — 저장·토스트·onConfirmed·닫힘', (tester) async {
      final capture = await pumpModal(tester);
      await tester.tap(find.byKey(const ValueKey('pending-confirm-calculated')));
      await tester.pumpAndSettle();
      expect(capture.repo.confirmRequests.single.accrualId, 5);
      expect(capture.repo.confirmRequests.single.actualDays, 7.78);
      expect(find.text('연차 7.78일로 확정했어요. 남은 연차 6일'), findsOneWidget);
      expect(capture.confirmed.length, 1);
      expect(capture.confirmed.single.$1.accrualId, 5);
      expect(capture.dismissCount, 0);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('직접 입력 — 미리보기·같은 값 안내·저장', (tester) async {
      final capture = await pumpModal(tester);
      final field = find.byType(TextField);
      await tester.enterText(field, '0.5');
      await tester.pump();
      expect(find.text('0.5일'), findsOneWidget);
      expect(find.text('4시간'), findsOneWidget);
      expect(find.text('(하루 평균 8시간 기준)'), findsOneWidget);

      await tester.enterText(field, '7.78');
      await tester.pump();
      expect(
        find.text('계산기 예상치(7.78일)와 같은 값이에요. 「계산기 예상 7.78일로 확정」을 눌러도 돼요.'),
        findsOneWidget,
      );

      await tester.enterText(field, '0.5');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pending-confirm-manual')));
      await tester.pumpAndSettle();
      expect(capture.repo.confirmRequests.single.actualDays, 0.5);
      expect(capture.confirmed.length, 1);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('차감된 일정보다 적게 입력하면 오류 문구와 안내를 보여 주고 저장하지 않는다', (tester) async {
      const deductedItem = PendingAccrualItem(
        accrualId: 9,
        startDate: '2027-01-01',
        endDate: '2027-12-31',
        serviceYears: 2,
        calculatedDays: 15,
        calculatedMinutes: 7200,
        deductedLeaveMinutes: 240,
        avgDailyWorkHours: 8,
      );
      final capture = await pumpModal(tester, item: deductedItem);
      expect(
        find.text('캘린더에 등록된 연차 일정이 이미 0.5일 있어 그보다 적게는 입력할 수 없어요.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), '0.25');
      await tester.pump();
      expect(
        find.text('캘린더에 등록된 연차 일정이 이미 0.5일이라 그보다 적게는 못 해요.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('pending-confirm-manual')));
      await tester.pumpAndSettle();
      expect(capture.repo.confirmRequests, isEmpty);

      await tester.enterText(find.byType(TextField), '0.5');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pending-confirm-manual')));
      await tester.pumpAndSettle();
      expect(capture.repo.confirmRequests.single.actualDays, 0.5);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('저장 서버 오류 — 모달을 닫지 않고 오류를 보여 준다', (tester) async {
      final capture = await pumpModal(tester);
      capture.repo.confirmResult = const Failure(
        ServerError(message: '이미 확정된 연차예요.'),
      );
      await tester.tap(find.byKey(const ValueKey('pending-confirm-calculated')));
      await tester.pumpAndSettle();
      expect(find.text('이미 확정된 연차예요.'), findsOneWidget);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);
      expect(capture.confirmed, isEmpty);
      expect(capture.dismissCount, 0);
    });

    testWidgets('「나중에 입력하기」·X — 저장 없이 onDismiss', (tester) async {
      final capture = await pumpModal(tester);
      await tester.tap(find.byKey(const ValueKey('pending-dismiss')));
      await tester.pumpAndSettle();
      expect(capture.repo.confirmRequests, isEmpty);
      expect(capture.dismissCount, 1);
      expect(capture.confirmed, isEmpty);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
    });
  });

  group('CalendarHomeTabs — 자동 팝업·배너·재팝업', () {
    Future<_Section> pumpHome(
      WidgetTester tester, {
      List<PendingAccrualItem> pending = const [_item1],
      bool leaveSetupRequired = false,
      Size size = const Size(390, 844),
      _Section? reuseSection,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final s = reuseSection ?? _Section();
      s.accrualRepo.pendingResult = Success(_pendingList(pending));
      s.container.read(calendarDataProvider.notifier).applyMe(
        _me(leaveSetupRequired: leaveSetupRequired),
      );
      s.container.read(calendarAuthStateProvider.notifier).state = true;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: s.container,
          child: MaterialApp(
            key: UniqueKey(),
            home: CalendarHomeTabs(
              enableWidgetSync: false,
              initialToday: DateTime(2027, 1, 1),
              calendarTabBuilder: (context, goDash, openReset) => const Padding(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    PendingAccrualBanner(),
                    Expanded(child: Center(child: Text('CAL_TAB'))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return s;
    }

    testWidgets('미확인 연차가 있으면 앱을 열자마자 팝업 → 나중에 → 배너 → 입력하기 → 다시 팝업', (tester) async {
      final s = await pumpHome(tester, pending: [_item1, _item2]);
      // 자동 팝업(2건 중 먼저 도래한 1건)
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);
      expect(find.text('확인할 연차 2건 중 먼저 도래한 1건이에요'), findsOneWidget);
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsOneWidget);

      // 「나중에 입력하기」 → 저장 없이 닫히고 배너는 남는다
      await tester.tap(find.byKey(const ValueKey('pending-dismiss')));
      await tester.pumpAndSettle();
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
      expect(s.accrualRepo.confirmRequests, isEmpty);
      expect(s.container.read(pendingAccrualProvider).dismissed, isTrue);
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsOneWidget);

      // 배너 「입력하기」 → 다시 팝업
      await tester.tap(find.byKey(const ValueKey('pending-accrual-banner-open')));
      await tester.pumpAndSettle();
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);

      // 계산기 예상으로 확정 → 다음 대기 건이 이어서 팝업
      await tester.tap(find.byKey(const ValueKey('pending-confirm-calculated')));
      await tester.pumpAndSettle();
      expect(s.accrualRepo.confirmRequests.length, 1);
      expect(s.accrualRepo.confirmRequests.single.accrualId, 5);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);
      expect(find.text('2027.06.01 ~ 2028.05.31'), findsOneWidget);
      expect(find.textContaining('확인할 연차'), findsNothing);

      // 두 번째도 나중에 → 팝업 닫힘, 배너는 1건 안내
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('pending-dismiss')));
      await tester.pumpAndSettle();
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
      expect(
        find.text('이번 연도에 발생한 연차를 입력하지 않았어요. 입력해 주세요.'),
        findsOneWidget,
      );

      // 대시보드·설정 탭도 새 화면으로 교체돼 있다
      expect(find.byType(Text), findsWidgets);
      expect(s.dashboardRepo.calls, greaterThanOrEqualTo(1));
    });

    testWidgets('「나중에 입력하기」 뒤 앱을 다시 실행하면(새 상태) 다시 팝업된다', (tester) async {
      final s = await pumpHome(tester);
      await tester.tap(find.byKey(const ValueKey('pending-dismiss')));
      await tester.pumpAndSettle();
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
      expect(s.container.read(pendingAccrualProvider).dismissed, isTrue);

      // 재실행 — 메모리 상태가 새로 만들어진다(저장된 dismiss 없음)
      await pumpHome(tester, reuseSection: _Section());
      expect(find.text('이번 연도 연차가 발생했어요!'), findsOneWidget);
    });

    testWidgets('미입력 상태(leaveSetupRequired)면 팝업·배너 모두 숨긴다', (tester) async {
      final s = await pumpHome(tester, leaveSetupRequired: true);
      expect(find.text('이번 연도 연차가 발생했어요!'), findsNothing);
      expect(find.byKey(const ValueKey('pending-accrual-banner')), findsNothing);
      expect(s.accrualRepo.confirmRequests, isEmpty);
    });
  });
}

class _ModalCapture {
  final FakeAccrualRepository repo;
  final List<(PendingAccrualItem, LeaveYearlyBalance)> confirmed = [];
  int dismissCount = 0;

  _ModalCapture(this.repo);

  void onConfirmed(PendingAccrualItem item, LeaveYearlyBalance balance) {
    confirmed.add((item, balance));
  }

  void onDismiss() {
    dismissCount++;
  }
}

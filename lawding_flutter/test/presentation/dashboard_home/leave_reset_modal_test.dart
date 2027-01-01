import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/presentation/providers/calendar_data_controller.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/leave_reset_modal.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';
import '../../helpers/phase4_fakes.dart';

class _Harness {
  final accrualRepo = FakeAccrualRepository();
  final calcRepo = FakeAnnualLeaveRepository();
  final userRepo = FakeUserRepository();
  final policyRepo = FakeLeavePolicyRepository();
  late final ProviderContainer container;
  int savedCount = 0;

  _Harness({int basis = 2, String hireDate = '2025-03-01', int? fiscalMonth = 1}) {
    container = ProviderContainer(
      overrides: [
        leaveAccrualRepositoryProvider.overrideWithValue(accrualRepo),
        annualLeaveRepositoryProvider.overrideWithValue(calcRepo),
        userRepositoryProvider.overrideWithValue(userRepo),
        leavePolicyRepositoryProvider.overrideWithValue(policyRepo),
      ],
    );
    final base = makeUserMe(
      leaveAccrualBasis: basis,
      hireDate: hireDate,
      fiscalYearBaseMonth: fiscalMonth,
    );
    container.read(calendarDataProvider.notifier).applyMe(base);
    container.read(calendarAuthStateProvider.notifier).state = true;
  }
}

Future<_Harness> _openModal(
  WidgetTester tester, {
  required _Harness h,
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(h.container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const ValueKey('open-reset'),
                onPressed: () => showLeaveResetModal(
                  context,
                  initialToday: DateTime(2027, 1, 1),
                  onSaved: () => h.savedCount++,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open-reset')));
  await tester.pumpAndSettle();
  return h;
}

Finder _cardField(String key, int index) => find
    .descendant(
      of: find.byKey(ValueKey('reset-card-$key')),
      matching: find.byType(TextField),
    )
    .at(index);

void _expectSharedCardChrome(String key) {
  final card = find.byKey(ValueKey('reset-card-$key'));
  expect(card, findsOneWidget);
  expect(find.descendant(of: card, matching: find.text('총 발생량')), findsOneWidget);
  expect(find.descendant(of: card, matching: find.text('사용한 양')), findsOneWidget);
  expect(find.descendant(of: card, matching: find.text('남은 양')), findsOneWidget);
  // 어느 경로에도 지급 방식 라벨(최초 입력·직접 입력·자동 부여/지급)이 없다
  for (final label in ['최초 입력', '직접 입력', '자동 부여', '자동 지급']) {
    expect(
      find.descendant(of: card, matching: find.textContaining(label)),
      findsNothing,
      reason: '카드 $key 에 "$label" 라벨이 없어야 한다',
    );
  }
}

void main() {
  tearDown(WebToast.dismissAll);

  group('LeaveResetModal — 미입력 첫 입력(2칸: 월차·연차)', () {
    _Harness setupSplitHarness({Result<LeaveAccrualList, NetworkError>? accruals}) {
      final h = _Harness(basis: 2, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult =
          accruals ??
          Success(
            makeAccrualList(accruals: [], leaveSetupRequired: true),
          );
      h.calcRepo.nextResult = makeAnnualLeave(
        leaveType: 'MONTHLY_AND_PRORATED',
        totalDays: 13.78,
        monthlyDays: 6,
        proratedDays: 7.78,
      );
      return h;
    }

    testWidgets('열 때 계산기 결과를 조용히(skipLog) 받아 2칸으로 나눈다', (tester) async {
      final h = setupSplitHarness();
      await _openModal(tester, h: h);

      expect(find.text('연차일수 재설정'), findsOneWidget);
      expect(find.text('연차일수가 아직 입력되지 않았어요'), findsOneWidget);
      expect(
        find.textContaining('이번 연차 기간의 총 발생 월차·연차와 사용한 양을 입력해 주세요'),
        findsOneWidget,
      );
      // 첫 호출은 UI 분기용 → skipLog: true
      expect(h.calcRepo.skipLogCalls, [true]);

      _expectSharedCardChrome('monthly');
      _expectSharedCardChrome('annual');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reset-card-monthly')),
          matching: find.text('월차'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reset-card-annual')),
          matching: find.text('연차'),
        ),
        findsOneWidget,
      );
      // 기간 — 월차: 입사일~1주년 전날, 연차: 회계연도 시작일~말일
      expect(find.text('2025.03.01 ~ 2026.02.28'), findsOneWidget);
      expect(find.text('2027.01.01 ~ 2027.12.31'), findsOneWidget);
      // 상단 안내 배너 + 자동 계산 버튼 + 도움말
      expect(find.byKey(const ValueKey('reset-auto-calc')), findsOneWidget);
      expect(
        find.textContaining('오늘 날짜 기준으로 계산한 값으로 채워 드려요'),
        findsOneWidget,
      );
      // 합계 미리보기는 비어 있음
      expect(find.text('총 발생 연차 합계'), findsOneWidget);
      expect(find.text('-'), findsWidgets);
      // 하단 안내
      expect(
        find.textContaining('저장하면 지금 남은 연차와 사용 기록이 새 값으로 바뀌어요'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('「계산기로 자동 계산」은 기록을 남기고(skipLog=false) 두 칸을 채운다', (tester) async {
      final h = setupSplitHarness();
      await _openModal(tester, h: h);
      await tester.tap(find.byKey(const ValueKey('reset-auto-calc')));
      await tester.pumpAndSettle();

      expect(h.calcRepo.skipLogCalls, [true, false]);
      expect(
        tester.widget<TextField>(_cardField('monthly', 0)).controller?.text,
        '6',
      );
      expect(
        tester.widget<TextField>(_cardField('annual', 0)).controller?.text,
        '7.78',
      );
      expect(find.text('13.78일'), findsOneWidget); // 총 발생 합계
      expect(find.text('0일'), findsWidgets); // 사용한 연차 합계
      expect(find.text('13.78 일', findRichText: true), findsOneWidget); // 남은 연차 합계
    });

    testWidgets('검증 문구 — 빈 값·0·사용>발생', (tester) async {
      final h = setupSplitHarness();
      await _openModal(tester, h: h);

      // 월차 총 발생 비어 있음
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('월차 총 발생 일수를 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('monthly', 0), '0');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('월차 총 발생 일수는 0일보다 크게 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('monthly', 0), '6');
      await tester.enterText(_cardField('monthly', 1), '7');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('월차는 사용한 양이 총 발생보다 많을 수 없어요.'), findsOneWidget);

      await tester.enterText(_cardField('monthly', 1), '2');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('연차 총 발생 일수를 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('annual', 0), '0');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('연차 총 발생 일수는 0일보다 크게 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('annual', 0), '7.78');
      await tester.enterText(_cardField('annual', 1), '8');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('연차는 사용한 양이 총 발생보다 많을 수 없어요.'), findsOneWidget);
      expect(h.accrualRepo.resetRequests, isEmpty);
    });

    testWidgets('확인 모달 — 왼쪽 아니오·오른쪽 네, 아니오는 저장하지 않고 네는 저장', (tester) async {
      final h = setupSplitHarness();
      await _openModal(tester, h: h);

      // 자동 계산으로 채운 뒤 월차 사용 2일로 수정
      await tester.tap(find.byKey(const ValueKey('reset-auto-calc')));
      await tester.pumpAndSettle();
      await tester.enterText(_cardField('monthly', 1), '2');
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();

      expect(find.text('연차일수를 다시 설정할까요?'), findsOneWidget);
      expect(
        find.textContaining('월차·연차로 입력한 총 발생량·사용한 양으로 지금 잔액과 기존 입력이 새 값으로 바뀌어요.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('월차 6일(사용 2일) · 연차 7.78일(사용 0일)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('총 발생 13.78일 · 사용 2일 → 남은 연차 11.78일'),
        findsOneWidget,
      );
      final cancelCenter = tester.getCenter(find.text('아니오'));
      final confirmCenter = tester.getCenter(find.text('네'));
      expect(cancelCenter.dx < confirmCenter.dx, isTrue, reason: '아니오가 왼쪽');

      // 아니오 → 저장 없음, 모달 유지
      await tester.tap(find.text('아니오'));
      await tester.pumpAndSettle();
      expect(h.accrualRepo.resetRequests, isEmpty);
      expect(h.savedCount, 0);
      expect(find.text('연차일수 재설정'), findsOneWidget);

      // 다시 저장 → 네
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();

      expect(h.accrualRepo.resetRequests.length, 1);
      final req = h.accrualRepo.resetRequests.single;
      expect(req.accruals, isNull);
      expect(req.totalLeave, isNull);
      final initial = req.initialAccruals!;
      expect(initial.length, 2);
      expect(initial[0].leaveType, LeaveType.monthly);
      expect(initial[0].totalLeave, 6);
      expect(initial[0].usedLeave, 2);
      expect(initial[1].leaveType, LeaveType.annual);
      expect(initial[1].totalLeave, 7.78);
      expect(initial[1].usedLeave, 0);

      expect(find.text('연차일수를 다시 설정했어요. 남은 연차 12일'), findsOneWidget);
      expect(h.savedCount, 1);
      expect(find.text('연차일수 재설정'), findsNothing);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });
  });

  group('LeaveResetModal — 발생분별 조정(대시보드 재설정 경로)', () {
    _Harness detailHarness() {
      final h = _Harness(basis: 2, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(
          leaveSetupRequired: false,
          accruals: [
            makeAccrual(
              id: 11,
              type: LeaveType.monthly,
              start: '2026-03-01',
              end: '2027-02-28',
              total: 6 * 480,
              used: 1 * 480,
            ),
            makeAccrual(
              id: 12,
              type: LeaveType.annual,
              start: '2027-01-01',
              end: '2027-12-31',
              total: 15 * 480,
              used: 3 * 480,
              deducted: 240,
            ),
          ],
        ),
      );
      h.calcRepo.nextResult = makeAnnualLeave(
        leaveType: 'MONTHLY_AND_PRORATED',
        totalDays: 13.78,
        monthlyDays: 6,
        proratedDays: 7.78,
      );
      return h;
    }

    testWidgets('발생분 카드 — 두 경로와 같은 카드 구조·라벨, 지급 라벨 없음', (tester) async {
      final h = detailHarness();
      await _openModal(tester, h: h);

      _expectSharedCardChrome('11');
      _expectSharedCardChrome('12');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reset-card-11')),
          matching: find.text('월차'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reset-card-12')),
          matching: find.text('연차'),
        ),
        findsOneWidget,
      );
      expect(find.text('2026.03.01 ~ 2027.02.28'), findsOneWidget);
      expect(find.text('2027.01.01 ~ 2027.12.31'), findsOneWidget);
      // 캘린더 차감 포함 안내
      expect(find.text('캘린더 일정 0.5일 포함'), findsOneWidget);
      // 입력값은 저장된 발생분에서 채워진다
      expect(
        tester.widget<TextField>(_cardField('11', 0)).controller?.text,
        '6',
      );
      expect(
        tester.widget<TextField>(_cardField('11', 1)).controller?.text,
        '1',
      );
      expect(
        tester.widget<TextField>(_cardField('12', 0)).controller?.text,
        '15',
      );
      expect(
        tester.widget<TextField>(_cardField('12', 1)).controller?.text,
        '3',
      );
      // 미입력 안내·자동 계산 버튼 없음
      expect(find.byKey(const ValueKey('reset-setup-banner')), findsNothing);
      expect(find.byKey(const ValueKey('reset-auto-calc')), findsNothing);
      expect(h.calcRepo.skipLogCalls, isEmpty);
      // 합계 미리보기
      expect(find.text('21일'), findsOneWidget);
      expect(find.text('4일'), findsOneWidget);
      expect(find.text('17 일', findRichText: true), findsOneWidget);
      // 저장된 발생분 캐시를 그대로 쓴다(재조회 없음)
      expect(h.accrualRepo.accrualCalls.length, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('검증 — 차감된 일정보다 적게 사용, 총 발생 < 사용', (tester) async {
      final h = detailHarness();
      await _openModal(tester, h: h);

      await tester.enterText(_cardField('12', 1), '0.25');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(
        find.text('캘린더에 등록된 연차 일정이 이미 0.5일이라 그보다 적게는 못 해요.'),
        findsOneWidget,
      );
      expect(find.text('연차일수를 다시 설정할까요?'), findsNothing);

      await tester.enterText(_cardField('12', 1), '20');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('총 발생량은 사용한 양보다 적을 수 없어요.'), findsOneWidget);

      // 빈 값
      await tester.enterText(_cardField('12', 1), '');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('발생분의 총 발생량과 사용한 양을 모두 입력해 주세요.'), findsOneWidget);
      expect(h.accrualRepo.resetRequests, isEmpty);
    });

    testWidgets('저장 — accruals[] 로 보내고 토스트·onSaved', (tester) async {
      final h = detailHarness();
      await _openModal(tester, h: h);
      await tester.enterText(_cardField('12', 1), '5');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('발생분별로 입력한 총 발생량·사용한 양으로 지금 잔액과 기존 입력이 새 값으로 바뀌어요.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('총 발생 21일 · 사용 6일 → 남은 연차 15일'),
        findsOneWidget,
      );
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();
      final req = h.accrualRepo.resetRequests.single;
      expect(req.totalLeave, isNull);
      expect(req.initialAccruals, isNull);
      expect(req.accruals!.length, 2);
      expect(req.accruals![0].accrualId, 11);
      expect(req.accruals![0].totalLeave, 6);
      expect(req.accruals![0].usedLeave, 1);
      expect(req.accruals![1].accrualId, 12);
      expect(req.accruals![1].totalLeave, 15);
      expect(req.accruals![1].usedLeave, 5);
      expect(h.savedCount, 1);
      expect(find.text('연차일수를 다시 설정했어요. 남은 연차 12일'), findsOneWidget);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('저장 실패 — 확인 모달을 닫고 오류를 모달 안에 보여 준다', (tester) async {
      final h = detailHarness();
      h.accrualRepo.resetResult = const Failure(
        ServerError(message: '연차 잔액을 재설정할 수 없어요.'),
      );
      await _openModal(tester, h: h);
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();
      expect(find.text('연차 잔액을 재설정할 수 없어요.'), findsOneWidget);
      expect(find.text('연차일수 재설정'), findsOneWidget);
      expect(h.savedCount, 0);
    });
  });

  group('LeaveResetModal — 미입력 1칸(연차/월차) 경로', () {
    testWidgets('연차 — 1칸 카드·문구·확인 메시지·total 요청', (tester) async {
      final h = _Harness(basis: 1, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(accruals: [], leaveSetupRequired: true),
      );
      h.calcRepo.nextResult = makeAnnualLeave(
        leaveType: 'ANNUAL',
        totalDays: 15,
      );
      await _openModal(tester, h: h);

      expect(
        find.textContaining('이번 연차 기간의 총 발생 연차와 사용한 연차를 입력해 주세요'),
        findsOneWidget,
      );
      _expectSharedCardChrome('annual');
      expect(find.byKey(const ValueKey('reset-card-monthly')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('reset-card-annual')),
          matching: find.text('연차'),
        ),
        findsOneWidget,
      );
      // 입사일 기준 기간
      expect(find.text('2026.03.01 ~ 2027.02.28'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('총 발생 연차를 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('annual', 0), '0');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('총 발생 연차는 0일보다 크게 입력해 주세요.'), findsOneWidget);

      await tester.enterText(_cardField('annual', 0), '15');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('총 연차·사용한 연차를 다시 입력하면 지금 잔액과 기존 입력이 새 값으로 바뀌어요.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('총 발생 15일 · 사용 0일 → 남은 연차 15일'),
        findsOneWidget,
      );
      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();
      final req = h.accrualRepo.resetRequests.single;
      expect(req.totalLeave, 15);
      expect(req.usedLeave, 0);
      expect(req.accruals, isNull);
      expect(req.initialAccruals, isNull);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('월차 — 1칸 카드 라벨·문구가 "월차"', (tester) async {
      final h = _Harness(basis: 1, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(accruals: [], leaveSetupRequired: true),
      );
      h.calcRepo.nextResult = makeAnnualLeave(
        leaveType: 'MONTHLY',
        totalDays: 11,
      );
      await _openModal(tester, h: h);
      _expectSharedCardChrome('monthly');
      expect(find.byKey(const ValueKey('reset-card-annual')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('reset-save')));
      await tester.pumpAndSettle();
      expect(find.text('총 발생 월차를 입력해 주세요.'), findsOneWidget);
    });

    testWidgets('계산기 결과를 못 받으면 안내 문구와 함께 연차 1칸으로 열린다', (tester) async {
      final h = _Harness(basis: 1, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(accruals: [], leaveSetupRequired: true),
      );
      h.calcRepo.nextError = const ServerError(message: '계산기 서버 오류');
      await _openModal(tester, h: h);
      expect(
        find.text('계산기 결과를 불러오지 못했어요. 총 연차로 직접 입력해 주세요.'),
        findsOneWidget,
      );
      _expectSharedCardChrome('annual');
      // 자동 계산 버튼을 다시 눌러도 실패 → 서버 메시지
      await tester.tap(find.byKey(const ValueKey('reset-auto-calc')));
      await tester.pumpAndSettle();
      expect(find.text('계산기 서버 오류'), findsOneWidget);
      expect(h.calcRepo.skipLogCalls, [true, false]);
    });

    testWidgets('발생 내역 조회 실패 → 오류 배너 + 다시 시도', (tester) async {
      final h = _Harness(basis: 1, hireDate: '2025-03-01');
      h.accrualRepo.accrualsResult = const Failure(
        ServerError(message: '발생 내역을 불러오지 못했어요.'),
      );
      h.calcRepo.nextResult = makeAnnualLeave(totalDays: 15);
      await _openModal(tester, h: h);
      expect(find.text('발생 내역을 불러오지 못했어요.'), findsOneWidget);

      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(
          leaveSetupRequired: false,
          accruals: [
            makeAccrual(id: 21, total: 15 * 480, used: 0),
          ],
        ),
      );
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      _expectSharedCardChrome('21');
    });
  });
}

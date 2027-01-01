import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/annual_leave.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/non_working_period.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/entities/user_profile.dart';
import 'package:lawding_flutter/domain/repositories/annual_leave_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_policy_repository.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/onboarding/onboarding_wizard.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

class _CapturingPolicyRepository implements LeavePolicyRepository {
  LeavePolicyRequest? submitted;
  bool shouldFail = false;

  @override
  Future<Result<LeavePolicy, NetworkError>> fetch() async =>
      const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request) async {
    if (shouldFail) {
      return const Failure(ServerError(message: '저장 서버 오류', statusCode: 400));
    }
    submitted = request;
    return const Success(null);
  }

  @override
  Future<Result<void, NetworkError>> delete() async => const Success(null);

  @override
  Future<Result<void, NetworkError>> update(
    LeavePolicyRequest request, {
    String? reauthToken,
  }) async => const Success(null);

  @override
  Future<Result<void, NetworkError>> updateMonthlyExpiry({
    required bool useFiscalYearExpiry,
  }) async => const Success(null);
}

class _FakeAnnualLeaveRepository implements AnnualLeaveRepository {
  AnnualLeave? result;
  NetworkError? error;
  int callCount = 0;
  bool? lastSkipLog;
  CalculationType? lastCalculationType;
  String? lastFiscalYear;
  DateTime? lastHireDate;
  DateTime? lastReferenceDate;

  @override
  Future<Result<AnnualLeave, NetworkError>> calculateAnnualLeave({
    required CalculationType calculationType,
    required DateTime hireDate,
    required DateTime referenceDate,
    String? fiscalYear,
    required List<NonWorkingPeriod> nonWorkingPeriods,
    required List<DateTime> companyHolidays,
    bool skipLog = false,
  }) async {
    callCount++;
    lastSkipLog = skipLog;
    lastCalculationType = calculationType;
    lastFiscalYear = fiscalYear;
    lastHireDate = hireDate;
    lastReferenceDate = referenceDate;
    if (error != null) return Failure(error!);
    return Success(result!);
  }
}

AnnualLeave _annualResult(double days) {
  return AnnualLeave(
    calculationId: 'calc-annual',
    calculationType: 'STANDARD',
    hireDate: DateTime(2025, 3, 2),
    referenceDate: DateTime(2027, 1, 1),
    leaveType: 'ANNUAL',
    serviceYears: 1,
    totalDays: days,
    explanations: const [],
  );
}

AnnualLeave _splitResult({double monthly = 6, double annual = 7.78}) {
  return AnnualLeave(
    calculationId: 'calc-split',
    calculationType: 'PRORATED',
    fiscalYear: '01-01',
    hireDate: DateTime(2026, 1, 2),
    referenceDate: DateTime(2027, 1, 1),
    leaveType: 'MONTHLY_AND_PRORATED',
    serviceYears: 0,
    totalDays: monthly + annual,
    explanations: const [],
    monthlyDetail: LeaveDetailEntity(
      accrualPeriod: const PeriodEntity(
        startDate: '2026-01-02',
        endDate: '2027-01-01',
      ),
      availablePeriod: const PeriodEntity(
        startDate: '2026-01-02',
        endDate: '2027-01-01',
      ),
      totalLeaveDays: monthly,
    ),
    proratedDetail: LeaveDetailEntity(
      accrualPeriod: const PeriodEntity(
        startDate: '2026-01-01',
        endDate: '2026-12-31',
      ),
      availablePeriod: const PeriodEntity(
        startDate: '2027-01-01',
        endDate: '2027-12-31',
      ),
      totalLeaveDays: annual,
    ),
  );
}

UserMe _userMe() {
  return const UserMe(
    user: UserProfile(
      id: 1,
      username: 'jaeyun',
      email: 'e@test.com',
      provider: 'kakao',
      nickname: '재윤',
      onboardingCompleted: false,
      deleted: false,
    ),
    leavePolicy: null,
    leaveBalance: null,
  );
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _textFieldOf(WidgetTester tester, String key) {
  final byKey = find.byKey(ValueKey(key));
  final widget = tester.widget(byKey);
  if (widget is TextField) return byKey;
  return find.descendant(of: byKey, matching: find.byType(TextField));
}

Future<void> _enterIn(WidgetTester tester, String key, String text) async {
  final wrapper = find.byKey(ValueKey(key));
  await tester.ensureVisible(wrapper);
  await tester.pump();
  final field = _textFieldOf(tester, key);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, String key) {
  final field = tester.widget<TextField>(_textFieldOf(tester, key));
  return field.controller?.text ?? '';
}

void main() {
  tearDown(WebToast.dismissAll);

  Future<(int Function(), _CapturingPolicyRepository, _FakeAnnualLeaveRepository)>
      pumpWizard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakePolicy = _CapturingPolicyRepository();
    final fakeCalc = _FakeAnnualLeaveRepository();
    final container = ProviderContainer(
      overrides: [
        leavePolicyRepositoryProvider.overrideWithValue(fakePolicy),
        annualLeaveRepositoryProvider.overrideWithValue(fakeCalc),
      ],
    );
    addTearDown(container.dispose);

    var completed = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OnboardingWizard(
            onCompleted: () => completed++,
            userMe: _userMe(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (() => completed, fakePolicy, fakeCalc);
  }

  testWidgets(
    '2칸 분리(월차·연차) — MONTHLY_AND_PRORATED 계산 → 월차 6·연차 7.78 자동 채움 → initialAccruals 로 저장',
    (tester) async {
      final (completed, fakePolicy, fakeCalc) = await pumpWizard(tester);
      fakeCalc.result = _splitResult(monthly: 6, annual: 7.78);

      // 1단계 약관
      expect(find.text('약관에 동의해 주십시오'), findsOneWidget);
      expect(find.text('STEP 1'), findsOneWidget);
      expect(find.text('1/7'), findsOneWidget);

      // 셋 다 동의하지 않으면 「다음」이 비활성이라 눌러도 넘어가지 않는다
      await _tapKey(tester, 'ob-next');
      expect(find.text('약관에 동의해 주십시오'), findsOneWidget);
      expect(find.text('닉네임과 입사일을 알려주세요'), findsNothing);

      // 「내용」 아코디언을 펼쳐도 체크는 그대로
      await _tapKey(tester, 'terms-toggle-service');
      expect(find.byKey(const ValueKey('terms-panel-service')), findsOneWidget);
      expect(find.textContaining('LawDing은 사용자가 입력한 입사일'), findsOneWidget);
      expect(find.text('시행일 2026.12.30'), findsOneWidget);
      expect(find.text('세 약관에 모두 동의하셔야 「다음」을 누를 수 있습니다.'), findsOneWidget);

      // ? 도움말 모달
      await tester.tap(find.byIcon(Icons.help_outline_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('약관 동의 도움말'), findsOneWidget);
      await tester.tap(find.text('확인했어요'));
      await tester.pumpAndSettle();
      expect(find.text('약관 동의 도움말'), findsNothing);

      // 전체 동의 → 다음
      await _tapKey(tester, 'terms-all');
      await _tapKey(tester, 'ob-next');
      expect(find.text('닉네임과 입사일을 알려주세요'), findsOneWidget);
      expect(find.text('2/7'), findsOneWidget);
      expect(_fieldText(tester, 'ob-nickname'), '재윤');

      // 입사일 8자리 직접 입력 → 미리보기
      await _enterIn(tester, 'ob-hire-date-field', '20260102');
      expect(find.text('2026년 1월 2일 (금)'), findsOneWidget);
      await _tapKey(tester, 'ob-next');
      expect(find.text('연차 산정 기준을 골라 주세요'), findsOneWidget);

      // 회계연도 기준 선택 → 시작월 패널
      await _tapKey(tester, 'ob-basis-2');
      expect(find.text('회계연도 시작월'), findsOneWidget);
      expect(find.text('매년 1월 1일에 연차 발생'), findsOneWidget);
      await _tapKey(tester, 'ob-fiscal-1');
      await _tapKey(tester, 'ob-next');

      // 4단계 근무 패턴
      expect(find.text('근무일과 연차 사용 단위를 알려주세요'), findsOneWidget);
      expect(find.text('주 5일 · 하루 8시간'), findsOneWidget);
      await _tapKey(tester, 'ob-next');

      // 5단계 상시 근로자 수
      expect(find.text('상시 근로자 수를 알려주세요'), findsOneWidget);
      await _tapKey(tester, 'ob-next');
      expect(find.text('상시 근로자 수는 1명 이상의 숫자로 입력해 주세요.'), findsOneWidget);
      await _tapKey(tester, 'ob-company-chip-30');
      await _tapKey(tester, 'ob-next');

      // 6단계 총 연차 — 자동 계산(skipLog: true) → 월차/연차 2칸
      expect(find.text('총 연차를 확인해 주세요'), findsOneWidget);
      expect(fakeCalc.callCount, 1);
      expect(fakeCalc.lastSkipLog, isTrue);
      expect(fakeCalc.lastCalculationType, CalculationType.proRated);
      expect(fakeCalc.lastFiscalYear, '01-01');
      expect(find.text('월차와 연차를 나눠 입력해 주세요'), findsOneWidget);
      expect(_fieldText(tester, 'ob-monthly-total'), '6');
      expect(_fieldText(tester, 'ob-annual-total'), '7.78');
      expect(find.textContaining('회계연도 1월 시작 기준'), findsOneWidget);
      // 2칸 모드에서는 수동 1칸 입력 버튼이 없다
      expect(find.byKey(const ValueKey('ob-total-manual')), findsNothing);

      await _tapKey(tester, 'ob-next');

      // 7단계 사용한 연차 — 월차/연차 각각 입력
      expect(find.text('사용한 연차를 입력해 주세요'), findsOneWidget);
      expect(find.text('사용한 월차·연차 (일)'), findsOneWidget);
      expect(find.text('총 발생 월차 6일'), findsOneWidget);
      expect(find.text('총 발생 연차 7.78일'), findsOneWidget);
      await _enterIn(tester, 'ob-monthly-used', '2');
      await _enterIn(tester, 'ob-annual-used', '0.5');
      expect(find.text('11.28'), findsOneWidget); // 남은 연차 13.78 − 2.5
      expect(find.text('총 6일 · 사용 2일'), findsOneWidget);
      expect(find.text('총 7.78일 · 사용 0.5일'), findsOneWidget);

      // 저장
      await _tapKey(tester, 'ob-submit');
      expect(completed(), 1);
      expect(find.text('환영해요! 연차 캘린더가 준비됐어요.'), findsOneWidget);
      WebToast.dismissAll();
      await tester.pump();

      final req = fakePolicy.submitted;
      expect(req, isNotNull);
      expect(req!.totalLeave, isNull);
      expect(req.usedLeave, isNull);
      expect(req.leaveAccrualBasis, 2);
      expect(req.fiscalYearBaseMonth, 1);
      expect(req.hireDate, '2026-01-02');
      expect(req.companySize, 30);
      expect(req.nickname, '재윤');
      expect(req.leaveUsageType.apiValue, 'HOURLY');
      expect(req.acceptedTerms, isTrue);
      expect(
        req.acceptedAt,
        matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$')),
      );
      expect(req.workPattern.keys.toSet(), {
        'MONDAY',
        'TUESDAY',
        'WEDNESDAY',
        'THURSDAY',
        'FRIDAY',
      });
      expect(req.workPattern['MONDAY']!.start, '09:00:00');
      expect(req.workPattern['MONDAY']!.end, '18:00:00');
      expect(req.breakTimePattern!['FRIDAY']!.start, '12:00:00');
      expect(req.initialAccruals, isNotNull);
      expect(req.initialAccruals!.length, 2);
      expect(req.initialAccruals![0].leaveType, LeaveType.monthly);
      expect(req.initialAccruals![0].totalLeave, 6.0);
      expect(req.initialAccruals![0].usedLeave, 2.0);
      expect(req.initialAccruals![1].leaveType, LeaveType.annual);
      expect(req.initialAccruals![1].totalLeave, 7.78);
      expect(req.initialAccruals![1].usedLeave, 0.5);

      final json = req.toJson();
      expect(json['totalLeave'], isNull);
      expect(json['usedLeave'], isNull);
      expect(json['initialAccruals'], [
        {'leaveType': 'MONTHLY', 'totalLeave': 6.0, 'usedLeave': 2.0},
        {'leaveType': 'ANNUAL', 'totalLeave': 7.78, 'usedLeave': 0.5},
      ]);
    },
  );

  testWidgets(
    '1칸 모드 — ANNUAL 15일 원형 표시 → totalLeave·usedLeave 로 저장 (initialAccruals 없음)',
    (tester) async {
      final (completed, fakePolicy, fakeCalc) = await pumpWizard(tester);
      fakeCalc.result = _annualResult(15);

      await _tapKey(tester, 'terms-all');
      await _tapKey(tester, 'ob-next');

      await _enterIn(tester, 'ob-hire-date-field', '2025.03.02');
      expect(find.text('2025년 3월 2일 (일)'), findsOneWidget);
      await _tapKey(tester, 'ob-next');

      // 입사일 기준 기본 선택 그대로
      await _tapKey(tester, 'ob-next');

      // 4단계: 반차(0.5일) 사용 단위로 변경
      expect(find.text('근무일과 연차 사용 단위를 알려주세요'), findsOneWidget);
      await _tapKey(tester, 'usage-HALF_DAY');
      await _tapKey(tester, 'ob-next');

      await _tapKey(tester, 'ob-company-chip-5');
      await _tapKey(tester, 'ob-next');

      // 6단계: 원형 일수 표시
      expect(find.text('이번 연차발생 시기에 사용할 수 있는 총 연차'), findsOneWidget);
      expect(find.text('15'), findsOneWidget);
      expect(find.textContaining('입사일 2025-03-02 기준'), findsOneWidget);
      expect(fakeCalc.lastSkipLog, isTrue);
      expect(fakeCalc.lastCalculationType, CalculationType.standard);
      expect(fakeCalc.lastFiscalYear, isNull);
      expect(find.byKey(const ValueKey('ob-total-manual')), findsOneWidget);

      await _tapKey(tester, 'ob-next');

      // 7단계: 반차 단위 사용한 연차 입력
      expect(find.text('사용한 연차 (일)'), findsOneWidget);
      expect(find.text('반차(0.5일) 단위'), findsOneWidget);
      expect(find.text('반차 (0.5일)'), findsOneWidget); // 빠른 선택 칩
      expect(find.byKey(const ValueKey('ob-used-mode-days')), findsNothing); // HOURLY 만 토글
      await _enterIn(tester, 'ob-used-days', '2');
      expect(find.text('2일 = 16시간'), findsOneWidget); // 요약 줄

      await _tapKey(tester, 'ob-submit');
      expect(completed(), 1);
      WebToast.dismissAll();
      await tester.pump();
      final req = fakePolicy.submitted!;
      expect(req.totalLeave, 15.0);
      expect(req.usedLeave, 2.0);
      expect(req.initialAccruals, isNull);
      expect(req.leaveAccrualBasis, 1);
      expect(req.fiscalYearBaseMonth, isNull);
      expect(req.hireDate, '2025-03-02');
      expect(req.companySize, 5);
      expect(req.leaveUsageType.apiValue, 'HALF_DAY');
      final json = req.toJson();
      expect(json.containsKey('initialAccruals'), isFalse);
      expect(json.containsKey('fiscalYearBaseMonth'), isFalse);
      expect(json['totalLeave'], 15.0);
      expect(json['usedLeave'], 2.0);
    },
  );

  testWidgets('수동 입력 1칸 — 빈 값 검증·사용한 연차가 총 연차보다 많으면 저장 차단', (tester) async {
    final (completed, fakePolicy, fakeCalc) = await pumpWizard(tester);
    fakeCalc.result = _annualResult(15);

    await _tapKey(tester, 'terms-all');
    await _tapKey(tester, 'ob-next');
    await _enterIn(tester, 'ob-hire-date-field', '20250302');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-next'); // basis
    await _tapKey(tester, 'ob-next'); // work
    await _tapKey(tester, 'ob-company-chip-10');
    await _tapKey(tester, 'ob-next'); // company

    // 자동 계산 결과 15일 → 「수동으로 입력하기」 → 빈 값으로 다음 → 오류
    expect(find.text('15'), findsOneWidget);
    await _tapKey(tester, 'ob-total-manual');
    await _tapKey(tester, 'ob-next');
    expect(find.text('총 연차를 입력해 주세요.'), findsOneWidget);

    await _enterIn(tester, 'ob-total-manual-input', '1');
    await _tapKey(tester, 'ob-next');
    expect(find.text('사용한 연차 (일)'), findsOneWidget);

    await _enterIn(tester, 'ob-used-days', '2');
    expect(
      find.text('사용한 연차가 총 연차(1일)보다 많아요. 다시 확인해 주세요.'),
      findsOneWidget,
    );
    // 남은 연차는 빨간 -1일
    expect(find.text('-1'), findsOneWidget);

    await _tapKey(tester, 'ob-submit');
    expect(completed(), 0);
    expect(fakePolicy.submitted, isNull);
  });

  testWidgets('HOURLY 사용 단위 — 「시간으로 직접 입력」 토글로 시간·분과 일수 동기화', (tester) async {
    final (completed, fakePolicy, fakeCalc) = await pumpWizard(tester);
    fakeCalc.result = _annualResult(15);

    await _tapKey(tester, 'terms-all');
    await _tapKey(tester, 'ob-next');
    await _enterIn(tester, 'ob-hire-date-field', '20250302');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-next'); // basis
    await _tapKey(tester, 'ob-next'); // work (기본 HOURLY)
    await _tapKey(tester, 'ob-company-chip-5');
    await _tapKey(tester, 'ob-next');

    await _tapKey(tester, 'ob-next'); // total

    expect(find.byKey(const ValueKey('ob-used-mode-days')), findsOneWidget);
    expect(find.byKey(const ValueKey('ob-used-mode-hours')), findsOneWidget);
    // 빠른 칩(1시간·2시간·4시간·하루(8시간)) 중 2시간 선택 → 0.25일
    await _tapKey(tester, 'ob-used-quick-1');
    expect(_fieldText(tester, 'ob-used-days'), '0.25');
    expect(find.textContaining('0.25일 = 2시간'), findsWidgets);

    // 시간으로 직접 입력 토글 → 시간·분 칸에 2시간 0분이 동기화돼 있다
    await _tapKey(tester, 'ob-used-mode-hours');
    expect(_fieldText(tester, 'ob-used-hours'), '2');
    expect(_fieldText(tester, 'ob-used-minutes'), '0');
    await _enterIn(tester, 'ob-used-minutes', '30');
    // 2시간 30분 = 150분 → 150/480 = 0.3125 → 소수 3자리 내림 0.312일
    expect(find.textContaining('2시간 30분 = 약 0.312일'), findsWidgets);

    await _tapKey(tester, 'ob-submit');
    expect(completed(), 1);
    WebToast.dismissAll();
    await tester.pump();
    final req = fakePolicy.submitted!;
    expect(req.leaveUsageType.apiValue, 'HOURLY');
    expect(req.totalLeave, 15.0);
    expect(req.usedLeave, 0.312);
  });

  testWidgets('저장 실패 — 서버 메시지를 오류 배너로 보여 주고 완료되지 않는다', (tester) async {
    final (completed, fakePolicy, fakeCalc) = await pumpWizard(tester);
    fakeCalc.result = _annualResult(15);
    fakePolicy.shouldFail = true;

    await _tapKey(tester, 'terms-all');
    await _tapKey(tester, 'ob-next');
    await _enterIn(tester, 'ob-hire-date-field', '20250302');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-company-chip-5');
    await _tapKey(tester, 'ob-next');
    await _tapKey(tester, 'ob-next'); // total
    await _tapKey(tester, 'ob-submit');

    expect(completed(), 0);
    expect(find.byKey(const ValueKey('ob-save-error')), findsOneWidget);
    expect(find.text('저장 서버 오류'), findsOneWidget);
  });

  testWidgets('넓은 화면(1280) — 좌측 단계 목록·우측 도움말 패널을 함께 보여 준다', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        leavePolicyRepositoryProvider.overrideWithValue(
          _CapturingPolicyRepository(),
        ),
        annualLeaveRepositoryProvider.overrideWithValue(
          _FakeAnnualLeaveRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: OnboardingWizard(onCompleted: () {}, userMe: _userMe()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('시작하기 전에 기본 정보를 입력해 주세요'), findsOneWidget);
    expect(find.text('이 단계 도움말'), findsOneWidget);
    expect(find.text('약관 동의'), findsOneWidget); // 좌측 단계 목록
    expect(find.text('근무일·단위'), findsOneWidget);
    expect(find.text('입력한 정보는 언제든지 설정에서 바꿀 수 있어요.'), findsOneWidget);
  });
}

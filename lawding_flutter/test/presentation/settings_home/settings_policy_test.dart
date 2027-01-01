import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';
import 'package:lawding_flutter/domain/entities/user_profile.dart';
import 'package:lawding_flutter/domain/repositories/leave_policy_repository.dart';
import 'package:lawding_flutter/presentation/providers/calendar_data_controller.dart';
import 'package:lawding_flutter/presentation/providers/phase4_providers.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/calendar_home/calendar_home_tabs.dart';
import 'package:lawding_flutter/presentation/screens/settings_home/policy_change_modal.dart';
import 'package:lawding_flutter/presentation/screens/settings_home/reauth_webview_sheet.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/leave_reset_modal.dart';
import 'package:lawding_flutter/presentation/screens/settings_home/settings_view.dart';
import 'package:lawding_flutter/shared/widgets/web_confirm_dialog.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';
import '../../helpers/phase4_fakes.dart';

class _PolicyRepo implements LeavePolicyRepository {
  final List<({LeavePolicyRequest request, String? reauthToken})> updateCalls = [];
  Result<void, NetworkError> updateResult = const Success(null);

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
    updateCalls.add((request: request, reauthToken: reauthToken));
    return updateResult;
  }

  @override
  Future<Result<void, NetworkError>> updateMonthlyExpiry({
    required bool useFiscalYearExpiry,
  }) async => const Success(null);
}

String _jwt(Map<String, dynamic> payload) {
  String b64(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64(payload)}.signature';
}

String _validReauthToken({int sub = 1}) => _jwt({
  'tokenType': 'REAUTH',
  'sub': '$sub',
  'exp': DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/
      1000,
});

UserMe _me({
  String nickname = '재윤',
  LeaveUsageType usage = LeaveUsageType.hourly,
  bool leaveSetupRequired = false,
  String provider = 'kakao',
}) {
  return UserMe(
    user: UserProfile(
      id: 1,
      username: 'u',
      email: 'jaeyun@kakao.com',
      provider: provider,
      nickname: nickname,
      onboardingCompleted: true,
      deleted: false,
    ),
    leavePolicy: makePolicy(leaveUsageType: usage),
    leaveBalance: leaveSetupRequired
        ? null
        : const LeaveYearlyBalance(
            usedLeaveMinutes: 1440,
            remainingLeaveMinutes: 5760,
            totalLeaveMinutes: 7200,
            avgDailyWorkHours: 8,
          ),
    leaveSetupRequired: leaveSetupRequired,
  );
}

class _Harness {
  final userRepo = FakeUserRepository();
  final policyRepo = _PolicyRepo();
  final authSessionRepo = FakeAuthSessionRepository();
  final authRepo = FakeAuthRepository();
  final accrualRepo = FakeAccrualRepository();
  final settlementRepo = FakeLeaveSettlementRepository();
  final calcRepo = FakeAnnualLeaveRepository();
  final holidayRepo = FakeHolidayRepository();
  final eventRepo = FakeCalendarEventRepository();
  late final dashboardRepo = FakeDashboardRepository(
    const LeaveDashboard(
      remainingLeaveMinutes: 5760,
      avgDailyWorkHours: 8,
      totalLeaveMinutes: 7200,
      nextLeaveAccrualDate: '2027-01-01',
      expiringLeaveMinutes: 0,
      leavePeriodStartDate: '2027-01-01',
      leavePeriodEndDate: '2027-12-31',
      recentLeaveUsages: [],
      leaveAccrualBasis: 1,
      leaveGroups: [],
    ),
  );
  int leaveSetupNeeded = 0;
  int loggedOut = 0;
  Future<ReauthResult> Function(BuildContext, String)? launcher;
  late final ProviderContainer container;

  _Harness() {
    container = ProviderContainer(
      overrides: [
        userRepositoryProvider.overrideWithValue(userRepo),
        leavePolicyRepositoryProvider.overrideWithValue(policyRepo),
        authSessionRepositoryProvider.overrideWithValue(authSessionRepo),
        authRepositoryProvider.overrideWithValue(authRepo),
        leaveAccrualRepositoryProvider.overrideWithValue(accrualRepo),
        leaveSettlementRepositoryProvider.overrideWithValue(settlementRepo),
        holidayRepositoryProvider.overrideWithValue(holidayRepo),
        calendarEventRepositoryProvider.overrideWithValue(eventRepo),
        leaveDashboardRepositoryProvider.overrideWithValue(dashboardRepo),
        annualLeaveRepositoryProvider.overrideWithValue(calcRepo),
        baseUrlProvider.overrideWithValue('https://api.lawding.net'),
      ],
    );
    userRepo.me = Success(_me());
    container.read(calendarDataProvider.notifier).applyMe(_me());
    container.read(calendarAuthStateProvider.notifier).state = true;
  }
}

Future<_Harness> _pumpSettings(
  WidgetTester tester, {
  _Harness? existing,
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final h = existing ?? _Harness();
  addTearDown(h.container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MaterialApp(
        key: UniqueKey(),
        home: Scaffold(
          body: WebSettingsView(
            reauthLauncher: (context, url) {
              final l = h.launcher;
              if (l != null) return l(context, url);
              return Future.value(const ReauthResult.cancelled());
            },
            onLeaveSetupNeeded: () => h.leaveSetupNeeded++,
            onLoggedOut: () => h.loggedOut++,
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

Finder _inModal(Finder matching) => find.descendant(
  of: find.byType(PolicyChangeModal),
  matching: matching,
);

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });

  tearDown(WebToast.dismissAll);

  group('WebSettingsView — 설정 화면(웹 SettingsView)', () {
    testWidgets('헤더·프로필·연차 정책 6행·계정 — 재설정/월차 만료일 섹션 없음', (tester) async {
      await _pumpSettings(tester, size: const Size(1024, 1000));
      expect(find.text('설정'), findsOneWidget);
      expect(find.text('내 정보와 연차 정책'), findsOneWidget);
      expect(find.text('프로필'), findsOneWidget);
      expect(find.text('재윤'), findsWidgets);
      expect(find.text('jaeyun@kakao.com'), findsOneWidget);
      expect(find.text('카카오 계정'), findsOneWidget);
      expect(find.text('닉네임'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-nickname-input')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-nickname-save')), findsOneWidget);

      expect(find.text('연차 정책'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-policy-edit')), findsOneWidget);
      expect(find.text('수정'), findsOneWidget);
      expect(find.text('입사일'), findsOneWidget);
      expect(find.text('2024.07.15'), findsOneWidget);
      expect(find.text('연차 산정 기준'), findsOneWidget);
      expect(find.text('입사일 기준'), findsOneWidget);
      expect(find.text('근무 요일'), findsOneWidget);
      expect(find.text('월·화·수·목·금'), findsOneWidget);
      expect(find.text('하루 평균 근무시간'), findsOneWidget);
      expect(find.text('8시간'), findsOneWidget);
      expect(find.text('상시 근로자 수'), findsOneWidget);
      expect(find.text('30명'), findsOneWidget);
      expect(find.text('연차 사용 단위'), findsOneWidget);
      expect(find.text('시간 단위'), findsOneWidget);

      expect(find.text('계정'), findsOneWidget);
      expect(find.text('로그인 방식'), findsOneWidget);
      expect(find.text('카카오 계정으로 로그인되어 있어요'), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-logout')), findsOneWidget);
      expect(find.byKey(const ValueKey('settings-delete-account')), findsOneWidget);

      // 설정에는 중복 월차 만료일 토글·연차일수 재설정 섹션이 없다
      expect(find.textContaining('연차일수 재설정'), findsNothing);
      expect(find.textContaining('월차 만료일'), findsNothing);
      expect(find.textContaining('회계연도 말일'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360·390·768·1024px 가로 넘침 0', (tester) async {
      for (final width in [360.0, 390.0, 768.0, 1024.0]) {
        await _pumpSettings(tester, size: Size(width, 900));
        expect(tester.takeException(), isNull, reason: 'width=$width');
      }
    });

    testWidgets('닉네임 저장 — 성공 시 이름 갱신·토스트, 빈 값이면 오류', (tester) async {
      final h = await _pumpSettings(tester);
      final input = find.byKey(const ValueKey('settings-nickname-input'));
      await tester.enterText(input, '   ');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-nickname-save')));
      await tester.pumpAndSettle();
      expect(find.text('닉네임을 입력해 주세요.'), findsOneWidget);
      expect(h.userRepo.lastNickname, isNull);

      await tester.enterText(input, '새닉네임');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('settings-nickname-save')));
      await tester.pumpAndSettle();
      expect(h.userRepo.lastNickname, '새닉네임');
      expect(find.text('새닉네임'), findsWidgets);
      expect(find.text('닉네임을 저장했어요.'), findsOneWidget);
      await _clearToast(tester);
    });

    testWidgets('로그아웃 — 확인 모달(취소/로그아웃), 확인하면 서버 로그아웃·토큰 삭제·탭 0', (tester) async {
      final h = await _pumpSettings(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('settings-logout')));
      expect(find.text('로그아웃할까요?'), findsOneWidget);
      expect(find.text('언제든지 다시 소셜 계정으로 로그인할 수 있어요.'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(WebConfirmDialog), matching: find.text('아니오')),
        findsOneWidget,
      );
      expect(find.text('로그아웃'), findsWidgets);

      // 아니오 — 아무 일도 없다
      await tester.tap(
        find.descendant(of: find.byType(WebConfirmDialog), matching: find.text('아니오')),
      );
      await tester.pumpAndSettle();
      expect(h.authSessionRepo.logoutCalls, 0);
      expect(h.authRepo.cleared, isFalse);

      await _tapVisible(tester, find.byKey(const ValueKey('settings-logout')));
      await tester.tap(
        find.descendant(
          of: find.byType(WebConfirmDialog),
          matching: find.text('로그아웃'),
        ),
      );
      await tester.pumpAndSettle();
      expect(h.authSessionRepo.logoutCalls, 1);
      expect(h.authRepo.cleared, isTrue);
      expect(h.container.read(calendarAuthStateProvider), isFalse);
      expect(h.container.read(activeTabIndexProvider), 0);
      expect(h.container.read(leaveUsageTypeProvider), isNull);
      expect(h.loggedOut, 1);
    });

    testWidgets('계정 탈퇴(앱 고유) — 확인 모달 뒤 탈퇴 처리·로그아웃 상태', (tester) async {
      final h = await _pumpSettings(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('settings-delete-account')));
      expect(find.text('계정 탈퇴'), findsWidgets);
      expect(find.textContaining('정말 탈퇴하시겠습니까?'), findsOneWidget);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(h.authRepo.cleared, isFalse);

      await _tapVisible(tester, find.byKey(const ValueKey('settings-delete-account')));
      await tester.tap(find.text('탈퇴'));
      await tester.pumpAndSettle();
      expect(h.authRepo.cleared, isTrue);
      expect(h.container.read(calendarAuthStateProvider), isFalse);
      expect(h.loggedOut, 1);
    });
  });

  group('PolicyChangeModal — 단일 팝업 흐름', () {
    Future<_Harness> openPolicyModal(
      WidgetTester tester, {
      Size size = const Size(390, 900),
    }) async {
      final h = await _pumpSettings(tester, size: size);
      await _tapVisible(tester, find.byKey(const ValueKey('settings-policy-edit')));
      return h;
    }

    testWidgets('[수정] 클릭 즉시 단일 팝업(인라인 폼 없음) — 경고 문구·예시 그대로', (tester) async {
      await openPolicyModal(tester);
      expect(find.text('연차 정책을 변경할까요?'), findsOneWidget);
      // 이중 수정 없음 — 설정 카드에는 수정 버튼만 있고 폼은 팝업 하나뿐이다
      expect(find.text('연차 정책을 변경할까요?'), findsOneWidget);
      expect(
        _inModal(find.text('연차 정책을 바꾸면 기존 연차 내역이 모두 초기화되고, 되돌릴 수 없어요')),
        findsOneWidget,
      );
      for (final bullet in [
        '· 그동안의 연차 발생·사용 내역이 초기화돼요.',
        '· 캘린더에 등록한 연차·반차 일정도 모두 삭제되고, 복구할 수 없어요.',
        '· 일반 일정은 그대로 남아요.',
        '· 변경 후 기존 연차·연차 일정이 초기화되며, 대시보드에서 연차일수를 다시 입력해야 해요.',
      ]) {
        expect(_inModal(find.text(bullet)), findsOneWidget, reason: bullet);
      }
      expect(
        _inModal(find.textContaining('아래에서 연차 정책을 수정하고, [확인]을 누른 뒤 소셜 인증을 마치면 변경돼요.')),
        findsOneWidget,
      );
      // 수정 화면 필드
      expect(_inModal(find.text('입사일')), findsOneWidget);
      expect(_inModal(find.text('연차 산정 기준')), findsOneWidget);
      expect(_inModal(find.text('입사일 기준')), findsOneWidget);
      expect(_inModal(find.text('회계연도 기준')), findsOneWidget);
      expect(_inModal(find.text('상시 근로자 수')), findsOneWidget);
      expect(find.byKey(const ValueKey('policy-company-chip-50')), findsOneWidget);
      expect(
        _inModal(find.text('100명이 넘거나 목록에 없는 수는 위 입력칸에 직접 입력해 주세요.')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('policy-edit-cancel')), findsOneWidget);
      expect(find.byKey(const ValueKey('policy-edit-confirm')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 취소로 닫기 — 서버 호출 없음
      await tester.tap(find.byKey(const ValueKey('policy-edit-cancel')));
      await tester.pumpAndSettle();
      expect(find.text('연차 정책을 변경할까요?'), findsNothing);
    });

    testWidgets('[확인] 바뀐 항목 없음 → 안내 문구, PUT 없음', (tester) async {
      final h = await openPolicyModal(tester);
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();
      expect(
        _inModal(find.text('바뀐 항목이 없어요. 연차일수만 바꾸려면 대시보드의 「연차일수 재설정」을 이용해 주세요.')),
        findsOneWidget,
      );
      expect(h.policyRepo.updateCalls, isEmpty);
    });

    testWidgets('연차 사용 단위만 변경 → 재인증 없이 바로 저장·정책 국소 반영', (tester) async {
      final h = await openPolicyModal(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('usage-HALF_DAY')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();

      expect(h.policyRepo.updateCalls.length, 1);
      final call = h.policyRepo.updateCalls.single;
      expect(call.reauthToken, isNull);
      expect(call.request.leaveUsageType, LeaveUsageType.halfDay);
      expect(call.request.totalLeave, isNull);
      expect(call.request.usedLeave, isNull);
      expect(find.text('연차 정책을 저장했어요.'), findsOneWidget);
      expect(find.text('연차 정책을 변경할까요?'), findsNothing);
      // 설정 요약 행이 바로 갱신된다
      expect(find.text('반차 (0.5일)'), findsOneWidget);
      expect(h.leaveSetupNeeded, 0);
      expect(h.container.read(calendarDataProvider).me!.leavePolicy!.leaveUsageType,
          LeaveUsageType.halfDay);
      await _clearToast(tester);
    });

    testWidgets('계산 영향 항목 변경 → 확인 화면(변경 목록·재인증 안내), 인증 전 [변경]은 안내만', (tester) async {
      final h = await openPolicyModal(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('policy-company-chip-50')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();

      expect(_inModal(find.text('변경되는 항목')), findsOneWidget);
      expect(_inModal(find.text('상시 근로자 수')), findsOneWidget);
      expect(_inModal(find.text('30명')), findsOneWidget);
      expect(_inModal(find.text('50명')), findsOneWidget);
      expect(_inModal(find.text('현재 로그인한 카카오 계정으로 다시 인증해 주세요')), findsOneWidget);
      expect(_inModal(find.text('jaeyun@kakao.com')), findsOneWidget);
      expect(find.byKey(const ValueKey('reauth-provider-button')), findsOneWidget);
      expect(
        _inModal(find.text('연차 정책을 바꾸면 기존 연차 내역이 모두 초기화되고, 되돌릴 수 없어요')),
        findsOneWidget,
      );

      // 인증 전 [변경] → 안내만, PUT 없음
      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();
      expect(_inModal(find.text('먼저 위에서 카카오로 인증을 완료해 주세요.')), findsOneWidget);
      expect(h.policyRepo.updateCalls, isEmpty);

      // [이전] → 수정 화면 유지(칩 50 선택 유지)
      await tester.tap(find.byKey(const ValueKey('policy-confirm-back')));
      await tester.pumpAndSettle();
      expect(find.text('연차 정책을 변경할까요?'), findsOneWidget);
      expect(find.text('변경되는 항목'), findsNothing);
      expect(find.byKey(const ValueKey('policy-company-chip-50')), findsOneWidget);

      // 다시 [확인] → 확인 화면
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('변경되는 항목'), findsOneWidget);
    });

    testWidgets('소셜 재인증 성공 → 초록 인증 완료·shield 안내·남은 시간, [변경]으로 PUT(reauthToken)·토스트·콜백', (tester) async {
      final h = await openPolicyModal(tester);
      await _tapVisible(tester, find.byKey(const ValueKey('policy-company-chip-50')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();

      final token = _validReauthToken();
      final urls = <String>[];
      h.launcher = (context, url) async {
        urls.add(url);
        return ReauthResult.success(token);
      };

      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(urls.length, 1);
      expect(
        urls.single,
        contains('/v1/oauth2/authorization/kakao?client=web&reauth=1&uid=1'),
      );
      expect(find.byKey(const ValueKey('policy-reauth-verified')), findsOneWidget);
      expect(_inModal(find.text('✓')), findsOneWidget);
      expect(_inModal(find.text('인증 완료')), findsOneWidget);
      expect(
        _inModal(find.text('소셜 재인증을 마쳤어요. 변경하면 되돌릴 수 없습니다')),
        findsOneWidget,
      );
      expect(_inModal(find.text('카카오 계정으로 재인증을 마쳤어요')), findsOneWidget);
      expect(_inModal(find.textContaining('이 확인은 약 5분 안에 마쳐야 해요.')), findsOneWidget);

      // [이전] 후 다시 와도 인증 유지
      await tester.tap(find.byKey(const ValueKey('policy-confirm-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('policy-reauth-verified')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();

      expect(h.policyRepo.updateCalls.length, 1);
      final call = h.policyRepo.updateCalls.single;
      expect(call.reauthToken, token);
      expect(call.request.companySize, 50);
      expect(call.request.totalLeave, isNull);
      expect(call.request.usedLeave, isNull);
      expect(
        find.text('연차 정책을 변경했어요. 대시보드에서 연차일수를 다시 입력해 주세요.'),
        findsOneWidget,
      );
      expect(find.text('연차 정책을 변경할까요?'), findsNothing);
      expect(h.leaveSetupNeeded, 1);
      await _clearToast(tester);
    });

    testWidgets('재인증 실패 결과별 안내 — 불일치·만료·오류·취소', (tester) async {
      final h = _Harness();
      final results = <ReauthResult>[
        const ReauthResult.mismatch(),
        ReauthResult.success(
          _jwt({
            'tokenType': 'REAUTH',
            'sub': '1',
            'exp': DateTime.now()
                    .subtract(const Duration(minutes: 1))
                    .millisecondsSinceEpoch ~/
                1000,
          }),
        ),
        const ReauthResult.error(),
        const ReauthResult.cancelled(),
      ];
      var idx = 0;
      h.launcher = (context, url) async => results[idx++];
      await _pumpSettings(tester, existing: h);
      await _tapVisible(tester, find.byKey(const ValueKey('settings-policy-edit')));
      await _tapVisible(tester, find.byKey(const ValueKey('policy-company-chip-50')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();

      // 불일치
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(
        _inModal(find.text('지금 로그인한 계정과 다른 소셜 계정으로 로그인되어 재인증이 취소됐어요. 현재 로그인한 계정으로 다시 인증해 주세요.')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('policy-reauth-verified')), findsNothing);

      // 만료된 토큰
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(_inModal(find.text('재인증 유효시간이 지났어요. 다시 인증해 주세요.')), findsOneWidget);
      expect(find.byKey(const ValueKey('policy-reauth-verified')), findsNothing);

      // 오류
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(_inModal(find.text('소셜 재인증 결과를 확인하지 못했어요. 다시 시도해 주세요.')), findsOneWidget);

      // 취소
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(
        _inModal(find.text('소셜 인증을 마치지 못했어요. 위에서 다시 인증해 주세요.')),
        findsOneWidget,
      );
      expect(h.policyRepo.updateCalls, isEmpty);
    });

    testWidgets('서버 2006/2005 — 재인증 만료·필요 안내, 토큰 폐기', (tester) async {
      final h = _Harness();
      final token = _validReauthToken();
      h.launcher = (context, url) async => ReauthResult.success(token);
      await _pumpSettings(tester, existing: h);
      await _tapVisible(tester, find.byKey(const ValueKey('settings-policy-edit')));
      await _tapVisible(tester, find.byKey(const ValueKey('policy-company-chip-50')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();

      // 2006
      h.policyRepo.updateResult = const Failure(
        ServerError(code: 2006, message: '재인증 만료'),
      );
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();
      expect(
        _inModal(find.text('재인증이 만료되었거나 이미 사용됐어요. 다시 인증해 주세요.')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('policy-reauth-verified')), findsNothing);
      expect(find.text('연차 정책을 변경할까요?'), findsOneWidget);

      // 2005
      h.policyRepo.updateResult = const Failure(
        ServerError(code: 2005, message: '재인증 필요'),
      );
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();
      expect(_inModal(find.text('연차 정책을 바꾸려면 소셜 재인증이 필요해요.')), findsOneWidget);

      // 기타 오류 — 서버 메시지
      h.policyRepo.updateResult = const Failure(
        ServerError(message: '정책 저장 중 오류가 발생했어요.'),
      );
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();
      expect(_inModal(find.text('정책 저장 중 오류가 발생했어요.')), findsOneWidget);
      expect(h.leaveSetupNeeded, 0);
    });
  });

  group('CalendarHomeTabs — 정책 변경 저장 뒤 대시보드 탭 이동 + 재설정 모달 자동 오픈', () {
    testWidgets('설정에서 정책 변경 → 대시보드 탭 + LeaveResetModal 자동 팝업', (tester) async {
      tester.view.physicalSize = const Size(1024, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final h = _Harness();
      addTearDown(h.container.dispose);
      final token = _validReauthToken();
      final urls = <String>[];
      h.launcher = (context, url) async {
        urls.add(url);
        return ReauthResult.success(token);
      };
      // 정책 변경 뒤 서버는 미입력 상태(leaveSetupRequired)를 준다
      h.policyRepo.updateResult = const Success(null);
      h.accrualRepo.accrualsResult = Success(
        makeAccrualList(accruals: [], leaveSetupRequired: true),
      );
      h.container.read(activeTabIndexProvider.notifier).state = 2; // 설정 탭에서 시작

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: MaterialApp(
            home: CalendarHomeTabs(
              enableWidgetSync: false,
              initialToday: DateTime(2027, 1, 1),
              reauthLauncher: h.launcher,
              calendarTabBuilder: (context, goDash, openReset) =>
                  const Center(child: Text('CAL_TAB')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 설정 탭이 보인다
      expect(find.text('내 정보와 연차 정책'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const ValueKey('settings-policy-edit')));
      await _tapVisible(tester, find.byKey(const ValueKey('policy-company-chip-50')));
      await tester.tap(find.byKey(const ValueKey('policy-edit-confirm')));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byKey(const ValueKey('reauth-provider-button')));
      expect(urls, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('policy-confirm-change')));
      await tester.pumpAndSettle();

      // 대시보드 탭으로 이동 + 연차일수 재설정 모달이 자동으로 열린다
      expect(h.container.read(activeTabIndexProvider), 1);
      expect(find.byType(LeaveResetModal), findsOneWidget);
      expect(find.text('연차일수 재설정'), findsWidgets);
      expect(
        find.text('계산기 결과를 불러오지 못했어요. 총 연차로 직접 입력해 주세요.'),
        findsOneWidget,
      );
      expect(find.text('연차일수가 아직 입력되지 않았어요'), findsOneWidget);
      WebToast.dismissAll();
      await tester.pump(const Duration(milliseconds: 400));
    });
  });
}

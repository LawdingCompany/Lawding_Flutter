import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/core/result.dart';
import '../../../domain/entities/user_me.dart';
import '../../../infrastructure/services/analytics_service.dart';
import '../../../infrastructure/services/app_version_service.dart';
import '../../../infrastructure/services/crashlytics_service.dart';
import '../../core/design_system.dart';
import '../../providers/providers.dart';
import '../../providers/calendar_data_controller.dart';
import '../../widgets/force_update_dialog.dart';
import '../../widgets/leave_usage_type_prompt.dart';
import '../auth/login_screen.dart';
import '../calendar/calendar_tutorial_screen.dart';
import '../calendar_home/calendar_view.dart';
import '../calculator/calculator_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../onboarding/onboarding_wizard.dart';
import '../setting/setting_screen.dart';
import '../shell/web_calendar_shell.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  final _analytics = AnalyticsService();
  final _crashlytics = CrashlyticsService();
  final _appVersionService = AppVersionService();
  final _startTime = DateTime.now();
  final _calendarScreenKey = GlobalKey<_CalendarTabScreenState>();

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  /// 앱 버전 체크
  Future<void> _checkAppVersion() async {
    try {
      final versionRepository = ref.read(appVersionRepositoryProvider);
      final currentVersion = await _appVersionService.getCurrentVersion();
      final platform = _appVersionService.getPlatform();

      final result = await versionRepository.checkVersion(
        platform: platform,
        currentVersion: currentVersion,
      );

      switch (result) {
        case Success(:final value):
          if (value.forceUpdate && mounted) {
            await ForceUpdateDialog.show(
              context,
              updateMessage: value.updateMessage,
            );
          }
          break;
        case Failure(:final error):
          await _crashlytics.log('Version check failed: $error');
          break;
      }
    } catch (e) {
      await _crashlytics.log('Version check failed: $e');
    }
  }

  Future<void> _restoreAuthState() async {
    final hasToken = await ref.read(authRepositoryProvider).isLoggedIn();
    if (!hasToken) return;

    final result = await ref.read(getUserMeUseCaseProvider).execute();
    result.fold(
      onSuccess: (me) {
        // 캘린더 공유 캐시에 내 정보(정책·잔액·미입력 플래그)를 바로 반영한다
        ref.read(calendarDataProvider.notifier).applyMe(me);
        final policy = me.leavePolicy;
        if (policy != null) {
          ref.read(dailyWorkMinutesProvider.notifier).state =
              policy.dailyWorkMinutes;
        }
        // 웹과 동일: 온보딩 완료 && 정책 있음 → 캘린더 홈, 아니면 온보딩
        if (!me.needsOnboarding) {
          ref.read(calendarAuthStateProvider.notifier).state = true;
          unawaited(checkLeaveUsageTypeMissing(ref));
        }
      },
      onFailure: (_) {},
    );
  }

  Future<void> _initializeApp() async {
    try {
      // 저장된 토큰 확인 및 로그인 상태 복원
      await _restoreAuthState();

      // 이전 세션에서 크래시가 발생했는지 확인
      final didCrash = await _crashlytics.didCrashOnPreviousExecution();
      if (didCrash) {
        await _crashlytics.log('App crashed in previous session');
      }

      // 앱 버전 체크
      await _checkAppVersion();

      // 1.5초 대기
      await Future.delayed(const Duration(milliseconds: 1500));

      if (!mounted) return;

      // 스플래시 완료 이벤트 기록
      final duration = DateTime.now().difference(_startTime).inMilliseconds;
      await _analytics.logSplashCompleted(duration);

      if (!mounted) return;

      // 페이드 아웃과 함께 화면 전환
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              _buildMainScreen(),
          transitionDuration: const Duration(milliseconds: 800),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    } catch (e, stack) {
      // 초기화 중 에러 발생 시 기록
      await _crashlytics.recordError(
        e,
        stack,
        reason: 'Splash initialization failed',
      );
      // 에러가 발생해도 앱은 계속 진행
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => _buildMainScreen()),
        );
      }
    }
  }

  Widget _buildMainScreen() {
    return LeaveUsageTypePrompt(child: _buildMainTabs());
  }

  Widget _buildMainTabs() {
    // D1 확정: 웹과 동일한 3탭(캘린더·대시보드·설정) + 상단 피드백·사전·계산기 셸
    return WebCalendarShell(
      calendarTab: _CalendarTabScreen(key: _calendarScreenKey),
      dashboardTab: DashboardScreen(
        onAuthRequired: () =>
            _calendarScreenKey.currentState?.showTutorialIfNeeded(),
        onOpenCalculator: _openCalculator,
        onOpenCalendar: () => ref.read(activeTabIndexProvider.notifier).state =
            WebShellTab.calendar.tabIndex,
      ),
      settingsTab: const SettingScreen(),
    );
  }

  void _openCalculator() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CalculatorScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Colors.white,
      child: Center(
        child: Image.asset(
          'assets/icons/LaunchScreen.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

// 캘린더 탭 진입 시 로그인 여부를 확인하고 적절한 화면을 표시하는 래퍼
class _CalendarTabScreen extends ConsumerStatefulWidget {
  const _CalendarTabScreen({super.key});

  @override
  ConsumerState<_CalendarTabScreen> createState() => _CalendarTabScreenState();
}

class _CalendarTabScreenState extends ConsumerState<_CalendarTabScreen> {
  bool _tutorialShown = false;
  bool _isLoading = false;
  StreamSubscription<void>? _sessionExpiredSub;

  static const _tutorialKey = 'calendar_tutorial_shown';

  @override
  void initState() {
    super.initState();
    _loadTutorialShown();
    _subscribeToSessionExpired();
    // 3탭 셸에서는 캘린더가 첫 화면이다 — 웹 CalendarGate 처럼 로그인·튜토리얼·온보딩 분기를 시작한다
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showTutorialIfNeeded();
    });
  }

  void _subscribeToSessionExpired() {
    _sessionExpiredSub = ref
        .read(authRepositoryProvider)
        .onSessionExpired
        .listen((_) {
      if (!mounted) return;
      ref.read(calendarAuthStateProvider.notifier).state = false;
      _showLoginScreen();
    });
  }

  @override
  void dispose() {
    _sessionExpiredSub?.cancel();
    super.dispose();
  }

  Future<void> _loadTutorialShown() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) _tutorialShown = prefs.getBool(_tutorialKey) ?? false;
  }

  Future<void> showTutorialIfNeeded() async {
    if (!mounted) return;
    if (ref.read(calendarAuthStateProvider)) return;
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      final hasToken = await ref.read(authRepositoryProvider).isLoggedIn();
      if (!mounted) return;

      if (hasToken) {
        debugPrint('[Calendar] GET /v1/users/me 호출');
        final result = await ref.read(getUserMeUseCaseProvider).execute();
        if (!mounted) return;

        result.fold(
          onSuccess: (me) {
            // 캘린더 공유 캐시에 내 정보(정책·잔액·미입력 플래그)를 바로 반영한다
            ref.read(calendarDataProvider.notifier).applyMe(me);
            debugPrint('[Calendar] me 응답:');
            debugPrint('  id                  : ${me.user.id}');
            debugPrint('  nickname            : ${me.user.nickname}');
            debugPrint('  onboardingCompleted : ${me.user.onboardingCompleted}');
            final policy = me.leavePolicy;
            if (policy != null) {
              ref.read(dailyWorkMinutesProvider.notifier).state =
                  policy.dailyWorkMinutes;
            }
            if (!me.needsOnboarding) {
              ref.read(calendarAuthStateProvider.notifier).state = true;
              unawaited(checkLeaveUsageTypeMissing(ref));
              setState(() => _isLoading = false);
            } else {
              setState(() => _isLoading = false);
              _showOnboarding(me: me);
            }
          },
          onFailure: (error) {
            debugPrint('[Calendar] me 실패: $error');
            setState(() => _isLoading = false);
            _showLoginScreen();
          },
        );
        return;
      }

      // 비로그인: 튜토리얼(최초 1회) → 로그인 화면
      setState(() => _isLoading = false);
      if (!_tutorialShown) {
        _tutorialShown = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_tutorialKey, true);
        if (!mounted) return;
        bool proceeded = false;
        await Navigator.of(context, rootNavigator: true).push(
          PageRouteBuilder(
            opaque: true,
            pageBuilder: (context, animation, secondaryAnimation) =>
                CalendarTutorialScreen(
                  onFinished: () {
                    proceeded = true;
                    Navigator.of(context, rootNavigator: true).pop();
                  },
                ),
            transitionDuration: const Duration(milliseconds: 400),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) =>
                    FadeTransition(opacity: animation, child: child),
          ),
        );
        if (!mounted) return;
        if (proceeded) _showLoginScreen();
      } else {
        _showLoginScreen();
      }
    } catch (e) {
      debugPrint('[Calendar] showTutorialIfNeeded 에러: $e');
      if (mounted) setState(() => _isLoading = false);
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 웹 `needsOnboarding` → 온보딩 7단계 위저드 (Phase 2 — 웹 OnboardingWizard 1:1)
  void _showOnboarding({UserMe? me}) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (context, animation, secondaryAnimation) =>
            OnboardingWizard(onCompleted: _onUserInfoCompleted, userMe: me),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _showLoginScreen() {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (context, animation, secondaryAnimation) =>
            LoginScreen(onLoginSuccess: _onLoginSuccess),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Future<void> _fetchUserMe() async {
    final result = await ref.read(getUserMeUseCaseProvider).execute();
    result.fold(
      onSuccess: (me) {
        ref.read(calendarDataProvider.notifier).applyMe(me);
        final policy = me.leavePolicy;
        if (policy != null) {
          ref.read(dailyWorkMinutesProvider.notifier).state =
              policy.dailyWorkMinutes;
        }
        if (!me.needsOnboarding) {
          unawaited(checkLeaveUsageTypeMissing(ref));
        }
      },
      onFailure: (error) => debugPrint('[UserMe] 실패: $error'),
    );
  }

  Future<void> _onLoginSuccess(bool onboardingCompleted) async {
    Navigator.of(context, rootNavigator: true).pop();

    // 웹과 동일: 로그인 성공 뒤 `onboardingCompleted && policy` 면 캘린더, 없으면 온보딩
    final hasToken = await ref.read(authRepositoryProvider).isLoggedIn();
    if (!mounted) return;
    if (hasToken) {
      final result = await ref.read(getUserMeUseCaseProvider).execute();
      if (!mounted) return;
      switch (result) {
        case Success(:final value):
          ref.read(calendarDataProvider.notifier).applyMe(value);
          final policy = value.leavePolicy;
          if (policy != null) {
            ref.read(dailyWorkMinutesProvider.notifier).state =
                policy.dailyWorkMinutes;
          }
          if (value.needsOnboarding) {
            _showOnboarding(me: value);
          } else {
            unawaited(checkLeaveUsageTypeMissing(ref));
            ref.read(calendarAuthStateProvider.notifier).state = true;
          }
          return;
        case Failure():
          break;
      }
    }
    if (onboardingCompleted) {
      unawaited(_fetchUserMe());
      ref.read(calendarAuthStateProvider.notifier).state = true;
    } else {
      _showOnboarding();
    }
  }

  void _onUserInfoCompleted() {
    Navigator.of(context, rootNavigator: true).pop();
    _fetchUserMe();
    ref.read(calendarAuthStateProvider.notifier).state = true;
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = ref.watch(calendarAuthStateProvider);
    if (isLoggedIn) {
      return CalendarView(
        onGoDashboard: () =>
            ref.read(activeTabIndexProvider.notifier).state =
                WebShellTab.dashboard.tabIndex,
        // Phase 4 에서 연차일수 재설정 모달을 연결한다 — 지금은 대시보드 탭으로 이동
        onOpenLeaveReset: () =>
            ref.read(activeTabIndexProvider.notifier).state =
                WebShellTab.dashboard.tabIndex,
      );
    }
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    return _buildLoginPrompt();
  }

  Widget _buildLoginPrompt() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '로그인이 필요한 서비스입니다.',
            style: pretendard(
              weight: 600,
              size: 16,
              color: AppColors.textGray55,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: showTutorialIfNeeded,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.brandColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '로그인하기',
                style: pretendard(
                  weight: 700,
                  size: 15,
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

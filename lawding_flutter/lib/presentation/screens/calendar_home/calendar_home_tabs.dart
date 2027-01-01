import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/calendar_data_controller.dart';
import '../../providers/pending_accrual_controller.dart';
import '../../providers/providers.dart';
import '../dashboard_home/dashboard_view.dart';
import '../dashboard_home/leave_reset_modal.dart';
import '../dashboard_home/pending_accrual_modal.dart';
import '../settings_home/policy_change_modal.dart';
import '../settings_home/settings_view.dart';
import '../shell/web_calendar_shell.dart';

/// 3탭 셸(캘린더·대시보드·설정) + 웹 `CalendarHome` 이 맡는 팝업 오케스트레이션.
///
/// · 연차 도래 확인·입력 팝업: 미확인 연차(`pending-accruals`)가 있고 미입력 상태가 아니면 자동으로 띄운다.
///   「나중에 입력하기」는 이 상태 메모리에서만 닫고(저장 없음), 화면을 다시 만들면 다시 뜬다.
/// · 연차일수 재설정 모달: 대시보드 헤더·미입력 CTA·캘린더 안내·정책 변경 직후 모두 이리로 연다.
/// · 정책 변경 완료 → `leaveSetupRequired=true` → 대시보드 탭으로 이동하며 재설정 모달 자동 오픈
class CalendarHomeTabs extends ConsumerStatefulWidget {
  /// 캘린더 탭(로그인 게이트·온보딩·CalendarView)을 만든다 — 콜백(대시보드 이동·재설정 열기)을 넘겨준다
  final Widget Function(
    BuildContext context,
    VoidCallback onGoDashboard,
    VoidCallback onOpenLeaveReset,
  )
  calendarTabBuilder;

  /// 로그아웃·탈퇴 뒤 로그인 화면 띄우기(부모가 캘린더 탭 상태에 연결)
  final VoidCallback? onLoggedOut;

  /// 테스트용 재인증 실행 주입
  final ReauthLauncher? reauthLauncher;

  /// 테스트 결정성을 위한 오늘 날짜(재설정 모달)
  final DateTime? initialToday;

  /// 홈 위젯 동기화 (테스트에서는 끈다)
  final bool enableWidgetSync;

  const CalendarHomeTabs({
    super.key,
    required this.calendarTabBuilder,
    this.onLoggedOut,
    this.reauthLauncher,
    this.initialToday,
    this.enableWidgetSync = true,
  });

  @override
  ConsumerState<CalendarHomeTabs> createState() => _CalendarHomeTabsState();
}

class _CalendarHomeTabsState extends ConsumerState<CalendarHomeTabs> {
  int? _pendingUserId;
  bool _pendingShowing = false;
  bool _pendingCheckScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncPending());
  }

  Future<void> _syncPending() async {
    if (!mounted) return;
    if (!ref.read(calendarAuthStateProvider)) return;
    final me = ref.read(calendarDataProvider).me;
    if (me == null || me.needsOnboarding) return;
    final userId = me.user.id;
    if (_pendingUserId != userId) {
      ref.read(pendingAccrualProvider.notifier).reset(userId);
      _pendingUserId = userId;
    }
    await ref.read(pendingAccrualProvider.notifier).load(userId: userId);
    if (!mounted) return;
    _maybeOpenPending();
  }

  void _maybeOpenPending() {
    if (!mounted || _pendingShowing || _pendingCheckScheduled) return;
    _pendingCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingCheckScheduled = false;
      unawaited(_runPendingFlow());
    });
  }

  Future<void> _runPendingFlow() async {
    if (!mounted || _pendingShowing) return;
    _pendingShowing = true;
    try {
      while (mounted) {
        if (!ref.read(calendarAuthStateProvider)) break;
        final me = ref.read(calendarDataProvider).me;
        final p = ref.read(pendingAccrualProvider);
        if (me == null || me.needsOnboarding || me.leaveSetupRequired) break;
        if (p.count == 0 || p.dismissed) break;
        final item = p.items.first;
        await showPendingAccrualModal(
          context,
          item: item,
          pendingCount: p.count,
          avgDailyWorkHours: p.avgDailyWorkHours,
          onConfirmed: (confirmed, balance) {
            ref
                .read(pendingAccrualProvider.notifier)
                .removeConfirmed(confirmed.accrualId);
            final dataController = ref.read(calendarDataProvider.notifier);
            dataController.invalidateDashboard();
            dataController.invalidateAccruals();
            unawaited(dataController.loadMe(force: true));
          },
          onDismiss: () {
            // 저장하지 않고 메모리 상태에서만 닫는다 — 새로 실행/화면 재생성 시 다시 뜬다
            ref.read(pendingAccrualProvider.notifier).dismiss();
          },
        );
        if (!mounted) break;
        final after = ref.read(pendingAccrualProvider);
        if (after.dismissed || after.count == 0) break;
      }
    } finally {
      _pendingShowing = false;
    }
  }

  void _goDashboard() {
    ref.read(activeTabIndexProvider.notifier).state =
        WebShellTab.dashboard.tabIndex;
  }

  /// 대시보드 탭으로 이동하며 「연차일수 재설정」 모달을 연다
  Future<void> _openLeaveReset() async {
    _goDashboard();
    await showLeaveResetModal(
      context,
      initialToday: widget.initialToday,
      onSaved: _afterLeaveResetSaved,
    );
  }

  Future<void> _afterLeaveResetSaved() async {
    final dataController = ref.read(calendarDataProvider.notifier);
    dataController.invalidateDashboard();
    dataController.invalidateAccruals();
    await dataController.loadMe(force: true);
    if (!mounted) return;
    final userId = ref.read(calendarDataProvider).me?.user.id;
    if (userId == null) return;
    await ref.read(pendingAccrualProvider.notifier).load(userId: userId);
    if (!mounted) return;
    _maybeOpenPending();
  }

  /// 정책 변경 저장 성공 뒤 — 설정에서 이미 invalidateAll + loadMe(force) 를 마쳤다
  void _onLeaveSetupNeeded() {
    final userId = ref.read(calendarDataProvider).me?.user.id;
    if (userId != null) {
      unawaited(ref.read(pendingAccrualProvider.notifier).load(userId: userId));
    }
    unawaited(_openLeaveReset());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(calendarAuthStateProvider, (prev, next) {
      if (prev == next) return;
      if (next) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncPending());
      } else {
        _pendingUserId = null;
        ref.read(pendingAccrualProvider.notifier).reset();
      }
    });
    ref.listen<int?>(
      calendarDataProvider.select((s) => s.me?.user.id),
      (prev, next) {
        if (prev == next) return;
        if (next != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _syncPending());
        }
      },
    );
    ref.listen<PendingAccrualState>(pendingAccrualProvider, (prev, next) {
      if (prev == next) return;
      _maybeOpenPending();
    });

    return WebCalendarShell(
      calendarTab: widget.calendarTabBuilder(
        context,
        _goDashboard,
        () => unawaited(_openLeaveReset()),
      ),
      dashboardTab: WebDashboardView(
        onOpenLeaveReset: () => unawaited(_openLeaveReset()),
        enableWidgetSync: widget.enableWidgetSync,
      ),
      settingsTab: WebSettingsView(
        onLeaveSetupNeeded: _onLeaveSetupNeeded,
        onLoggedOut: widget.onLoggedOut,
        reauthLauncher: widget.reauthLauncher,
      ),
    );
  }
}

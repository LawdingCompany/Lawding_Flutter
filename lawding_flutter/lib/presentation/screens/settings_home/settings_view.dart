import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_policy.dart';
import '../../../domain/entities/user_me.dart';
import '../../../domain/entities/user_profile.dart';
import '../../../infrastructure/services/home_widget_dashboard_sync.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/provider_badge.dart';
import '../../../shared/widgets/web_confirm_dialog.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/calendar_data_controller.dart';
import '../../providers/pending_accrual_controller.dart';
import '../../providers/phase4_providers.dart';
import '../../providers/providers.dart';
import 'policy_change_modal.dart';

const Map<int, String> _basisLabel = {1: '입사일 기준', 2: '회계연도 기준'};

const Map<String, String> _dayLabel = {
  'MONDAY': '월',
  'TUESDAY': '화',
  'WEDNESDAY': '수',
  'THURSDAY': '목',
  'FRIDAY': '금',
  'SATURDAY': '토',
  'SUNDAY': '일',
};

/// 웹 `pages/CalendarPage/SettingsView.tsx` 1:1 이식 — 설정 탭(프로필·연차 정책·계정).
///
/// · 「연차 정책」 카드는 항상 요약(읽기) — [수정]을 누르면 인라인 폼 없이 단일 팝업(`PolicyChangeModal`)을 연다
/// · 연차일수 재설정·월차 만료일 토글은 설정에 없다(대시보드로 이동됨)
/// · 앱 고유 기능인 계정 탈퇴는 그대로 유지한다
class WebSettingsView extends ConsumerStatefulWidget {
  /// 계산에 영향 주는 정책을 바꿔 저장하면 기존 연차가 초기화되고 연차일수는 미입력 상태가 된다.
  /// 저장 직후 부모가 대시보드 탭으로 이동해 「연차일수 재설정」 모달을 바로 연다.
  final VoidCallback? onLeaveSetupNeeded;

  /// 로그아웃·탈퇴 뒤 로그인 화면으로 보내기 위한 부모 콜백
  final VoidCallback? onLoggedOut;

  /// 테스트에서 재인증 WebView 대신 가짜 실행을 주입할 수 있다
  final ReauthLauncher? reauthLauncher;

  const WebSettingsView({
    super.key,
    this.onLeaveSetupNeeded,
    this.onLoggedOut,
    this.reauthLauncher,
  });

  @override
  ConsumerState<WebSettingsView> createState() => _WebSettingsViewState();
}

class _WebSettingsViewState extends ConsumerState<WebSettingsView> {
  final TextEditingController _nicknameController = TextEditingController();
  String _lastSyncedNickname = '';
  bool _nicknameSaving = false;
  String _nicknameError = '';

  @override
  void initState() {
    super.initState();
    final me = ref.read(calendarDataProvider).me;
    if (me != null) {
      _syncNickname(me);
    }
  }

  void _syncNickname(UserMe me) {
    final next = me.user.nickname.isNotEmpty
        ? me.user.nickname
        : me.user.username;
    if (next == _lastSyncedNickname) return;
    _lastSyncedNickname = next;
    _nicknameController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _saveNickname(UserMe me) async {
    setState(() => _nicknameError = '');
    final trimmed = _nicknameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _nicknameError = '닉네임을 입력해 주세요.');
      return;
    }
    setState(() => _nicknameSaving = true);
    final result = await ref
        .read(updateProfileUseCaseProvider)
        .execute(nickname: trimmed);
    if (!mounted) return;
    setState(() => _nicknameSaving = false);
    switch (result) {
      case Success(:final value):
        final user = value ?? me.user.copyWith(nickname: trimmed);
        ref.read(calendarDataProvider.notifier).applyUser(user);
        _lastSyncedNickname = user.nickname;
        WebToast.show(context, '닉네임을 저장했어요.');
      case Failure(:final error):
        setState(() {
          _nicknameError = error is ServerError
              ? error.message
              : '닉네임을 저장하지 못했어요.';
        });
    }
  }

  void _openPolicyEdit(LeavePolicy policy, me) {
    final user = me.user;
    showPolicyChangeModal(
      context,
      policy: policy,
      user: user,
      reauthLauncher: widget.reauthLauncher,
      onUsageOnlySaved: (nextPolicy) {
        ref.read(calendarDataProvider.notifier).applyPolicy(nextPolicy);
        ref.read(dailyWorkMinutesProvider.notifier).state =
            nextPolicy.dailyWorkMinutes;
        ref.read(leaveUsageTypeProvider.notifier).state =
            nextPolicy.leaveUsageType;
      },
      onPolicyChanged: () => unawaited(_afterPolicyChanged()),
    );
  }

  Future<void> _afterPolicyChanged() async {
    final controller = ref.read(calendarDataProvider.notifier);
    controller.invalidateAll();
    await controller.loadMe(force: true);
    if (!mounted) return;
    widget.onLeaveSetupNeeded?.call();
  }

  Future<void> _clearSession() async {
    await ref.read(authRepositoryProvider).clearTokens();
    // 위젯 정리는 로그아웃 화면 전환을 막지 않게 뒤에서 처리한다(실패해도 무시)
    unawaited(HomeWidgetDashboardSync.clear());
  }

  Future<void> _doLogout() async {
    // 서버 로그아웃이 실패해도 로컬 토큰은 지운다
    try {
      await ref.read(authSessionRepositoryProvider).logout();
    } catch (_) {
      // ignore
    }
    await _clearSession();
    if (!mounted) return;
    ref.read(pendingAccrualProvider.notifier).reset();
    ref.read(calendarDataProvider.notifier).invalidateAll();
    ref.read(calendarAuthStateProvider.notifier).state = false;
    ref.read(leaveUsageTypeMissingProvider.notifier).state = false;
    ref.read(leaveUsageTypeProvider.notifier).state = null;
    ref.read(activeTabIndexProvider.notifier).state = 0;
    widget.onLoggedOut?.call();
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showWebConfirmDialog(
      context: context,
      title: '로그아웃할까요?',
      message: '언제든지 다시 소셜 계정으로 로그인할 수 있어요.',
      // 웹 ConfirmDialog 기본값과 같이 왼쪽은 「아니오」, 오른쪽은 「로그아웃」
      confirmLabel: '로그아웃',
    );
    if (confirmed != true || !mounted) return;
    await _doLogout();
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showWebConfirmDialog(
      context: context,
      title: '계정 탈퇴',
      message: '탈퇴하시면 모든 데이터가 삭제되며\n복구할 수 없습니다.\n정말 탈퇴하시겠습니까?',
      cancelLabel: '취소',
      confirmLabel: '탈퇴',
      tone: WebConfirmTone.danger,
    );
    if (confirmed != true || !mounted) return;
    final result = await ref.read(deleteAccountUseCaseProvider).execute();
    if (!mounted) return;
    switch (result) {
      case Success():
        await _clearSession();
        if (!mounted) return;
        ref.read(pendingAccrualProvider.notifier).reset();
        ref.read(calendarDataProvider.notifier).invalidateAll();
        ref.read(calendarAuthStateProvider.notifier).state = false;
        ref.read(leaveUsageTypeProvider.notifier).state = null;
        ref.read(activeTabIndexProvider.notifier).state = 0;
        widget.onLoggedOut?.call();
      case Failure():
        WebToast.show(
          context,
          '탈퇴 처리 중 오류가 발생했습니다. 다시 시도해주세요.',
          tone: WebToastTone.error,
        );
    }
  }

  String _workDaysText(LeavePolicy policy) {
    if (policy.workPattern.isEmpty) return '-';
    final keys = policy.workPattern.keys
        .map((k) => _dayLabel[k] ?? k)
        .toList();
    return keys.join('·');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(calendarDataProvider);
    final me = state.me;
    if (me != null) {
      _syncNickname(me);
    }
    final user = me?.user;
    final policy = me?.leavePolicy;
    final avgHours = me?.leaveBalance?.avgDailyWorkHours;
    final providerKey = normalizeProvider(user?.provider);
    final providerName = providerKey != null
        ? providerNames[providerKey]!
        : ((user?.provider ?? '').trim());

    return LayoutBuilder(
      builder: (context, constraints) {
        final pageWidth = constraints.maxWidth;
        final hPad = pageWidth >= 640 ? 24.0 : 16.0;
        return SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 헤더
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: WebColors.brandSoft,
                          borderRadius: BorderRadius.circular(WebRadius.pill),
                        ),
                        child: Text(
                          '설정',
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 800,
                            color: WebColors.brandDeep,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '내 정보와 연차 정책',
                        style: WebTypography.text(
                          size: pageWidth >= 640 ? 26 : 22,
                          weight: 900,
                          color: WebColors.ink,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildProfileCard(user, me),
                    const SizedBox(height: 16),
                    _buildPolicyCard(policy, avgHours),
                    const SizedBox(height: 16),
                    _buildAccountCard(user, providerKey, providerName),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileCard(UserProfile? user, UserMe? me) {
    final nickname = user?.nickname.isNotEmpty == true
        ? user!.nickname
        : (user?.username ?? '');
    final email = (user?.email ?? '').isNotEmpty
        ? user!.email
        : '이메일 없음';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _iconBox(Icons.person_rounded),
              const SizedBox(width: 8),
              Text(
                '프로필',
                style: WebTypography.text(
                  size: 14,
                  weight: 800,
                  color: WebColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const DefaultAvatar(size: 60),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      nickname.isNotEmpty ? nickname : '이름 없음',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WebTypography.text(
                        size: 15,
                        weight: 800,
                        color: WebColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email,
                      style: WebTypography.text(
                        size: 12,
                        weight: 600,
                        color: WebColors.muted,
                        height: 1.4,
                      ),
                    ),
                    if ((user?.provider ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: ProviderTag(provider: user?.provider),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '닉네임',
            style: WebTypography.text(
              size: 12.5,
              weight: 800,
              color: WebColors.inkSoft,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                    border: Border.all(color: WebColors.line),
                  ),
                  child: TextField(
                    key: const ValueKey('settings-nickname-input'),
                    controller: _nicknameController,
                    maxLength: 20,
                    style: WebTypography.text(
                      size: 14,
                      weight: 700,
                      color: WebColors.ink,
                    ),
                    cursorColor: WebColors.brandDeep,
                    decoration: const InputDecoration(
                      counterText: '',
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('settings-nickname-save'),
                  onTap: _nicknameSaving || me == null
                      ? null
                      : () => _saveNickname(me),
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: WebGradients.brand,
                      borderRadius: BorderRadius.circular(WebRadius.control),
                      boxShadow: WebShadows.cta,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_nicknameSaving)
                          const WebSpinner(
                            size: 16,
                            trackColor: Color(0x66FFFFFF),
                            arcColor: Colors.white,
                          )
                        else
                          const Icon(
                            Icons.save_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        const SizedBox(width: 6),
                        Text(
                          '저장',
                          style: WebTypography.text(
                            size: 13.5,
                            weight: 800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_nicknameError.isNotEmpty) ...[
            const SizedBox(height: 8),
            WebErrorBanner(message: _nicknameError),
          ],
        ],
      ),
    );
  }

  Widget _buildPolicyCard(LeavePolicy? policy, double? avgHours) {
    final rows = <MapEntry<String, String>>[];
    if (policy != null) {
      rows.addAll([
        MapEntry('입사일', toDotDate(policy.hireDate)),
        MapEntry(
          '연차 산정 기준',
          policy.leaveAccrualBasis == 2
              ? '${_basisLabel[2]} · ${policy.fiscalYearBaseMonth ?? 1}월 시작'
              : _basisLabel[1]!,
        ),
        MapEntry('근무 요일', _workDaysText(policy)),
        MapEntry(
          '하루 평균 근무시간',
          avgHours != null ? '${trimNumber(avgHours, 2)}시간' : '-',
        ),
        MapEntry(
          '상시 근로자 수',
          policy.companySize > 0 ? '${policy.companySize}명' : '-',
        ),
        MapEntry(
          '연차 사용 단위',
          policy.leaveUsageType != null
              ? leaveUsageTypeLabel[policy.leaveUsageType!]!
              : '시간 단위',
        ),
      ]);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _iconBox(Icons.apartment_rounded),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '연차 정책',
                  style: WebTypography.text(
                    size: 14,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
              ),
              if (policy != null)
                Semantics(
                  button: true,
                  child: InkWell(
                    key: const ValueKey('settings-policy-edit'),
                    onTap: () => _openPolicyEdit(
                      policy,
                      ref.read(calendarDataProvider).me,
                    ),
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                        border: Border.all(color: WebColors.brandLine),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: WebColors.brandDeep,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '수정',
                            style: WebTypography.text(
                              size: 12.5,
                              weight: 800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (policy == null) ...[
            const SizedBox(height: 12),
            Text(
              '등록된 연차 정책이 없어요.',
              style: WebTypography.text(
                size: 13,
                weight: 500,
                color: WebColors.muted,
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final twoColumn = constraints.maxWidth >= 520;
                if (twoColumn) {
                  final children = <Widget>[];
                  for (var i = 0; i < rows.length; i += 2) {
                    children.add(
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _PolicyRow(entry: rows[i])),
                          const SizedBox(width: 12),
                          Expanded(
                            child: i + 1 < rows.length
                                ? _PolicyRow(entry: rows[i + 1])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    );
                    if (i + 2 < rows.length) {
                      children.add(const SizedBox(height: 12));
                    }
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _PolicyRow(entry: rows[i]),
                    ],
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAccountCard(UserProfile? user, String? providerKey, String providerName) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '계정',
            style: WebTypography.text(
              size: 14,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
          if ((user?.provider ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: WebColors.field,
                borderRadius: BorderRadius.circular(WebRadius.control),
              ),
              child: Row(
                children: [
                  if (providerKey != null)
                    ProviderBadge(provider: providerKey, size: 32)
                  else
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: WebColors.brandSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        size: 16,
                        color: WebColors.brandDeep,
                      ),
                    ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '로그인 방식',
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 700,
                            color: WebColors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${providerName.isNotEmpty ? providerName : (user?.provider ?? '')} 계정으로 로그인되어 있어요',
                          style: WebTypography.text(
                            size: 13.5,
                            weight: 800,
                            color: WebColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              child: InkWell(
                key: const ValueKey('settings-logout'),
                onTap: _confirmLogout,
                borderRadius: BorderRadius.circular(WebRadius.control),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: WebColors.dangerBg,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                    border: Border.all(color: WebColors.dangerBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.logout_rounded,
                        size: 16,
                        color: WebColors.dangerText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '로그아웃',
                        style: WebTypography.text(
                          size: 14,
                          weight: 800,
                          color: WebColors.dangerText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // 앱 고유 — 계정 탈퇴(웹 설정엔 없음). 유지한다.
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              child: InkWell(
                key: const ValueKey('settings-delete-account'),
                onTap: _confirmDeleteAccount,
                borderRadius: BorderRadius.circular(WebRadius.control),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                    border: Border.all(color: WebColors.line),
                  ),
                  child: Text(
                    '계정 탈퇴',
                    style: WebTypography.text(
                      size: 13,
                      weight: 700,
                      color: WebColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconBox(IconData icon) {
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: WebColors.brandSoft,
        borderRadius: BorderRadius.circular(WebRadius.small),
      ),
      child: Icon(icon, size: 16, color: WebColors.brandDeep),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: WebColors.surface,
  borderRadius: BorderRadius.circular(WebRadius.card),
  border: Border.all(color: WebColors.line),
  boxShadow: WebShadows.card,
);

class _PolicyRow extends StatelessWidget {
  final MapEntry<String, String> entry;

  const _PolicyRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: WebColors.field,
        borderRadius: BorderRadius.circular(WebRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.key,
            style: WebTypography.text(
              size: 11.5,
              weight: 700,
              color: WebColors.muted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            entry.value,
            style: WebTypography.text(
              size: 14,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../data/reauth/reauth_token.dart';
import '../../../domain/calendar/policy_change_diff.dart';
import '../../../domain/calendar/policy_form.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_policy.dart';
import '../../../domain/entities/leave_policy_request.dart';
import '../../../domain/entities/leave_usage_type.dart';
import '../../../domain/entities/user_profile.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/provider_badge.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_modal.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/providers.dart';
import 'policy_edit_fields.dart';
import 'reauth_webview_sheet.dart';

typedef ReauthLauncher =
    Future<ReauthResult> Function(BuildContext context, String url);

class PolicyBusyFlag {
  bool value = false;
}

/// 연차 정책 변경 단일 팝업을 띄운다(웹 `PolicyChangeModal` + `SettingsView` 흐름 1:1).
///
/// · [onUsageOnlySaved] — 연차 사용 단위만 바뀐 경우(재인증 없이 바로 저장) 새 정책으로 국소 교체
/// · [onPolicyChanged] — 계산 영향 항목 변경 저장 성공(대시보드 이동·재설정 모달 자동 오픈)
Future<void> showPolicyChangeModal(
  BuildContext context, {
  required LeavePolicy policy,
  required UserProfile user,
  required ValueChanged<LeavePolicy> onUsageOnlySaved,
  required VoidCallback onPolicyChanged,
  ReauthLauncher? reauthLauncher,
}) {
  final busy = PolicyBusyFlag();
  return showWebDialogFrame<void>(
    context: context,
    barrierLabel: '연차 정책을 변경할까요?',
    canDismiss: () => !busy.value,
    panelBuilder: (dialogContext, handleClose) => PolicyChangeModal(
      policy: policy,
      user: user,
      busyFlag: busy,
      onClose: handleClose,
      onUsageOnlySaved: onUsageOnlySaved,
      onPolicyChanged: onPolicyChanged,
      reauthLauncher: reauthLauncher,
    ),
  );
}

class PolicyChangeModal extends ConsumerStatefulWidget {
  final LeavePolicy policy;
  final UserProfile user;
  final PolicyBusyFlag busyFlag;
  final VoidCallback onClose;
  final ValueChanged<LeavePolicy> onUsageOnlySaved;
  final VoidCallback onPolicyChanged;
  final ReauthLauncher? reauthLauncher;

  const PolicyChangeModal({
    super.key,
    required this.policy,
    required this.user,
    required this.busyFlag,
    required this.onClose,
    required this.onUsageOnlySaved,
    required this.onPolicyChanged,
    this.reauthLauncher,
  });

  @override
  ConsumerState<PolicyChangeModal> createState() => _PolicyChangeModalState();
}

class _PolicyChangeModalState extends ConsumerState<PolicyChangeModal> {
  late PolicyFormState _form;
  late String _companyInput;
  String _step = 'edit'; // 'edit' | 'confirm'
  List<PolicyChangeItem> _changes = const [];
  String _notice = '';
  String? _reauthToken;
  bool _saving = false;
  bool _redirecting = false;

  @override
  void initState() {
    super.initState();
    _form = policyToForm(widget.policy);
    _companyInput = widget.policy.companySize > 0
        ? '${widget.policy.companySize}'
        : '';
  }

  bool get _busy => _redirecting || _saving;

  void _syncBusy() {
    widget.busyFlag.value = _busy;
  }

  String get _providerName {
    final key = normalizeProvider(widget.user.provider);
    if (key != null) return providerNames[key]!;
    return widget.user.provider.trim();
  }

  bool get _verified => isReauthTokenValidFor(_reauthToken, widget.user.id);

  void _applyEditForm(PolicyFormState Function(PolicyFormState) updater) {
    setState(() {
      _form = updater(_form);
      _notice = '';
    });
  }

  void _onEditConfirm() {
    if (_busy) return;
    setState(() => _notice = '');
    final rawSize = _companyInput.trim();
    final sizeNum = rawSize.isEmpty ? null : int.tryParse(rawSize);
    final finalForm = sizeNum == null
        ? _form.copyWith(clearCompanySize: true)
        : _form.copyWith(companySize: sizeNum);
    final policyErr = validatePolicyForm(finalForm);
    if (policyErr != null) {
      setState(() => _notice = policyErr);
      return;
    }
    setState(() => _form = finalForm);

    final diff = diffPolicyChanges(widget.policy, finalForm, finalForm.companySize);
    if (diff.calculationAffecting) {
      setState(() {
        _changes = diff.items;
        _notice = '';
        _step = 'confirm';
      });
      return;
    }

    final usageChanged =
        (widget.policy.leaveUsageType ?? LeaveUsageType.hourly) !=
        finalForm.usageType;
    if (usageChanged) {
      _savePolicyDirect(finalForm);
      return;
    }
    setState(() {
      _notice =
          '바뀐 항목이 없어요. 연차일수만 바꾸려면 대시보드의 「연차일수 재설정」을 이용해 주세요.';
    });
  }

  LeavePolicyRequest _requestFor(PolicyFormState form) {
    return buildPolicyRequest(
      form: form,
      nickname: widget.user.nickname.isNotEmpty
          ? widget.user.nickname
          : (widget.user.username.isNotEmpty ? widget.user.username : null),
      totalLeave: null,
      usedLeave: null,
    );
  }

  /// 연차 사용 단위만 바뀐 경우 — 재인증 없이 바로 저장하고 정책만 국소 교체한다
  Future<void> _savePolicyDirect(PolicyFormState finalForm) async {
    setState(() {
      _saving = true;
      _notice = '';
      _syncBusy();
    });
    final result = await ref
        .read(leavePolicyRepositoryProvider)
        .update(_requestFor(finalForm));
    if (!mounted) return;
    setState(() {
      _saving = false;
      _syncBusy();
    });
    switch (result) {
      case Success():
        final nextPolicy = LeavePolicy(
          userId: widget.policy.userId,
          acceptedAt: widget.policy.acceptedAt,
          leaveAccrualBasis: finalForm.basis,
          hireDate: finalForm.hireDate != null
              ? _ymd(finalForm.hireDate!)
              : widget.policy.hireDate,
          fiscalYearBaseMonth: finalForm.basis == 2
              ? finalForm.fiscalMonth
              : null,
          companySize: finalForm.companySize ?? 0,
          workPattern: formToWorkPattern(finalForm.days),
          breakTimePattern: formToBreakPattern(finalForm) ?? const {},
          leaveUsageType: finalForm.usageType,
          useFiscalYearMonthlyExpiry:
              widget.policy.useFiscalYearMonthlyExpiry,
        );
        WebToast.show(context, '연차 정책을 저장했어요.');
        widget.onClose();
        widget.onUsageOnlySaved(nextPolicy);
      case Failure(:final error):
        setState(() {
          _notice = error is ServerError
              ? error.message
              : '연차 정책을 저장하지 못했어요.';
        });
    }
  }

  String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _startReauth() async {
    if (_busy) return;
    setState(() => _notice = '');
    final providerKey = normalizeProvider(widget.user.provider);
    if (providerKey == null) {
      setState(() {
        _notice = '현재 로그인한 소셜 계정을 확인할 수 없어 다시 인증할 수 없어요.';
      });
      return;
    }
    final err = validatePolicyForm(_form);
    if (err != null) {
      setState(() => _notice = err);
      return;
    }
    final baseUrl = ref.read(baseUrlProvider);
    final url =
        '$baseUrl/v1/oauth2/authorization/$providerKey?client=web&reauth=1&uid=${widget.user.id}';
    setState(() {
      _redirecting = true;
      _syncBusy();
    });
    ReauthResult result;
    try {
      final launcher = widget.reauthLauncher ?? ReauthWebViewSheet.show;
      result = await launcher(context, url);
    } catch (_) {
      result = const ReauthResult.error();
    }
    if (!mounted) return;
    setState(() {
      _redirecting = false;
      _syncBusy();
    });
    switch (result.status) {
      case ReauthStatus.success:
        final token = result.token;
        if (isReauthTokenValidFor(token, widget.user.id)) {
          setState(() {
            _reauthToken = token;
            _notice = '';
          });
        } else {
          setState(() {
            _reauthToken = null;
            _notice = '재인증 유효시간이 지났어요. 다시 인증해 주세요.';
          });
        }
      case ReauthStatus.mismatch:
        setState(() {
          _reauthToken = null;
          _notice =
              '지금 로그인한 계정과 다른 소셜 계정으로 로그인되어 재인증이 취소됐어요. 현재 로그인한 계정으로 다시 인증해 주세요.';
        });
      case ReauthStatus.error:
        setState(() {
          _reauthToken = null;
          _notice = '소셜 재인증 결과를 확인하지 못했어요. 다시 시도해 주세요.';
        });
      case ReauthStatus.cancelled:
        setState(() {
          _notice = '소셜 인증을 마치지 못했어요. 위에서 다시 인증해 주세요.';
        });
    }
  }

  Future<void> _confirmPolicyChange() async {
    if (_saving) return;
    final valid = _verified;
    if (!valid) {
      final hadToken = _reauthToken != null;
      setState(() {
        if (hadToken) _reauthToken = null;
        _notice = hadToken
            ? '재인증 유효시간이 지났어요. 위에서 다시 인증해 주세요.'
            : (_providerName.isNotEmpty
                  ? '먼저 위에서 $_providerName로 인증을 완료해 주세요.'
                  : '먼저 위에서 소셜 인증을 완료해 주세요.');
      });
      return;
    }
    final err = validatePolicyForm(_form);
    if (err != null) {
      setState(() => _notice = err);
      return;
    }
    setState(() {
      _notice = '';
      _saving = true;
      _syncBusy();
    });
    final result = await ref
        .read(leavePolicyRepositoryProvider)
        .update(_requestFor(_form), reauthToken: _reauthToken);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _syncBusy();
    });
    switch (result) {
      case Success():
        WebToast.show(context, '연차 정책을 변경했어요. 대시보드에서 연차일수를 다시 입력해 주세요.');
        widget.onClose();
        widget.onPolicyChanged();
      case Failure(:final error):
        if (error is ServerError && (error.code == 2005 || error.code == 2006)) {
          setState(() {
            _reauthToken = null;
            _notice = error.code == 2006
                ? '재인증이 만료되었거나 이미 사용됐어요. 다시 인증해 주세요.'
                : '연차 정책을 바꾸려면 소셜 재인증이 필요해요.';
          });
        } else {
          setState(() {
            _notice = error is ServerError
                ? error.message
                : '연차 정책을 변경하지 못했어요.';
          });
        }
    }
  }

  void _backToPolicyEdit() {
    if (_saving) return;
    setState(() {
      _notice = '';
      _step = 'edit';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = _step == 'edit';
    final busy = _busy;
    final verified = _verified;
    final showShield = !isEdit && verified;
    final remainingMinutes = reauthRemainingMinutes(_reauthToken);
    final providerName = _providerName;
    final accountAsk = providerName.isNotEmpty
        ? '현재 로그인한 $providerName 계정으로 다시 인증해 주세요'
        : '현재 로그인한 계정으로 다시 인증해 주세요';

    return WebModal(
      title: '연차 정책을 변경할까요?',
      maxWidth: 720,
      dismissible: !busy,
      onClose: busy ? null : widget.onClose,
      scrollResetKey: '$_step:$_notice',
      footer: isEdit
          ? Row(
              children: [
                Expanded(
                  child: _FooterWhiteButton(
                    buttonKey: const ValueKey('policy-edit-cancel'),
                    label: '취소',
                    disabled: busy,
                    onTap: widget.onClose,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FooterCtaButton(
                    buttonKey: const ValueKey('policy-edit-confirm'),
                    label: '확인',
                    disabled: busy,
                    busy: false,
                    onTap: _onEditConfirm,
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: _FooterWhiteButton(
                    buttonKey: const ValueKey('policy-confirm-back'),
                    label: '이전',
                    disabled: busy,
                    onTap: _backToPolicyEdit,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FooterDangerButton(
                    buttonKey: const ValueKey('policy-confirm-change'),
                    label: '변경',
                    busyLabel: '변경 중…',
                    verified: verified,
                    saving: _saving,
                    onTap: _confirmPolicyChange,
                  ),
                ),
              ],
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_notice.isNotEmpty) ...[
            WebErrorBanner(message: _notice),
            const SizedBox(height: 16),
          ],
          // 강한 경고(수정·인증 전) / 재인증 완료 안내(확인 화면 · 인증 후)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: showShield ? WebColors.brandSoft : WebColors.dangerBg,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(
                color: showShield
                    ? WebColors.brandLine
                    : WebColors.dangerBorder,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    showShield
                        ? Icons.verified_user_rounded
                        : Icons.warning_amber_rounded,
                    size: 20,
                    color: showShield
                        ? WebColors.brandDeep
                        : WebColors.dangerText,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        showShield
                            ? '소셜 재인증을 마쳤어요. 변경하면 되돌릴 수 없습니다'
                            : '연차 정책을 바꾸면 기존 연차 내역이 모두 초기화되고, 되돌릴 수 없어요',
                        style: WebTypography.text(
                          size: 14,
                          weight: 800,
                          color: showShield
                              ? WebColors.brandDeep
                              : WebColors.dangerText,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (showShield)
                        Text(
                          '변경하면 기존 연차 발생·사용 내역과 캘린더의 연차·반차 일정이 모두 삭제되고 복구할 수 없어요. 일반 일정은 그대로 남아요. 변경 후 대시보드에서 연차일수를 다시 입력해야 해요.',
                          style: WebTypography.text(
                            size: 12.5,
                            weight: 600,
                            color: const Color(0xFF5B6472),
                            height: 1.5,
                          ),
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final bullet in const [
                              '· 그동안의 연차 발생·사용 내역이 초기화돼요.',
                              '· 캘린더에 등록한 연차·반차 일정도 모두 삭제되고, 복구할 수 없어요.',
                              '· 일반 일정은 그대로 남아요.',
                              '· 변경 후 기존 연차·연차 일정이 초기화되며, 대시보드에서 연차일수를 다시 입력해야 해요.',
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  bullet,
                                  style: WebTypography.text(
                                    size: 12.5,
                                    weight: 600,
                                    color: const Color(0xFF5B6472),
                                    height: 1.45,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      if (isEdit) ...[
                        const SizedBox(height: 6),
                        Text(
                          '아래에서 연차 정책을 수정하고, [확인]을 누른 뒤 소셜 인증을 마치면 변경돼요. 연차일수는 변경 뒤 대시보드의 「연차일수 재설정」에서 입력해요.',
                          style: WebTypography.text(
                            size: 12,
                            weight: 600,
                            color: const Color(0xFF5B6472),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (isEdit)
            PolicyEditFields(
              form: _form,
              companyInput: _companyInput,
              onCompanyInputChange: (v) => setState(() {
                _companyInput = v;
                _notice = '';
              }),
              onChangeForm: _applyEditForm,
              today: startOfToday(),
            )
          else ...[
            if (_changes.isNotEmpty) ...[
              Text(
                '변경되는 항목',
                style: WebTypography.text(
                  size: 12,
                  weight: 800,
                  color: WebColors.inkSoft,
                ),
              ),
              const SizedBox(height: 8),
              for (final item in _changes)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: WebColors.field,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 700,
                          color: WebColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            item.before,
                            style: WebTypography.text(
                              size: 12.5,
                              weight: 800,
                              color: WebColors.mutedLight,
                            ).copyWith(
                              decoration: TextDecoration.lineThrough,
                              decorationColor: const Color(0xFFC9CFD6),
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: WebColors.muted,
                          ),
                          Text(
                            item.after,
                            style: WebTypography.text(
                              size: 12.5,
                              weight: 800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
            ],
            // 현재 로그인한 계정 안내 + 소셜 재인증(브랜드 버튼 → 인증 완료 배지)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ProviderBadge(provider: widget.user.provider, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              verified
                                  ? '${providerName.isNotEmpty ? providerName : '소셜'} 계정으로 재인증을 마쳤어요'
                                  : accountAsk,
                              style: WebTypography.text(
                                size: 12.5,
                                weight: 800,
                                color: WebColors.ink,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.user.email.isNotEmpty
                                  ? widget.user.email
                                  : '이메일 없음',
                              style: WebTypography.text(
                                size: 11.5,
                                weight: 600,
                                color: WebColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: verified
                        ? Container(
                            key: const ValueKey('policy-reauth-verified'),
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: WebColors.successBg,
                              borderRadius: BorderRadius.circular(WebRadius.small),
                              border: Border.all(
                                color: WebColors.successBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '✓',
                                  style: WebTypography.text(
                                    size: 13,
                                    weight: 800,
                                    color: WebColors.successText,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '인증 완료',
                                  style: WebTypography.text(
                                    size: 13,
                                    weight: 800,
                                    color: WebColors.successText,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ProviderBrandButton(
                            provider: widget.user.provider,
                            displayName: providerName,
                            busy: _redirecting,
                            onTap: _startReauth,
                          ),
                  ),
                ],
              ),
            ),
            if (verified && remainingMinutes != null) ...[
              const SizedBox(height: 10),
              Text(
                remainingMinutes > 0
                    ? '이 확인은 약 $remainingMinutes분 안에 마쳐야 해요.'
                    : '재인증 유효시간이 지났어요. 위에서 다시 인증해 주세요.',
                textAlign: TextAlign.center,
                style: WebTypography.text(
                  size: 11.5,
                  weight: 600,
                  color: WebColors.muted,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

DateTime startOfToday() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

class _FooterWhiteButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool disabled;
  final VoidCallback onTap;

  const _FooterWhiteButton({
    required this.buttonKey,
    required this.label,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !disabled,
      child: Opacity(
        opacity: disabled ? 0.5 : 1,
        child: InkWell(
          key: buttonKey,
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(WebRadius.control),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: Text(
              label,
              style: WebTypography.text(
                size: 14,
                weight: 700,
                color: WebColors.gray,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterCtaButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool disabled;
  final bool busy;
  final VoidCallback onTap;

  const _FooterCtaButton({
    required this.buttonKey,
    required this.label,
    required this.disabled,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: !disabled,
      child: Opacity(
        opacity: disabled ? 0.6 : 1,
        child: InkWell(
          key: buttonKey,
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(WebRadius.control),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: WebGradients.brand,
              borderRadius: BorderRadius.circular(WebRadius.control),
              boxShadow: WebShadows.cta,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy) ...[
                  const WebSpinner(
                    size: 16,
                    trackColor: Color(0x66FFFFFF),
                    arcColor: Colors.white,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: WebTypography.text(
                    size: 14,
                    weight: 800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterDangerButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final String busyLabel;
  final bool verified;
  final bool saving;
  final VoidCallback onTap;

  const _FooterDangerButton({
    required this.buttonKey,
    required this.label,
    required this.busyLabel,
    required this.verified,
    required this.saving,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 인증 전에는 45% 투명 — 눌러도 PUT 없이 안내만 띄운다
    final bg = verified
        ? WebColors.danger
        : WebColors.danger.withValues(alpha: 0.45);
    return Semantics(
      button: true,
      enabled: !saving,
      child: Opacity(
        opacity: saving ? 0.6 : 1,
        child: InkWell(
          key: buttonKey,
          onTap: saving ? null : onTap,
          borderRadius: BorderRadius.circular(WebRadius.control),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(WebRadius.control),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (saving) ...[
                  const WebSpinner(
                    size: 16,
                    trackColor: Color(0x66FFFFFF),
                    arcColor: Colors.white,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  saving ? busyLabel : label,
                  style: WebTypography.text(
                    size: 14,
                    weight: 800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

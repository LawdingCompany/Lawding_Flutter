import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/policy_form.dart';
import '../../../domain/core/result.dart';
import '../../../domain/calendar/terms_content.dart';
import '../../../domain/calendar/used_leave.dart';
import '../../../domain/entities/annual_leave.dart';
import '../../../domain/entities/leave_accrual.dart';
import '../../../domain/entities/leave_policy_request.dart';
import '../../../domain/entities/leave_usage_type.dart';
import '../../../domain/entities/user_me.dart';
import '../../../domain/repositories/annual_leave_repository.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_number_field.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/providers.dart';
import 'onboarding_steps.dart';
import 'widgets/hire_date_field.dart';
import 'widgets/step_help.dart';
import 'widgets/terms_step.dart';
import 'widgets/work_pattern_editor.dart';

/// 웹 `pages/CalendarPage/OnboardingWizard.tsx` 1:1 이식 — 온보딩 7단계 위저드.
///
/// 순서: `terms → profile → basis → work → company → total → used`.
/// 상단 `단계 n/7` + 진행바(폰)/좌측 단계 목록(넓은 화면), 각 단계 제목·부제·`?` 도움말,
/// 하단 `[이전][다음]`(마지막은 저장 → 「환영해요! 연차 캘린더가 준비됐어요.」 토스트 → [onCompleted]).
///
/// · 4단계: [WorkPatternEditor] (요일별 근무/휴게·일괄 적용·1일 8h/주 40h 상한·사용 단위 4종)
/// · 6단계: 오늘 기준 자동 계산(`skipLog: true`) → `MONTHLY_AND_PRORATED` 면 **월차/연차 2칸**
///   (placeholder 중립 `0`, 자동 채움은 `monthlyDetail.totalLeaveDays`·`proratedDetail.totalLeaveDays`)
/// · 7단계: 사용한 연차(일수 기본 · HOURLY 만 시간·분 토글) + 저장
///   (2칸은 `initialAccruals`, 1칸은 `totalLeave·usedLeave`)
class OnboardingWizard extends ConsumerStatefulWidget {
  final VoidCallback onCompleted;

  /// 로그인·게이트에서 이미 받아 둔 내 정보(닉네임 초기값·계정 이름 폴백)
  final UserMe? userMe;

  const OnboardingWizard({super.key, required this.onCompleted, this.userMe});

  @override
  ConsumerState<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _CalcState {
  final bool loading;
  final String error;
  final AnnualLeave? result;

  const _CalcState({
    required this.loading,
    required this.error,
    required this.result,
  });
}

class _OnboardingWizardState extends ConsumerState<OnboardingWizard> {
  static const List<int> _companyChips = [5, 10, 30, 50, 100];

  int _stepIdx = 0;
  PolicyFormState _form = defaultPolicyForm();
  late final TextEditingController _nicknameController;
  String _stepError = '';
  String _hireError = '';

  // step 1: 약관 동의
  TermsAgreement _terms = initialTermsAgreement();
  DateTime? _termsAgreedAt;

  // step 5: 상시 근로자 수
  String _companyInput = '';

  // step 6: 총 연차
  _CalcState _calc = const _CalcState(loading: false, error: '', result: null);
  bool _manualMode = false;
  String _manualTotalInput = '';
  String _monthlyTotalInput = '';
  String _annualTotalInput = '';
  String _monthlyUsedInput = '';
  String _annualUsedInput = '';
  String? _lastCalcKey;
  int _calcToken = 0;

  // step 7: 사용한 연차
  UsedLeaveInput _used = emptyUsedLeaveInput();
  UsedLeaveMode _usedMode = UsedLeaveMode.days;

  // save
  bool _saving = false;
  String _saveError = '';

  final ScrollController _scrollController = ScrollController();
  late final DateTime _today;

  OnboardingStepKey get _stepKey => onboardingStepOrder[_stepIdx];
  StepMeta get _meta => onboardingStepMeta[_stepKey]!;
  double get _avgHours => avgDailyWorkHoursOf(_form);
  int get _dayMin => dayMinutesOf(_avgHours);

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    final user = widget.userMe?.user;
    final initialNickname = (user?.nickname.isNotEmpty ?? false)
        ? user!.nickname
        : (user?.username ?? '');
    _nicknameController = TextEditingController(text: initialNickname);
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /* ───────── 계산 파생값 ───────── */

  double? _parseDaysText(String value) {
    final v = value.trim();
    if (v.isEmpty || v == '.') return null;
    final n = double.tryParse(v);
    return n != null && n.isFinite ? n : null;
  }

  bool get _isSplit {
    final r = _calc.result;
    return r != null &&
        r.leaveType == 'MONTHLY_AND_PRORATED' &&
        r.monthlyDetail != null &&
        r.proratedDetail != null;
  }

  double? get _monthlyTotalDays =>
      _isSplit ? _parseDaysText(_monthlyTotalInput) : null;
  double? get _annualTotalDays =>
      _isSplit ? _parseDaysText(_annualTotalInput) : null;
  double? get _monthlyUsedDays =>
      _isSplit ? (_parseDaysText(_monthlyUsedInput) ?? 0) : null;
  double? get _annualUsedDays =>
      _isSplit ? (_parseDaysText(_annualUsedInput) ?? 0) : null;
  double? get _splitTotalDays =>
      (_monthlyTotalDays != null && _annualTotalDays != null)
          ? round3(_monthlyTotalDays! + _annualTotalDays!)
          : null;
  double get _splitUsedDays =>
      round3((_monthlyUsedDays ?? 0) + (_annualUsedDays ?? 0));
  bool get _splitUsedOver =>
      _isSplit &&
      ((_monthlyUsedDays ?? 0) > (_monthlyTotalDays ?? 0) + 1e-9 ||
          (_annualUsedDays ?? 0) > (_annualTotalDays ?? 0) + 1e-9);

  double? get _totalLeaveDays {
    if (_isSplit) return _splitTotalDays;
    if (_manualMode) return _parseDaysText(_manualTotalInput);
    return _calc.result?.totalDays;
  }

  bool get _isHourlyUsed => _form.usageType == LeaveUsageType.hourly;
  UsedLeaveMode get _effectiveUsedMode =>
      _isHourlyUsed && _usedMode == UsedLeaveMode.hours
          ? UsedLeaveMode.hours
          : UsedLeaveMode.days;
  UsedLeaveParsed get _usedParsed => parseUsedLeave(
    _used,
    _form.usageType,
    _avgHours,
    _effectiveUsedMode,
  );
  double get _usedLeaveDays => _isSplit
      ? _splitUsedDays
      : (_usedParsed.error != null ? 0 : _usedParsed.days);
  double? get _remainingDays => _totalLeaveDays == null
      ? null
      : round3(_totalLeaveDays!) - _usedLeaveDays;
  bool get _usedOverTotal =>
      _remainingDays != null &&
      _remainingDays! < 0 &&
      _usedParsed.error == null &&
      _totalLeaveDays != null;

  String _formatDaysValue(double days) => trimNumber(days, 2);

  String get _usedDisplay {
    if (_isSplit) return '${_formatDaysValue(_splitUsedDays)}일';
    final parsed = _usedParsed;
    if (parsed.error != null || parsed.minutes <= 0) return '0일';
    return usedLeaveSummary(parsed, _form.usageType, _effectiveUsedMode);
  }

  String get _previewDaysText {
    final parsed = _usedParsed;
    if (parsed.error != null) return '—';
    if (parsed.minutes <= 0) return '0일';
    return '${trimNumber(parsed.days, 3)}일';
  }

  String get _previewHoursText {
    final parsed = _usedParsed;
    if (parsed.error != null) return '';
    return formatTotalHoursText(parsed.minutes);
  }

  String _calcErrorMessage(NetworkError error) {
    if (error is ServerError &&
        error.message.isNotEmpty &&
        error.message != 'Server error') {
      return error.message;
    }
    return '연차를 계산하지 못했어요. 잠시 후 다시 시도해 주세요.';
  }

  String _saveErrorMessage(NetworkError error) {
    if (error is ServerError &&
        error.message.isNotEmpty &&
        error.message != 'Server error') {
      return error.message;
    }
    return '저장에 실패했어요. 잠시 후 다시 시도해 주세요.';
  }

  /* ───────── 상태 변경 ───────── */

  void _setForm(PolicyFormState next) {
    final prev = _form;
    setState(() {
      _form = next;
      if (prev.usageType != next.usageType) {
        // 사용 단위가 바뀌면 사용한 연차 입력칸을 초기화 (일수 입력 기본)
        _used = emptyUsedLeaveInput();
        _usedMode = UsedLeaveMode.days;
      }
      // 근무일·시간 오류(주 15시간 미만 등)는 값을 고쳐 검증을 통과하면 바로 지운다
      if (_stepKey == OnboardingStepKey.work &&
          _stepError.isNotEmpty &&
          validateWorkSchedule(next) == null) {
        _stepError = '';
      }
    });
    _maybeRunTotalCalc();
  }

  void _setTerms(TermsAgreement next) {
    setState(() {
      _terms = next;
      _termsAgreedAt = next.requiredAgreed
          ? (_termsAgreedAt ?? DateTime.now())
          : null;
    });
  }

  void _maybeRunTotalCalc() {
    if (_stepKey != OnboardingStepKey.total) return;
    final hireKey = _form.hireDate != null ? toYmd(_form.hireDate!) : '';
    final key = '$hireKey|${_form.basis}|${_form.fiscalMonth}';
    if (key == _lastCalcKey) return;
    _lastCalcKey = key;
    setState(() {
      _manualMode = false;
      _manualTotalInput = '';
    });
    unawaited(_runCalculation());
  }

  Future<void> _runCalculation() async {
    final hireDate = _form.hireDate;
    if (hireDate == null) return;
    final token = ++_calcToken;
    setState(() {
      _calc = const _CalcState(loading: true, error: '', result: null);
    });
    final basis = _form.basis;
    final fiscalMonth = _form.fiscalMonth;
    final result = await ref
        .read(calculateAnnualLeaveUseCaseProvider)
        .execute(
          calculationType: basis == 2
              ? CalculationType.proRated
              : CalculationType.standard,
          hireDate: hireDate,
          referenceDate: _today,
          fiscalYear: basis == 2 ? '${pad2(fiscalMonth)}-01' : null,
          // 6단계를 열 때 자동으로 부르는 미리보기 계산 — 통계·이력에 남기지 않는다
          skipLog: true,
        );
    if (!mounted || token != _calcToken) return;
    result.fold(
      onSuccess: (value) {
        setState(() {
          _calc = _CalcState(loading: false, error: '', result: value);
          if (value.leaveType == 'MONTHLY_AND_PRORATED') {
            // 합산 일수가 아니라 월차칸(monthlyDetail)·연차칸(proratedDetail)에 나눠 채운다
            final monthly = value.monthlyDetail?.totalLeaveDays;
            final annual = value.proratedDetail?.totalLeaveDays;
            if (monthly != null && monthly.isFinite) {
              _monthlyTotalInput = trimNumber(monthly, 2);
            }
            if (annual != null && annual.isFinite) {
              _annualTotalInput = trimNumber(annual, 2);
            }
          }
        });
      },
      onFailure: (error) {
        setState(() {
          _calc = _CalcState(
            loading: false,
            error: _calcErrorMessage(error),
            result: null,
          );
        });
      },
    );
  }

  /* ───────── 단계 이동 ───────── */

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _goNext() {
    final step = _stepKey;
    setState(() => _stepError = '');

    if (step == OnboardingStepKey.terms) {
      if (!_terms.requiredAgreed) {
        setState(() => _stepError = '아래 세 약관에 모두 동의해 주십시오.');
        return;
      }
    }
    if (step == OnboardingStepKey.profile) {
      if (_hireError.isNotEmpty) {
        setState(() => _stepError = _hireError);
        return;
      }
      if (_form.hireDate == null) {
        setState(() => _stepError = '입사일을 입력하거나 달력에서 선택해 주세요.');
        return;
      }
      if (_form.hireDate!.isAfter(_today)) {
        setState(() => _stepError = '입사일은 오늘 이후로 정할 수 없어요.');
        return;
      }
    }
    if (step == OnboardingStepKey.work) {
      final err = validateWorkSchedule(_form);
      if (err != null) {
        setState(() => _stepError = err);
        return;
      }
    }
    if (step == OnboardingStepKey.company) {
      final size = double.tryParse(_companyInput.trim());
      if (_companyInput.isEmpty ||
          size == null ||
          !size.isFinite ||
          size != size.truncateToDouble() ||
          size < 1) {
        setState(() => _stepError = '상시 근로자 수는 1명 이상의 숫자로 입력해 주세요.');
        return;
      }
      if (size > 1000000) {
        setState(() => _stepError = '상시 근로자 수를 다시 확인해 주세요.');
        return;
      }
      setState(() => _form = _form.copyWith(companySize: size.toInt()));
    }
    if (step == OnboardingStepKey.total) {
      if (_isSplit) {
        final monthly = _monthlyTotalDays;
        if (monthly == null) {
          setState(() => _stepError = '월차 총 발생 일수를 입력해 주세요.');
          return;
        }
        if (monthly < 0) {
          setState(() => _stepError = '월차 총 발생 일수는 0일 이상이어야 합니다.');
          return;
        }
        final annual = _annualTotalDays;
        if (annual == null) {
          setState(() => _stepError = '연차 총 발생 일수를 입력해 주세요.');
          return;
        }
        if (annual < 0) {
          setState(() => _stepError = '연차 총 발생 일수는 0일 이상이어야 합니다.');
          return;
        }
      }
      final total = _totalLeaveDays;
      if (total == null) {
        setState(
          () => _stepError = _isSplit
              ? '월차·연차 총 발생 일수를 입력해 주세요.'
              : _manualMode
                  ? '총 연차를 입력해 주세요.'
                  : '연차를 계산한 뒤 다음으로 넘어갈 수 있어요.',
        );
        return;
      }
      if (total < 0) {
        setState(() => _stepError = '총 연차는 0일 이상이어야 합니다.');
        return;
      }
    }
    setState(
      () => _stepIdx = math.min(onboardingTotalSteps - 1, _stepIdx + 1),
    );
    _scrollToTop();
    _maybeRunTotalCalc();
  }

  void _goBack() {
    setState(() {
      _stepError = '';
      _stepIdx = math.max(0, _stepIdx - 1);
    });
    _scrollToTop();
    _maybeRunTotalCalc();
  }

  void _goToStep(int idx) {
    if (idx > _stepIdx) return;
    setState(() {
      _stepError = '';
      _stepIdx = idx;
    });
    _scrollToTop();
    _maybeRunTotalCalc();
  }

  /* ───────── 저장 ───────── */

  Future<void> _handleSubmit() async {
    setState(() => _saveError = '');
    if (!_terms.requiredAgreed) {
      setState(() {
        _stepIdx = 0;
        _stepError = '필수 약관에 모두 동의해 주십시오.';
      });
      return;
    }
    if (_hireError.isNotEmpty) {
      setState(() {
        _stepIdx = 1;
        _stepError = _hireError;
      });
      return;
    }
    final usedParsed = _usedParsed;
    if (_isSplit) {
      if (_totalLeaveDays == null) {
        setState(() => _saveError = '월차·연차 총 발생 일수를 입력해 주세요.');
        return;
      }
      if (_splitUsedOver) {
        setState(() => _saveError = '사용한 월차·연차가 각각의 총 발생량보다 많아요. 다시 확인해 주세요.');
        return;
      }
    } else {
      if (_totalLeaveDays == null) {
        setState(() => _saveError = '총 연차를 입력해 주세요.');
        return;
      }
      if (usedParsed.error != null) {
        setState(() => _saveError = usedParsed.error!);
        return;
      }
      if (_usedLeaveDays < 0) {
        setState(() => _saveError = '사용한 연차는 0일 이상이어야 합니다.');
        return;
      }
      if (_remainingDays != null && _remainingDays! < 0) {
        setState(() => _saveError = '사용한 연차가 총 연차보다 많아요. 다시 확인해 주세요.');
        return;
      }
    }
    final size = double.tryParse(_companyInput.trim());
    final finalForm = _form.copyWith(
      companySize: (size != null && size.isFinite && size >= 1)
          ? size.toInt()
          : _form.companySize,
    );
    final err = validatePolicyForm(finalForm, now: _today);
    if (err != null) {
      setState(() => _saveError = err);
      return;
    }

    setState(() => _saving = true);
    try {
      final trimmedNickname = _nicknameController.text.trim();
      final username = widget.userMe?.user.username ?? '';
      final nickname = trimmedNickname.isNotEmpty
          ? trimmedNickname
          : (username.isNotEmpty ? username : null);
      // MONTHLY_AND_PRORATED 면 월차(M)·연차(A)를 나눠 initialAccruals 로 저장한다
      final initialAccruals = _isSplit
          ? [
              InitialAccrualRequest(
                leaveType: LeaveType.monthly,
                totalLeave: round3(_monthlyTotalDays ?? 0),
                usedLeave: round3(_monthlyUsedDays ?? 0),
              ),
              InitialAccrualRequest(
                leaveType: LeaveType.annual,
                totalLeave: round3(_annualTotalDays ?? 0),
                usedLeave: round3(_annualUsedDays ?? 0),
              ),
            ]
          : null;
      final request = buildPolicyRequest(
        form: finalForm,
        nickname: nickname,
        totalLeave: _isSplit ? null : round3(_totalLeaveDays!),
        usedLeave: _isSplit ? null : _usedLeaveDays,
        acceptedAt: _termsAgreedAt != null
            ? toLocalDateTimeString(_termsAgreedAt!)
            : null,
        initialAccruals: initialAccruals,
      );
      final result = await ref
          .read(submitLeavePolicyUseCaseProvider)
          .execute(request);
      if (!mounted) return;
      result.fold(
        onSuccess: (_) {
          WebToast.show(context, '환영해요! 연차 캘린더가 준비됐어요.');
          widget.onCompleted();
        },
        onFailure: (error) {
          setState(() => _saveError = _saveErrorMessage(error));
        },
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /* ───────── 사용한 연차 입력 핸들러 ───────── */

  void _setUsedDays(String value) {
    setState(() {
      if (!_isHourlyUsed) {
        _used = _used.copyWith(days: value);
        return;
      }
      final hm = hoursMinutesTextFromDays(value, _avgHours);
      _used = _used.copyWith(
        days: value,
        hours: hm.hours,
        minutes: hm.minutes,
      );
    });
  }

  void _setUsedHours(String value) {
    setState(() {
      final next = _used.copyWith(hours: value);
      if (!_isHourlyUsed) {
        _used = next;
        return;
      }
      _used = next.copyWith(
        days: daysTextFromHoursMinutes(next.hours, next.minutes, _avgHours),
      );
    });
  }

  void _setUsedMinutes(String value) {
    setState(() {
      final next = _used.copyWith(minutes: value);
      if (!_isHourlyUsed) {
        _used = next;
        return;
      }
      _used = next.copyWith(
        days: daysTextFromHoursMinutes(next.hours, next.minutes, _avgHours),
      );
    });
  }

  void _switchUsedMode(UsedLeaveMode mode) {
    if (mode == _usedMode) return;
    setState(() {
      if (mode == UsedLeaveMode.hours) {
        final hm = hoursMinutesTextFromDays(_used.days, _avgHours);
        _used = _used.copyWith(hours: hm.hours, minutes: hm.minutes);
      } else {
        _used = _used.copyWith(
          days: daysTextFromHoursMinutes(
            _used.hours,
            _used.minutes,
            _avgHours,
          ),
        );
      }
      _usedMode = mode;
    });
  }

  void _stepUsedDays(int dir) {
    final unit = usageStepDays(_form.usageType);
    final u = unit == 0 ? 1.0 : unit;
    final current = double.tryParse(_used.days) ?? 0;
    final snapped = (current / u).roundToDouble() * u;
    final next = math.max(0.0, round3(snapped + u * dir));
    _setUsedDays(trimNumber(next, 3));
  }

  void _pickQuickUsed(UsedQuickOption opt) {
    if (_isHourlyUsed) {
      final mins = (opt.days * _dayMin).round();
      final hours = '${mins ~/ 60}';
      final minutes = '${mins % 60}';
      setState(() {
        _used = _used.copyWith(
          days: daysTextFromHoursMinutes(hours, minutes, _avgHours),
          hours: hours,
          minutes: minutes,
        );
      });
    } else {
      _setUsedDays(trimNumber(opt.days, 3));
    }
  }

  bool _isQuickActive(UsedQuickOption opt) {
    final parsed = _usedParsed;
    if (_isHourlyUsed) {
      final mins = (opt.days * _dayMin).round();
      return parsed.minutes > 0 && parsed.minutes == mins;
    }
    return parsed.entered &&
        parsed.error == null &&
        (parsed.days - opt.days).abs() < 1e-9;
  }

  /* ───────── 빌드 ───────── */

  @override
  Widget build(BuildContext context) {
    final stepKey = _stepKey;
    final meta = _meta;
    final stepNumber = _stepIdx + 1;

    return Scaffold(
      backgroundColor: WebColors.page,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final wide = width >= 1024;
            final extraWide = width >= 1280;
            return Column(
              children: [
                _buildHeader(wide, stepNumber),
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? 1280 : 600,
                        ),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 24 : 16,
                            wide ? 32 : 16,
                            wide ? 24 : 16,
                            48,
                          ),
                          child: wide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      width: 212,
                                      child: _buildStepList(),
                                    ),
                                    const SizedBox(width: 28),
                                    Expanded(
                                      child: _buildCard(
                                        stepKey,
                                        meta,
                                        stepNumber,
                                        wide: true,
                                      ),
                                    ),
                                    if (extraWide) ...[
                                      const SizedBox(width: 32),
                                      SizedBox(
                                        width: 292,
                                        child: _buildHelpPanel(meta),
                                      ),
                                    ],
                                  ],
                                )
                              : _buildCard(
                                  stepKey,
                                  meta,
                                  stepNumber,
                                  wide: false,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(bool wide, int stepNumber) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        border: Border(
          bottom: BorderSide(color: WebColors.line.withValues(alpha: 0.7)),
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            height: wide ? 64 : 56,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 10),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: '이전 단계',
                    child: GestureDetector(
                      key: const ValueKey('ob-back'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _stepIdx == 0 ? null : _goBack,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(
                          Icons.chevron_left_rounded,
                          size: 20,
                          color: _stepIdx == 0
                              ? Colors.transparent
                              : WebColors.gray,
                        ),
                      ),
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 4),
                    Text(
                      'LawDing',
                      style: WebTypography.text(
                        size: 18,
                        weight: 800,
                        color: WebColors.ink,
                        letterSpacing: -0.54,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: WebColors.brandSoft,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                      ),
                      child: Text(
                        '연차 캘린더',
                        style: WebTypography.text(
                          size: 11,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '시작하기 전에 기본 정보를 입력해 주세요',
                          style: WebTypography.text(
                            size: 12.5,
                            weight: 700,
                            color: WebColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Text(
                          '기본 정보 입력',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 14.5,
                            weight: 800,
                            color: WebColors.ink,
                            letterSpacing: -0.29,
                          ),
                        ),
                      ),
                    ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? 12 : 10,
                      vertical: wide ? 6 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: WebColors.chipBg,
                      borderRadius: BorderRadius.circular(WebRadius.pill),
                    ),
                    child: Text.rich(
                      TextSpan(
                        style: WebTypography.text(
                          size: 12,
                          weight: 800,
                          color: WebColors.muted,
                        ),
                        children: [
                          TextSpan(
                            text: '$stepNumber',
                            style: const TextStyle(color: WebColors.brandDeep),
                          ),
                          const TextSpan(text: '/$onboardingTotalSteps'),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!wide)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  for (var i = 0; i < onboardingTotalSteps; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 6,
                        decoration: BoxDecoration(
                          color: i <= _stepIdx
                              ? WebColors.brandDeep
                              : const Color(0xFFDCE3EB),
                          borderRadius: BorderRadius.circular(WebRadius.pill),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepList() {
    return Column(
      children: [
        for (var i = 0; i < onboardingStepOrder.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _stepListItem(i),
          ),
      ],
    );
  }

  Widget _stepListItem(int i) {
    final meta = onboardingStepMeta[onboardingStepOrder[i]]!;
    final done = i < _stepIdx;
    final current = i == _stepIdx;
    return Semantics(
      button: true,
      selected: current,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: i > _stepIdx ? null : () => _goToStep(i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: current ? WebColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(WebRadius.control),
            boxShadow: current
                ? const [
                    BoxShadow(
                      color: Color(0x0F0F172A),
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: done
                      ? WebColors.brandSoft
                      : current
                          ? WebColors.brandDeep
                          : const Color(0xFFE9EDF2),
                  shape: BoxShape.circle,
                  boxShadow: current
                      ? const [
                          BoxShadow(
                            color: Color(0x470057B8),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: done
                    ? const Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: WebColors.brandDeep,
                      )
                    : Text(
                        '${i + 1}',
                        style: WebTypography.text(
                          size: 12,
                          weight: 900,
                          color:
                              current ? Colors.white : WebColors.mutedLight,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  meta.short,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 13,
                    weight: current ? 800 : (done ? 700 : 600),
                    color: current
                        ? WebColors.brandDeep
                        : done
                            ? WebColors.inkSoft
                            : WebColors.mutedLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHelpPanel(StepMeta meta) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.card),
        border: Border.all(color: WebColors.line),
        boxShadow: WebShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: WebColors.brandDeep,
              ),
              const SizedBox(width: 6),
              Text(
                '이 단계 도움말',
                style: WebTypography.text(
                  size: 12.5,
                  weight: 800,
                  color: WebColors.brandDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            meta.title,
            style: WebTypography.text(
              size: 14,
              weight: 800,
              color: WebColors.ink,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          StepHelpBody(content: meta.help),
          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 1, color: WebColors.divider),
          const SizedBox(height: 12),
          Text(
            '각 단계 제목 옆의 ? 아이콘을 눌러도 같은 도움말을 볼 수 있어요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    OnboardingStepKey stepKey,
    StepMeta meta,
    int stepNumber, {
    required bool wide,
  }) {
    final nextDisabled =
        (stepKey == OnboardingStepKey.terms && !_terms.requiredAgreed) ||
        (stepKey == OnboardingStepKey.total && _calc.loading);
    final usedParsed = _usedParsed;
    final submitDisabled =
        _saving ||
        (!_isSplit && usedParsed.error != null) ||
        (_remainingDays != null && _remainingDays! < 0) ||
        _splitUsedOver;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: WebColors.brandSoft,
            borderRadius: BorderRadius.circular(WebRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(meta.icon, size: 14, color: WebColors.brandDeep),
              const SizedBox(width: 6),
              Text(
                'STEP $stepNumber',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 800,
                  color: WebColors.brandDeep,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                meta.title,
                style: WebTypography.text(
                  size: 21,
                  weight: 900,
                  color: WebColors.ink,
                  height: 1.3,
                  letterSpacing: -0.63,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: StepHelpButton(content: meta.help, title: meta.helpTitle),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          meta.subtitle,
          style: WebTypography.text(
            size: 13,
            weight: 400,
            color: WebColors.muted,
            height: 1.55,
          ),
        ),
        const SizedBox(height: 20),
        _buildStepBody(stepKey, meta),
        if (_stepError.isNotEmpty) ...[
          const SizedBox(height: 16),
          WebErrorBanner(
            key: const ValueKey('ob-step-error'),
            message: _stepError,
          ),
        ],
        if (_saveError.isNotEmpty) ...[
          const SizedBox(height: 16),
          WebErrorBanner(
            key: const ValueKey('ob-save-error'),
            message: _saveError,
          ),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            if (wide && _stepIdx > 0) ...[
              Semantics(
                button: true,
                child: GestureDetector(
                  onTap: _goBack,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: WebColors.surface,
                      borderRadius: BorderRadius.circular(WebRadius.control),
                      border: Border.all(color: WebColors.line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.chevron_left_rounded,
                          size: 16,
                          color: WebColors.gray,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '이전',
                          style: WebTypography.text(
                            size: 14,
                            weight: 700,
                            color: WebColors.gray,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: _CtaButton(
                buttonKey: stepKey == OnboardingStepKey.used
                    ? const ValueKey('ob-submit')
                    : const ValueKey('ob-next'),
                label: stepKey == OnboardingStepKey.used ? '시작하기' : '다음',
                trailingIcon: stepKey == OnboardingStepKey.used
                    ? null
                    : Icons.chevron_right_rounded,
                loading: stepKey == OnboardingStepKey.used && _saving,
                onTap: stepKey == OnboardingStepKey.used
                    ? (submitDisabled ? null : _handleSubmit)
                    : (nextDisabled ? null : _goNext),
              ),
            ),
          ],
        ),
        if (stepKey == OnboardingStepKey.terms && !_terms.requiredAgreed) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              '세 약관에 모두 동의하셔야 「다음」을 누를 수 있습니다.',
              textAlign: TextAlign.center,
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.muted,
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 14,
              color: Color(0xFF99A3B0),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '입력한 정보는 언제든지 설정에서 바꿀 수 있어요.',
                textAlign: TextAlign.center,
                style: WebTypography.text(
                  size: 11.5,
                  weight: 400,
                  color: WebColors.muted,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.card),
        border: Border.all(color: WebColors.line),
        boxShadow: WebShadows.card,
      ),
      child: TweenAnimationBuilder<double>(
        key: ValueKey('step-${stepKey.name}'),
        tween: Tween(begin: 0, end: 1),
        duration: WebDurations.fadeUp,
        curve: Curves.easeOut,
        builder: (context, value, child) => Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - value) * 10),
            child: child,
          ),
        ),
        child: content,
      ),
    );
  }

  Widget _buildStepBody(OnboardingStepKey stepKey, StepMeta meta) {
    switch (stepKey) {
      case OnboardingStepKey.terms:
        return TermsStep(value: _terms, onChange: _setTerms);
      case OnboardingStepKey.profile:
        return _buildProfileStep();
      case OnboardingStepKey.basis:
        return _buildBasisStep();
      case OnboardingStepKey.work:
        return WorkPatternEditor(form: _form, onChanged: _setForm);
      case OnboardingStepKey.company:
        return _buildCompanyStep();
      case OnboardingStepKey.total:
        return _buildTotalStep(meta);
      case OnboardingStepKey.used:
        return _buildUsedStep();
    }
  }

  /* ───────── 2단계: 닉네임·입사일 ───────── */

  Widget _buildProfileStep() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final nicknameBlock = _buildNicknameBlock();
        final hireBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '입사일',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.inkSoft,
              ),
            ),
            const SizedBox(height: 8),
            HireDateField(
              key: const ValueKey('ob-hire-date-field'),
              value: _form.hireDate,
              maxDate: _today,
              onChange: (d) => setState(() {
                _form = d == null
                    ? _form.copyWith(clearHireDate: true)
                    : _form.copyWith(hireDate: d);
              }),
              onErrorChange: (err) {
                if (!mounted) return;
                setState(() {
                  _hireError = err;
                  if (err.isEmpty) _stepError = '';
                });
              },
            ),
          ],
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: nicknameBlock),
              const SizedBox(width: 24),
              Expanded(child: hireBlock),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            nicknameBlock,
            const SizedBox(height: 20),
            hireBlock,
          ],
        );
      },
    );
  }

  Widget _buildNicknameBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '닉네임 ',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.inkSoft,
              ),
            ),
            Text(
              '(선택)',
              style: WebTypography.text(
                size: 12.5,
                weight: 600,
                color: WebColors.mutedLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _WebTextField(
          fieldKey: const ValueKey('ob-nickname'),
          controller: _nicknameController,
          hintText: '예: 홍길동',
          maxLength: 20,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        const SizedBox(height: 6),
        Text(
          '캘린더 인사말과 설정 화면에 보여요. 비워 두면 로그인한 계정 이름을 사용해요.',
          style: WebTypography.text(
            size: 11.5,
            weight: 400,
            color: WebColors.muted,
            height: 1.5,
          ),
        ),
      ],
    );
  }

  /* ───────── 3단계: 연차 산정 기준 ───────── */

  Widget _basisOption({
    required int value,
    required String title,
    required String badge,
    required String desc,
  }) {
    final selected = _form.basis == value;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey('ob-basis-$value'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _setForm(_form.copyWith(basis: value)),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? WebColors.brandSoft : WebColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? WebColors.brandDeep : WebColors.line,
            ),
            boxShadow: selected
                ? const [BoxShadow(color: Color(0x1A0057B8), spreadRadius: 3)]
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? WebColors.brandDeep : WebColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        selected ? WebColors.brandDeep : const Color(0xFFC9CED6),
                    width: 2,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          title,
                          style: WebTypography.text(
                            size: 15,
                            weight: 800,
                            color: selected
                                ? WebColors.brandDeep
                                : WebColors.ink,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xE6FFFFFF),
                            borderRadius: BorderRadius.circular(WebRadius.pill),
                            border: Border.all(color: WebColors.line),
                          ),
                          child: Text(
                            badge,
                            style: WebTypography.text(
                              size: 10.5,
                              weight: 800,
                              color: WebColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      desc,
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 400,
                        color: WebColors.muted,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBasisStep() {
    final m = _form.fiscalMonth;
    final monthButtons = <Widget>[
      for (var month = 1; month <= 12; month++)
        Semantics(
          button: true,
          selected: m == month,
          child: GestureDetector(
            key: ValueKey('ob-fiscal-$month'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _setForm(_form.copyWith(fiscalMonth: month)),
            child: Container(
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: m == month ? WebColors.brandDeep : WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.small),
                boxShadow: m == month
                    ? const [
                        BoxShadow(
                          color: Color(0x470057B8),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                '$month월',
                style: WebTypography.text(
                  size: 13,
                  weight: 800,
                  color: m == month ? Colors.white : WebColors.gray,
                ),
              ),
            ),
          ),
        ),
    ];

    final monthRows = <Widget>[];
    for (var i = 0; i < monthButtons.length; i += 6) {
      monthRows.add(
        Row(
          children: [
            for (var c = 0; c < 6; c++) ...[
              if (c > 0) const SizedBox(width: 6),
              Expanded(
                child: i + c < monthButtons.length
                    ? monthButtons[i + c]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
      if (i + 6 < monthButtons.length) monthRows.add(const SizedBox(height: 6));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _basisOption(
          value: 1,
          title: '입사일 기준',
          badge: '근로기준법 기본',
          desc: '입사한 날을 기준으로 1년마다 연차가 발생해요. 예) 3월 15일 입사 → 매년 3월 15일에 새 연차가 생겨요.',
        ),
        const SizedBox(height: 12),
        _basisOption(
          value: 2,
          title: '회계연도 기준',
          badge: '회사 지정 시작일',
          desc: '회사가 정한 시작일(고른 달의 1일)에 맞춰 연차가 발생해요. 예) 1월 시작 → 매년 1월 1일, 3월 시작 → 매년 3월 1일.',
        ),
        if (_form.basis == 2) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: WebColors.brandSoft.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '회계연도 시작월',
                        style: WebTypography.text(
                          size: 12.5,
                          weight: 800,
                          color: WebColors.inkSoft,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: WebColors.surface,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                      ),
                      child: Text(
                        '매년 $m월 1일에 연차 발생',
                        style: WebTypography.text(
                          size: 11,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...monthRows,
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xD9FFFFFF),
                    borderRadius: BorderRadius.circular(WebRadius.small),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 14,
                          color: WebColors.brandSky,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: WebTypography.text(
                              size: 11.5,
                              weight: 400,
                              color: WebColors.inkSoft,
                              height: 1.55,
                            ),
                            children: [
                              const TextSpan(text: '회사가 정한 회계연도 시작일은 '),
                              TextSpan(
                                text: '매년 $m월 1일',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: WebColors.brandDeep,
                                ),
                              ),
                              TextSpan(
                                text:
                                    '이에요. 이 날에 새 연차가 발생해요. 입사 첫해에는 입사일부터 첫 $m월 1일 전날까지 일한 기간에 비례해 연차가 계산되고, 입사 1년 미만 동안은 입사일 기준처럼 매월 개근한 달마다 1일(최대 11일)의 월차가 발생해요.',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /* ───────── 5단계: 상시 근로자 수 ───────── */

  Widget _buildCompanyStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '상시 근로자 수',
          style: WebTypography.text(
            size: 12.5,
            weight: 800,
            color: WebColors.inkSoft,
          ),
        ),
        const SizedBox(height: 8),
        WebNumberField(
          key: const ValueKey('ob-company'),
          value: _companyInput,
          onChange: (v) => setState(() => _companyInput = v),
          placeholder: '숫자를 직접 입력 (예: 30)',
          suffix: '명',
          semanticLabel: '상시 근로자 수',
        ),
        const SizedBox(height: 6),
        Text(
          '100명이 넘거나 목록에 없는 수는 위 입력칸에 직접 입력해 주세요.',
          style: WebTypography.text(
            size: 11.5,
            weight: 400,
            color: WebColors.muted,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '빠른 선택 (100명까지)',
          style: WebTypography.text(
            size: 12,
            weight: 800,
            color: WebColors.gray,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final n in _companyChips)
              Semantics(
                button: true,
                selected: _companyInput == '$n',
                child: GestureDetector(
                  key: ValueKey('ob-company-chip-$n'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _companyInput = '$n'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _companyInput == '$n'
                          ? WebColors.brandSoft
                          : WebColors.surface,
                      borderRadius: BorderRadius.circular(WebRadius.pill),
                      border: Border.all(
                        color: _companyInput == '$n'
                            ? WebColors.brandDeep
                            : WebColors.line,
                      ),
                    ),
                    child: Text(
                      '$n명${n == 5 ? ' 미만' : ''}',
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 700,
                        color: _companyInput == '$n'
                            ? WebColors.brandDeep
                            : WebColors.gray,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: WebColors.field,
            borderRadius: BorderRadius.circular(WebRadius.small),
          ),
          child: Text(
            '상시 근로자 5명 이상인 사업장에 근로기준법 연차 규정이 적용돼요. 5명 미만이면 「5명 미만」을 골라 주세요. 지금은 입력한 수로 연차 일수가 달라지지 않아요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.55,
            ),
          ),
        ),
      ],
    );
  }

  /* ───────── 6단계: 총 연차 ───────── */

  Widget _buildTotalStep(StepMeta meta) {
    final loading = _calc.loading;
    final error = _calc.error;
    final calculatedDays = _calc.result?.totalDays;
    final todayYmd = toYmd(_today);
    final hireYmd = _form.hireDate != null ? toYmd(_form.hireDate!) : '';
    final basisCaption = _form.basis == 1
        ? '입사일 $hireYmd 기준 · $todayYmd 기준 계산'
        : '회계연도 ${_form.fiscalMonth}월 시작 기준 · $todayYmd 기준 계산';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_isSplit)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
            decoration: BoxDecoration(
              color: WebColors.cellOutOfMonth,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: Column(
              children: [
                if (loading)
                  Column(
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: WebSpinner(size: 28),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '연차를 계산하고 있어요…',
                        style: WebTypography.text(
                          size: 13,
                          weight: 700,
                          color: WebColors.muted,
                        ),
                      ),
                    ],
                  ),
                if (!loading && error.isNotEmpty)
                  Column(
                    children: [
                      WebErrorBanner(
                        key: const ValueKey('ob-total-error'),
                        message: error,
                        onRetry: () => unawaited(_runCalculation()),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '인사팀에서 안내받은 연차가 있다면 아래에서 직접 입력할 수 있어요.',
                        textAlign: TextAlign.center,
                        style: WebTypography.text(
                          size: 12.5,
                          weight: 400,
                          color: WebColors.muted,
                        ),
                      ),
                    ],
                  ),
                if (!loading &&
                    error.isEmpty &&
                    !_isSplit &&
                    _manualMode)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '총 연차를 직접 입력해 주세요',
                          textAlign: TextAlign.center,
                          style: WebTypography.text(
                            size: 13.5,
                            weight: 800,
                            color: WebColors.inkSoft,
                          ),
                        ),
                        const SizedBox(height: 12),
                        WebNumberField(
                          key: const ValueKey('ob-total-manual-input'),
                          value: _manualTotalInput,
                          onChange: (v) =>
                              setState(() => _manualTotalInput = v),
                          placeholder: '예: 15',
                          suffix: '일',
                          allowDecimal: true,
                          semanticLabel: '총 연차 일수',
                        ),
                        const SizedBox(height: 12),
                        Semantics(
                          button: true,
                          child: GestureDetector(
                            key: const ValueKey('ob-total-auto-back'),
                            onTap: () => setState(() => _manualMode = false),
                            child: Container(
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: WebColors.surface,
                                borderRadius:
                                    BorderRadius.circular(WebRadius.control),
                                border: Border.all(color: WebColors.line),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                    color: WebColors.brandSky,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '자동 계산값 다시 보기',
                                    style: WebTypography.text(
                                      size: 13,
                                      weight: 700,
                                      color: WebColors.gray,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!loading &&
                    error.isEmpty &&
                    !_isSplit &&
                    !_manualMode &&
                    calculatedDays != null) ...[
                  Text(
                    totalLeaveCaption[_calc.result?.leaveType ?? ''] ?? meta.title,
                    textAlign: TextAlign.center,
                    style: WebTypography.text(
                      size: 13.5,
                      weight: 800,
                      color: WebColors.inkSoft,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: 168,
                    height: 168,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: WebColors.brandSky,
                        width: 3,
                      ),
                      gradient: const RadialGradient(
                        center: Alignment(-0.4, -0.5),
                        colors: [Colors.white, WebColors.brandSoft],
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x290057B8),
                          blurRadius: 34,
                          offset: Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          _formatDaysValue(calculatedDays),
                          style: WebTypography.text(
                            size: 40,
                            weight: 900,
                            color: WebColors.brandDeep,
                            height: 1.0,
                            letterSpacing: -1.6,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '일',
                          style: WebTypography.text(
                            size: 20,
                            weight: 800,
                            color: WebColors.brandDeep,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    basisCaption,
                    textAlign: TextAlign.center,
                    style: WebTypography.text(
                      size: 12,
                      weight: 400,
                      color: WebColors.muted,
                      height: 1.55,
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (!loading && error.isEmpty && _isSplit)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '월차와 연차를 나눠 입력해 주세요',
                textAlign: TextAlign.center,
                style: WebTypography.text(
                  size: 13.5,
                  weight: 800,
                  color: WebColors.inkSoft,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 520;
                  final monthlyCard = _splitTotalCard(
                    label: '월차',
                    period: '입사일~1주년 전날',
                    fieldLabel: '총 발생 월차',
                    fieldKey: const ValueKey('ob-monthly-total'),
                    value: _monthlyTotalInput,
                    semanticLabel: '월차 총 발생 일수',
                    onChanged: (v) => setState(() {
                      _monthlyTotalInput = v;
                      _stepError = '';
                    }),
                  );
                  final annualCard = _splitTotalCard(
                    label: '연차',
                    period: '이번 회계연도 비례',
                    fieldLabel: '총 발생 연차',
                    fieldKey: const ValueKey('ob-annual-total'),
                    value: _annualTotalInput,
                    semanticLabel: '연차 총 발생 일수',
                    onChanged: (v) => setState(() {
                      _annualTotalInput = v;
                      _stepError = '';
                    }),
                  );
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: monthlyCard),
                        const SizedBox(width: 12),
                        Expanded(child: annualCard),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      monthlyCard,
                      const SizedBox(height: 12),
                      annualCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Text(
                '$basisCaption\n계산한 값이 다르면 각 칸을 직접 고쳐 주세요.',
                textAlign: TextAlign.center,
                style: WebTypography.text(
                  size: 12,
                  weight: 400,
                  color: WebColors.muted,
                  height: 1.55,
                ),
              ),
            ],
          ),
        if (!loading && !_manualMode && !_isSplit) ...[
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 520;
              final text = Text(
                '내가 알고 있거나, 인사팀에서 안내한 수와 다르면?',
                style: WebTypography.text(
                  size: 12,
                  weight: 400,
                  color: WebColors.muted,
                  height: 1.55,
                ),
              );
              final button = Semantics(
                button: true,
                child: GestureDetector(
                  key: const ValueKey('ob-total-manual'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _manualMode = true),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: WebColors.surface,
                      borderRadius: BorderRadius.circular(WebRadius.control),
                      border: Border.all(color: WebColors.brandLine),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: WebColors.brandDeep,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '수동으로 입력하기',
                          style: WebTypography.text(
                            size: 13,
                            weight: 700,
                            color: WebColors.brandDeep,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: WebColors.surface,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  border: Border.all(color: WebColors.line),
                ),
                child: wide
                    ? Row(
                        children: [
                          Expanded(child: text),
                          const SizedBox(width: 12),
                          button,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          text,
                          const SizedBox(height: 8),
                          button,
                        ],
                      ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _splitTotalCard({
    required String label,
    required String period,
    required String fieldLabel,
    required Key fieldKey,
    required String value,
    required String semanticLabel,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: WebColors.brandSoft,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  label,
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                period,
                style: WebTypography.text(
                  size: 11,
                  weight: 600,
                  color: WebColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            fieldLabel,
            style: WebTypography.text(
              size: 11.5,
              weight: 800,
              color: WebColors.inkSoft,
            ),
          ),
          const SizedBox(height: 6),
          WebNumberField(
            key: fieldKey,
            value: value,
            onChange: onChanged,
            placeholder: '0',
            suffix: '일',
            allowDecimal: true,
            semanticLabel: semanticLabel,
          ),
        ],
      ),
    );
  }

  /* ───────── 7단계: 사용한 연차 ───────── */

  Widget _buildUsedStep() {
    final usedCard = _isSplit ? _buildSplitUsedCard() : _buildSingleUsedCard();
    final summary = _buildUsedSummaryCard();
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: usedCard),
              const SizedBox(width: 20),
              SizedBox(width: 270, child: summary),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [usedCard, const SizedBox(height: 16), summary],
        );
      },
    );
  }

  Widget _usedUnitPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: WebColors.brandSoft,
        borderRadius: BorderRadius.circular(WebRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 12,
            color: WebColors.brandDeep,
          ),
          const SizedBox(width: 4),
          Text(
            usageUnitTitle(_form.usageType),
            style: WebTypography.text(
              size: 11,
              weight: 800,
              color: WebColors.brandDeep,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitUsedCard() {
    final monthlyField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '사용한 월차',
          style: WebTypography.text(
            size: 12,
            weight: 800,
            color: WebColors.inkSoft,
          ),
        ),
        const SizedBox(height: 6),
        WebNumberField(
          key: const ValueKey('ob-monthly-used'),
          value: _monthlyUsedInput,
          onChange: (v) => setState(() {
            _monthlyUsedInput = v;
            _saveError = '';
          }),
          placeholder: '0',
          suffix: '일',
          allowDecimal: true,
          semanticLabel: '사용한 월차 일수',
        ),
        const SizedBox(height: 6),
        Text(
          '총 발생 월차 ${_formatDaysValue(_monthlyTotalDays ?? 0)}일',
          style: WebTypography.text(
            size: 11.5,
            weight: 600,
            color: WebColors.muted,
          ),
        ),
      ],
    );
    final annualField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '사용한 연차',
          style: WebTypography.text(
            size: 12,
            weight: 800,
            color: WebColors.inkSoft,
          ),
        ),
        const SizedBox(height: 6),
        WebNumberField(
          key: const ValueKey('ob-annual-used'),
          value: _annualUsedInput,
          onChange: (v) => setState(() {
            _annualUsedInput = v;
            _saveError = '';
          }),
          placeholder: '0',
          suffix: '일',
          allowDecimal: true,
          semanticLabel: '사용한 연차 일수',
        ),
        const SizedBox(height: 6),
        Text(
          '총 발생 연차 ${_formatDaysValue(_annualTotalDays ?? 0)}일',
          style: WebTypography.text(
            size: 11.5,
            weight: 600,
            color: WebColors.muted,
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '사용한 월차·연차 (일)',
                  style: WebTypography.cardTitle(),
                ),
              ),
              _usedUnitPill(),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '이번 연차 기간에 사용한 월차와 연차를 나눠 입력해요. 아직 사용한 연차가 없으면 비워 두거나 0을 입력하면 돼요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 320) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: monthlyField),
                    const SizedBox(width: 12),
                    Expanded(child: annualField),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  monthlyField,
                  const SizedBox(height: 12),
                  annualField,
                ],
              );
            },
          ),
          if (_splitUsedOver) ...[
            const SizedBox(height: 10),
            Text(
              '사용한 월차·연차가 각각의 총 발생량보다 많아요. 다시 확인해 주세요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.dangerText,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: WebColors.brandSoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '시간 환산 미리보기',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_formatDaysValue(_splitUsedDays)}일',
                  style: WebTypography.text(
                    size: 22,
                    weight: 900,
                    color: WebColors.brandDeep,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '하루 평균 ${trimNumber(_avgHours, 2)}시간 기준',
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
    );
  }

  Widget _buildSingleUsedCard() {
    final usedParsed = _usedParsed;
    final effectiveMode = _effectiveUsedMode;
    final usedStepUnit = usageStepDays(_form.usageType);
    final quickOptions = usageQuickOptions(_form.usageType, _avgHours);

    Widget modeTab(String label, UsedLeaveMode mode) {
      final selected = effectiveMode == mode;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            key: ValueKey('ob-used-mode-${mode.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _switchUsedMode(mode),
            child: Container(
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? WebColors.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(WebRadius.small),
                boxShadow: selected
                    ? const [
                        BoxShadow(
                          color: Color(0x140F172A),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                label,
                style: WebTypography.text(
                  size: 12,
                  weight: 800,
                  color: selected ? WebColors.brandDeep : WebColors.muted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget stepButton({
      required Key key,
      required IconData icon,
      required VoidCallback onTap,
      required String semanticLabel,
    }) {
      return Semantics(
        button: true,
        label: semanticLabel,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 48,
            height: 52,
            decoration: BoxDecoration(
              color: WebColors.surface,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: Icon(icon, size: 16, color: WebColors.gray),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  effectiveMode == UsedLeaveMode.hours
                      ? '사용한 연차 (시간)'
                      : '사용한 연차 (일)',
                  style: WebTypography.cardTitle(),
                ),
              ),
              _usedUnitPill(),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            usageInputGuide(_form.usageType, _avgHours, effectiveMode),
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.5,
            ),
          ),
          if (_isHourlyUsed) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: WebColors.chipBg,
                borderRadius: BorderRadius.circular(WebRadius.control),
              ),
              child: Row(
                children: [
                  modeTab('일수로 입력', UsedLeaveMode.days),
                  modeTab('시간으로 직접 입력', UsedLeaveMode.hours),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (effectiveMode == UsedLeaveMode.hours)
            Row(
              children: [
                Expanded(
                  child: WebNumberField(
                    key: const ValueKey('ob-used-hours'),
                    value: _used.hours,
                    onChange: _setUsedHours,
                    placeholder: '0',
                    suffix: '시간',
                    semanticLabel: '사용한 시간',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: WebNumberField(
                    key: const ValueKey('ob-used-minutes'),
                    value: _used.minutes,
                    onChange: _setUsedMinutes,
                    placeholder: '0',
                    suffix: '분',
                    semanticLabel: '사용한 분',
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                stepButton(
                  key: const ValueKey('ob-used-step-minus'),
                  icon: Icons.remove_rounded,
                  semanticLabel: '${trimNumber(usedStepUnit, 2)}일 줄이기',
                  onTap: () => _stepUsedDays(-1),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: WebNumberField(
                    key: const ValueKey('ob-used-days'),
                    value: _used.days,
                    onChange: _setUsedDays,
                    placeholder: '0',
                    suffix: '일',
                    allowDecimal: true,
                    semanticLabel: '사용한 연차 일수',
                  ),
                ),
                const SizedBox(width: 8),
                stepButton(
                  key: const ValueKey('ob-used-step-plus'),
                  icon: Icons.add_rounded,
                  semanticLabel: '${trimNumber(usedStepUnit, 2)}일 늘리기',
                  onTap: () => _stepUsedDays(1),
                ),
              ],
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: WebColors.brandSoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '시간 환산 미리보기',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _previewDaysText,
                      style: WebTypography.text(
                        size: 26,
                        weight: 900,
                        color: WebColors.brandDeep,
                        height: 1.0,
                      ),
                    ),
                    if (usedParsed.error == null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '=',
                        style: WebTypography.text(
                          size: 16,
                          weight: 800,
                          color: WebColors.muted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _previewHoursText,
                          style: WebTypography.text(
                            size: 26,
                            weight: 900,
                            color: WebColors.brandDeep,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '하루 평균 ${trimNumber(_avgHours, 2)}시간 기준',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < quickOptions.length; i++)
                _quickChip(i, quickOptions[i]),
            ],
          ),
          if (usedParsed.error != null) ...[
            const SizedBox(height: 10),
            Text(
              usedParsed.error!,
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.dangerText,
              ),
            ),
          ],
          if (_usedOverTotal) ...[
            const SizedBox(height: 10),
            Text(
              '사용한 연차가 총 연차(${_formatDaysValue(_totalLeaveDays ?? 0)}일)보다 많아요. 다시 확인해 주세요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.dangerText,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _quickChip(int index, UsedQuickOption opt) {
    final active = _isQuickActive(opt);
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        key: ValueKey('ob-used-quick-$index'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _pickQuickUsed(opt),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? WebColors.brandDeep : WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.pill),
            border: Border.all(
              color: active ? WebColors.brandDeep : WebColors.brandLine,
            ),
          ),
          child: Text(
            opt.label,
            style: WebTypography.text(
              size: 12,
              weight: 700,
              color: active ? Colors.white : WebColors.brandDeep,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUsedSummaryCard() {
    final remaining = _remainingDays;
    final total = _totalLeaveDays;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.cellOutOfMonth,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _summaryRow(
            '총 발생 연차',
            total == null ? '-' : '${_formatDaysValue(total)}일',
          ),
          const SizedBox(height: 10),
          _summaryRow('사용한 연차', _usedDisplay),
          const SizedBox(height: 10),
          Container(height: 1, color: const Color(0xFFE7EBF0)),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '남은 연차',
                style: WebTypography.text(
                  size: 14,
                  weight: 800,
                  color: WebColors.brandDeep,
                ),
              ),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    remaining == null ? '-' : _formatDaysValue(remaining),
                    style: WebTypography.text(
                      size: 20,
                      weight: 900,
                      color: remaining != null && remaining < 0
                          ? WebColors.danger
                          : WebColors.brandDeep,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '일',
                    style: WebTypography.text(
                      size: 13,
                      weight: 800,
                      color: WebColors.brandDeep,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (_isSplit) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.small),
              ),
              child: Column(
                children: [
                  _splitSummaryRow(
                    '월차',
                    '총 ${_formatDaysValue(_monthlyTotalDays ?? 0)}일 · 사용 ${_formatDaysValue(_monthlyUsedDays ?? 0)}일',
                  ),
                  const SizedBox(height: 6),
                  _splitSummaryRow(
                    '연차',
                    '총 ${_formatDaysValue(_annualTotalDays ?? 0)}일 · 사용 ${_formatDaysValue(_annualUsedDays ?? 0)}일',
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            '하루 평균 ${trimNumber(_avgHours, 2)}시간 기준으로 남은 연차를 계산해요. 연차 1일 = ${trimNumber(_avgHours, 2)}시간이에요.'
            '${_form.hireDate != null ? ' (입사일 ${formatMonthDay(_form.hireDate!)})' : ''}',
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: WebTypography.text(
            size: 13.5,
            weight: 600,
            color: WebColors.muted,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: WebTypography.text(
              size: 13.5,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  Widget _splitSummaryRow(String label, String value) {
    return Row(
      children: [
        Text(
          label,
          style: WebTypography.text(
            size: 12,
            weight: 700,
            color: WebColors.muted,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: WebTypography.text(
            size: 12,
            weight: 800,
            color: WebColors.ink,
          ),
        ),
      ],
    );
  }
}

/// 웹 `.ld-cta` 그라데이션 CTA 버튼 — 비활성이면 opacity 0.6, 저장 중이면 흰 스피너 + 「저장 중…」
class _CtaButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final IconData? trailingIcon;
  final bool loading;
  final VoidCallback? onTap;

  const _CtaButton({
    required this.buttonKey,
    required this.label,
    this.trailingIcon,
    this.loading = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Semantics(
      button: true,
      enabled: !disabled,
      child: GestureDetector(
        key: buttonKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: disabled ? 0.6 : 1,
          child: Container(
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: WebGradients.brand,
              borderRadius: BorderRadius.circular(WebRadius.control),
              boxShadow: disabled ? null : WebShadows.cta,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading) ...[
                  const WebSpinner(
                    size: 18,
                    arcColor: Colors.white,
                    trackColor: Color(0x66FFFFFF),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '저장 중…',
                    style: WebTypography.text(
                      size: 15,
                      weight: 800,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  Text(
                    label,
                    style: WebTypography.text(
                      size: 15,
                      weight: 800,
                      color: Colors.white,
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 6),
                    Icon(trailingIcon, size: 16, color: Colors.white),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 온보딩 닉네임 입력 — 웹 입력칸(높이 52·radius 16·포커스 시 `--brand-deep` + 연파랑 링)
class _WebTextField extends StatefulWidget {
  final Key fieldKey;
  final TextEditingController controller;
  final String hintText;
  final int maxLength;
  final double fontSize;
  final FontWeight fontWeight;

  const _WebTextField({
    required this.fieldKey,
    required this.controller,
    required this.hintText,
    this.maxLength = 20,
    this.fontSize = 15,
    this.fontWeight = FontWeight.w700,
  });

  @override
  State<_WebTextField> createState() => _WebTextFieldState();
}

class _WebTextFieldState extends State<_WebTextField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocus);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocus);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focusNode.hasFocus;
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(
          color: focused ? WebColors.brandDeep : WebColors.line,
        ),
        boxShadow: focused
            ? const [BoxShadow(color: Color(0x1F0057B8), spreadRadius: 3)]
            : null,
      ),
      child: Center(
        child: TextField(
          key: widget.fieldKey,
          controller: widget.controller,
          focusNode: _focusNode,
          maxLength: widget.maxLength,
          style: WebTypography.text(
            size: widget.fontSize,
            weight: 700,
            color: WebColors.ink,
            height: 1.1,
          ),
          cursorColor: WebColors.brandDeep,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            counterText: '',
            hintText: widget.hintText,
            hintStyle: WebTypography.text(
              size: widget.fontSize,
              weight: 600,
              color: const Color(0xFF99A3B0),
            ),
          ),
        ),
      ),
    );
  }
}

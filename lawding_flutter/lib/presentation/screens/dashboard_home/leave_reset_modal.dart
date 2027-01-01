import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/calendar_math.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_accrual.dart';
import '../../../domain/entities/leave_balance_reset_request.dart';
import '../../../domain/entities/leave_policy.dart';
import '../../../domain/repositories/annual_leave_repository.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_confirm_dialog.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_modal.dart';
import '../../../shared/widgets/web_number_field.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/calendar_data_controller.dart';
import '../../providers/providers.dart';

/// 「연차일수 재설정」 모달을 띄운다(웹 `LeaveResetModal.tsx` 1:1).
///
/// · 저장 성공 시 [onSaved] → 모달을 닫고 부모가 대시보드·발생분·`/users/me` 를 갱신한다
Future<void> showLeaveResetModal(
  BuildContext context, {
  VoidCallback? onSaved,
  DateTime? initialToday,
}) {
  return showWebDialogFrame<void>(
    context: context,
    barrierLabel: '연차일수 재설정',
    panelBuilder: (dialogContext, handleClose) => LeaveResetModal(
      onClose: handleClose,
      onSaved: onSaved,
      initialToday: initialToday,
    ),
  );
}

class _AccrualInput {
  String total;
  String used;

  _AccrualInput({this.total = '', this.used = ''});
}

double? _parseDays(String value) {
  final v = value.trim();
  if (v.isEmpty || v == '.') return null;
  return double.tryParse(v);
}

class _CalcSplit {
  final String leaveType;
  final double? totalDays;
  final double? monthlyDays;
  final double? annualDays;

  const _CalcSplit({
    required this.leaveType,
    this.totalDays,
    this.monthlyDays,
    this.annualDays,
  });
}

bool _isLeapYear(int year) =>
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;

/// 연도 더하기 — 2/29 입사자는 비윤년이면 3/1 로 올린다(서버 AnnualLeaveHelper.plusYearsWithFeb29Rule)
DateTime _plusYearsFeb29(DateTime date, int years) {
  final year = date.year + years;
  if (date.month == 2 && date.day == 29 && !_isLeapYear(year)) {
    return DateTime(year, 3, 1);
  }
  return DateTime(year, date.month, date.day);
}

/// 미입력 첫 입력 카드의 '기간' — 저장하면 서버가 만들 최초 발생분(INITIAL)의 기간과 같은 값을 클라이언트에서 계산
({String start, String end})? initialAccrualPeriod(
  LeaveType leaveType,
  LeavePolicy? policy,
  DateTime today,
) {
  if (policy == null || policy.hireDate.isEmpty) return null;
  final hire = parseYmd(policy.hireDate);
  if (hire == null) return null;
  if (leaveType == LeaveType.monthly) {
    final firstAnniversary = _plusYearsFeb29(hire, 1);
    return (
      start: toYmd(hire),
      end: toYmd(
        DateTime(
          firstAnniversary.year,
          firstAnniversary.month,
          firstAnniversary.day - 1,
        ),
      ),
    );
  }
  if (policy.leaveAccrualBasis == 2) {
    final baseMonth = policy.fiscalYearBaseMonth ?? 1;
    var start = DateTime(today.year, baseMonth, 1);
    if (today.isBefore(start)) {
      start = DateTime(today.year - 1, baseMonth, 1);
    }
    return (
      start: toYmd(start),
      end: toYmd(DateTime(start.year + 1, start.month, 0)),
    );
  }
  var years = today.year - hire.year;
  if (_plusYearsFeb29(hire, years).isAfter(today)) years -= 1;
  final start = _plusYearsFeb29(hire, years);
  final next = _plusYearsFeb29(hire, years + 1);
  return (
    start: toYmd(start),
    end: toYmd(DateTime(next.year, next.month, next.day - 1)),
  );
}

class _ResetCardModel {
  final String key;
  final String label;
  final String? periodText;
  final String totalValue;
  final String usedValue;
  final String remainingText;
  final bool remainingNegative;
  final String? deductedText;
  final ValueChanged<String> onTotal;
  final ValueChanged<String> onUsed;

  const _ResetCardModel({
    required this.key,
    required this.label,
    required this.periodText,
    required this.totalValue,
    required this.usedValue,
    required this.remainingText,
    required this.remainingNegative,
    this.deductedText,
    required this.onTotal,
    required this.onUsed,
  });
}

/// 발생분 카드 1장 — 정책 변경 직후 첫 입력과 대시보드 발생분별 조정이 완전히 같은 카드를 쓴다
class _ResetAccrualCard extends StatelessWidget {
  final _ResetCardModel card;

  const _ResetAccrualCard({required this.card});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('reset-card-${card.key}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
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
                        card.label,
                        style: WebTypography.text(
                          size: 11,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ),
                    if (card.periodText != null)
                      Text(
                        card.periodText!,
                        style: WebTypography.text(
                          size: 12,
                          weight: 700,
                          color: WebColors.gray,
                        ),
                      ),
                  ],
                ),
              ),
              if (card.deductedText != null) ...[
                const SizedBox(width: 8),
                Text(
                  card.deductedText!,
                  style: WebTypography.text(
                    size: 11,
                    weight: 700,
                    color: WebColors.brandDeep,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '총 발생량',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 800,
                        color: WebColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 6),
                    WebNumberField(
                      value: card.totalValue,
                      onChange: card.onTotal,
                      placeholder: '0',
                      suffix: '일',
                      allowDecimal: true,
                      height: 48,
                      semanticLabel: '${card.label} 총 발생량 일수',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '사용한 양',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 800,
                        color: WebColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 6),
                    WebNumberField(
                      value: card.usedValue,
                      onChange: card.onUsed,
                      placeholder: '0',
                      suffix: '일',
                      allowDecimal: true,
                      height: 48,
                      semanticLabel: '${card.label} 사용한 양 일수',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '남은 양',
                style: WebTypography.text(
                  size: 12,
                  weight: 700,
                  color: WebColors.muted,
                ),
              ),
              const Spacer(),
              Text(
                card.remainingText,
                style: WebTypography.text(
                  size: 12,
                  weight: 700,
                  color: card.remainingNegative
                      ? const Color(0xFFE5484D)
                      : WebColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 합계 미리보기 — 두 경로가 같은 문구·같은 계산 규칙을 쓴다 (일수 문자열은 숫자만, '-' 이면 미입력)
class _ResetSummary extends StatelessWidget {
  final String total;
  final String used;
  final String remaining;

  const _ResetSummary({
    required this.total,
    required this.used,
    required this.remaining,
  });

  @override
  Widget build(BuildContext context) {
    final negative = remaining != '-' && (double.tryParse(remaining) ?? 0) < 0;
    return Container(
      key: const ValueKey('reset-summary'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: WebColors.field,
        borderRadius: BorderRadius.circular(WebRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _SummaryRow(
            label: '총 발생 연차 합계',
            value: total == '-' ? '-' : '$total일',
          ),
          const SizedBox(height: 10),
          _SummaryRow(
            label: '사용한 연차 합계',
            value: used == '-' ? '-' : '$used일',
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: const Color(0xFFE5E8EC)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '남은 연차 합계',
                  style: WebTypography.text(
                    size: 14,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: remaining,
                      style: WebTypography.text(
                        size: 20,
                        weight: 900,
                        color: negative
                            ? const Color(0xFFE5484D)
                            : WebColors.brandDeep,
                      ),
                    ),
                    if (remaining != '-')
                      TextSpan(
                        text: ' 일',
                        style: WebTypography.text(
                          size: 13,
                          weight: 800,
                          color: negative
                              ? const Color(0xFFE5484D)
                              : WebColors.brandDeep,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '발생분별로 입력한 값이 그대로 적용돼요. 캘린더에 등록한 연차 일정 사용량보다 적게는 사용한 양을 설정할 수 없어요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 500,
              color: WebColors.muted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: WebTypography.text(
              size: 13.5,
              weight: 600,
              color: WebColors.muted,
            ),
          ),
        ),
        Text(
          value,
          style: WebTypography.text(
            size: 13.5,
            weight: 800,
            color: WebColors.ink,
          ),
        ),
      ],
    );
  }
}

class LeaveResetModal extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final VoidCallback? onSaved;
  final DateTime? initialToday;

  const LeaveResetModal({
    super.key,
    required this.onClose,
    this.onSaved,
    this.initialToday,
  });

  @override
  ConsumerState<LeaveResetModal> createState() => _LeaveResetModalState();
}

class _LeaveResetModalState extends ConsumerState<LeaveResetModal> {
  late final DateTime _today;

  bool _setupRequired = false;
  _CalcSplit? _calcSplit;
  bool _calcSplitLoading = false;
  String _calcSplitError = '';

  String _monthlyTotalInput = '';
  String _monthlyUsedInput = '0';
  String _annualTotalInput = '';
  String _annualUsedInput = '0';

  String _totalInput = '';
  String _usedInput = '';
  final Map<int, _AccrualInput> _accrualInputs = {};

  bool _calcLoading = false;
  String _calcError = '';
  String _formError = '';
  bool _saving = false;
  bool _disposed = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    final d = widget.initialToday ?? DateTime.now();
    _today = DateTime(d.year, d.month, d.day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _initFromCache());
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  LeavePolicy? get _policy => ref.read(calendarDataProvider).me?.leavePolicy;

  Future<void> _initFromCache() async {
    if (!mounted || _initialized) return;
    _initialized = true;
    final state = ref.read(calendarDataProvider);
    final cached = state.accruals;
    if (cached != null) {
      _fillFromData(cached);
      return;
    }
    final res = await ref.read(calendarDataProvider.notifier).loadAccruals();
    if (!mounted || res == null) return;
    _fillFromData(res);
  }

  void _fillFromData(LeaveAccrualList res) {
    final hours = effectiveDayWorkHours(res.avgDailyWorkHours);
    final inputs = <int, _AccrualInput>{};
    for (final item in res.accruals) {
      inputs[item.accrualId] = _AccrualInput(
        total: trimNumber(minutesToDays(item.totalLeaveMinutes, hours), 2),
        used: trimNumber(minutesToDays(item.usedLeaveMinutes, hours), 2),
      );
    }
    final setup = res.leaveSetupRequired || res.accruals.isEmpty;
    setState(() {
      _accrualInputs
        ..clear()
        ..addAll(inputs);
      _setupRequired = setup;
      if (setup) {
        _totalInput = '';
        _usedInput = '0';
      } else {
        _totalInput = trimNumber(
          minutesToDays(res.totalLeaveMinutes, hours),
          2,
        );
        _usedInput = trimNumber(minutesToDays(res.usedLeaveMinutes, hours), 2);
      }
      _calcSplit = null;
      _calcSplitError = '';
      _calcSplitLoading = false;
      _monthlyTotalInput = '';
      _monthlyUsedInput = '0';
      _annualTotalInput = '';
      _annualUsedInput = '0';
    });
    if (setup) {
      unawaited(_loadCalcSplit());
    }
  }

  Future<void> _retryLoad() async {
    final res = await ref.read(calendarDataProvider.notifier).loadAccruals();
    if (!mounted || res == null) return;
    _fillFromData(res);
  }

  /// 미입력 상태(발생분 0건)면 모달을 열 때 오늘 기준 계산기 결과를 받아 둔다 —
  /// leaveType 이 MONTHLY_AND_PRORATED 면 「월차」「연차」 2칸으로 나눠 입력받는다.
  /// UI 분기용 조용한 호출이므로 `skipLog: true` (통계·이력에 남기지 않는다).
  Future<void> _loadCalcSplit() async {
    if (!_setupRequired) return;
    final policy = _policy;
    if (policy == null) return;
    final hireDate = parseYmd(policy.hireDate);
    if (hireDate == null) return;
    setState(() {
      _calcSplit = null;
      _calcSplitError = '';
      _calcSplitLoading = true;
    });
    final result = await ref
        .read(calculateAnnualLeaveUseCaseProvider)
        .execute(
          calculationType: policy.leaveAccrualBasis == 2
              ? CalculationType.proRated
              : CalculationType.standard,
          hireDate: hireDate,
          referenceDate: _today,
          fiscalYear: policy.leaveAccrualBasis == 2
              ? '${pad2(policy.fiscalYearBaseMonth ?? 1)}-01'
              : null,
          skipLog: true,
        );
    if (!mounted || _disposed) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _calcSplit = _CalcSplit(
            leaveType: value.leaveType,
            totalDays: value.totalDays,
            monthlyDays: value.monthlyDetail?.totalLeaveDays,
            annualDays: value.proratedDetail?.totalLeaveDays,
          );
          _calcSplitLoading = false;
        });
      case Failure():
        setState(() {
          _calcSplitLoading = false;
          _calcSplitError = '계산기 결과를 불러오지 못했어요. 총 연차로 직접 입력해 주세요.';
        });
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    setState(() => _formError = message);
  }

  /* ───────────── 모델 계산 ───────────── */

  double _avgHours(LeaveAccrualList? data) =>
      data?.avgDailyWorkHours ??
      ref.read(calendarDataProvider).me?.leaveBalance?.avgDailyWorkHours ??
      8;

  String _formatMinutesDays(num minutes, double avgHours) {
    final dayMin = dayMinutesOf(avgHours);
    return trimNumber(minutes / dayMin, 2);
  }

  _CalcSplit? get _split => _setupRequired ? _calcSplit : null;

  bool get _splitMode => _split?.leaveType == 'MONTHLY_AND_PRORATED';

  bool get _splitLoading =>
      _setupRequired && _calcSplitLoading && _calcSplit == null;

  String get _singleNoun => _split?.leaveType == 'MONTHLY' ? '월차' : '연차';

  _ResetCardModel _setupCardDef({
    required LeaveType leaveType,
    required String label,
    required String totalValue,
    required String usedValue,
    required ValueChanged<String> onTotal,
    required ValueChanged<String> onUsed,
  }) {
    final t = _parseDays(totalValue);
    final u = _parseDays(usedValue);
    final rem = t != null && u != null ? round3(t - u) : null;
    final period = initialAccrualPeriod(leaveType, _policy, _today);
    return _ResetCardModel(
      key: leaveType == LeaveType.monthly ? 'monthly' : 'annual',
      label: label,
      periodText: period != null
          ? '${toDotDate(period.start)} ~ ${toDotDate(period.end)}'
          : null,
      totalValue: totalValue,
      usedValue: usedValue,
      remainingText: rem == null ? '-' : '${trimNumber(rem, 2)}일',
      remainingNegative: rem != null && rem < 0,
      onTotal: onTotal,
      onUsed: onUsed,
    );
  }

  void _updateAccrualInput(int accrualId, {String? total, String? used}) {
    final current = _accrualInputs[accrualId] ?? _AccrualInput();
    setState(() {
      _accrualInputs[accrualId] = _AccrualInput(
        total: total ?? current.total,
        used: used ?? current.used,
      );
    });
  }

  Future<void> _runAutoCalc() async {
    final policy = _policy;
    if (policy == null) return;
    final hireDate = parseYmd(policy.hireDate);
    if (hireDate == null) return;
    setState(() {
      _calcLoading = true;
      _calcError = '';
    });
    final result = await ref
        .read(calculateAnnualLeaveUseCaseProvider)
        .execute(
          calculationType: policy.leaveAccrualBasis == 2
              ? CalculationType.proRated
              : CalculationType.standard,
          hireDate: hireDate,
          referenceDate: _today,
          fiscalYear: policy.leaveAccrualBasis == 2
              ? '${pad2(policy.fiscalYearBaseMonth ?? 1)}-01'
              : null,
          // 사용자가 직접 누른 「계산기로 자동 계산」 — 기록을 남긴다(skipLog 없음)
        );
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        final days = value.totalDays;
        final monthlyDays = value.monthlyDetail?.totalLeaveDays;
        final annualDays = value.proratedDetail?.totalLeaveDays;
        if (_setupRequired &&
            value.leaveType == 'MONTHLY_AND_PRORATED' &&
            monthlyDays != null &&
            annualDays != null) {
          setState(() {
            _calcSplit = _CalcSplit(
              leaveType: value.leaveType,
              totalDays: days,
              monthlyDays: monthlyDays,
              annualDays: annualDays,
            );
            _monthlyTotalInput = trimNumber(monthlyDays, 2);
            _annualTotalInput = trimNumber(annualDays, 2);
            _calcLoading = false;
          });
          return;
        }
        setState(() {
          _totalInput = trimNumber(days, 2);
          _calcLoading = false;
        });
      case Failure(:final error):
        setState(() {
          _calcLoading = false;
          _calcError = error is ServerError
              ? error.message
              : '연차를 계산하지 못했어요. 직접 입력해 주세요.';
        });
    }
  }

  List<_ResetCardModel> _detailCards(LeaveAccrualList data, double avgHours) {
    final dayMin = dayMinutesOf(avgHours);
    return data.accruals.map((item) {
      final input = _accrualInputs[item.accrualId] ?? _AccrualInput();
      final t = _parseDays(input.total);
      final u = _parseDays(input.used);
      final rem = t != null && u != null ? round3(t - u) : null;
      return _ResetCardModel(
        key: '${item.accrualId}',
        label: item.leaveType.label,
        periodText:
            '${toDotDate(item.startDate)} ~ ${toDotDate(item.appliedEndDate)}',
        totalValue: input.total,
        usedValue: input.used,
        remainingText: rem == null ? '-' : '${trimNumber(rem, 2)}일',
        remainingNegative: rem != null && rem < 0,
        deductedText: item.deductedLeaveMinutes > 0
            ? '캘린더 일정 ${trimNumber(item.deductedLeaveMinutes / dayMin, 2)}일 포함'
            : null,
        onTotal: (v) {
          _updateAccrualInput(item.accrualId, total: v);
          if (_formError.isNotEmpty) setState(() => _formError = '');
        },
        onUsed: (v) {
          _updateAccrualInput(item.accrualId, used: v);
          if (_formError.isNotEmpty) setState(() => _formError = '');
        },
      );
    }).toList();
  }

  List<_ResetCardModel> _setupCards() {
    if (!_setupRequired || _splitLoading) return const [];
    if (_splitMode) {
      return [
        _setupCardDef(
          leaveType: LeaveType.monthly,
          label: '월차',
          totalValue: _monthlyTotalInput,
          usedValue: _monthlyUsedInput,
          onTotal: (v) => setState(() {
            _monthlyTotalInput = v;
            _calcError = '';
            _formError = '';
          }),
          onUsed: (v) => setState(() {
            _monthlyUsedInput = v;
            _formError = '';
          }),
        ),
        _setupCardDef(
          leaveType: LeaveType.annual,
          label: '연차',
          totalValue: _annualTotalInput,
          usedValue: _annualUsedInput,
          onTotal: (v) => setState(() {
            _annualTotalInput = v;
            _calcError = '';
            _formError = '';
          }),
          onUsed: (v) => setState(() {
            _annualUsedInput = v;
            _formError = '';
          }),
        ),
      ];
    }
    final noun = _singleNoun;
    return [
      _setupCardDef(
        leaveType: noun == '월차' ? LeaveType.monthly : LeaveType.annual,
        label: noun,
        totalValue: _totalInput,
        usedValue: _usedInput,
        onTotal: (v) => setState(() {
          _totalInput = v;
          _calcError = '';
          _formError = '';
        }),
        onUsed: (v) => setState(() {
          _usedInput = v;
          _formError = '';
        }),
      ),
    ];
  }

  String _validate(LeaveAccrualList data, double avgHours) {
    final accruals = data.accruals;
    final detailMode = !_setupRequired && accruals.isNotEmpty;
    if (detailMode) {
      for (final item in accruals) {
        final input = _accrualInputs[item.accrualId] ?? _AccrualInput();
        final t = _parseDays(input.total);
        final u = _parseDays(input.used);
        if (t == null || u == null) {
          return '발생분의 총 발생량과 사용한 양을 모두 입력해 주세요.';
        }
        final totalMin = daysToMinutesCeil(t, avgHours);
        final usedMin = daysToMinutesCeil(u, avgHours);
        if (usedMin < item.deductedLeaveMinutes) {
          return '캘린더에 등록된 연차 일정이 이미 ${_formatMinutesDays(item.deductedLeaveMinutes, avgHours)}일이라 그보다 적게는 못 해요.';
        }
        if (totalMin < usedMin) {
          return '총 발생량은 사용한 양보다 적을 수 없어요.';
        }
      }
      return '';
    }
    if (_splitMode) {
      final monthlyTotalDays = _parseDays(_monthlyTotalInput);
      final monthlyUsedDays = _parseDays(_monthlyUsedInput);
      final annualTotalDays = _parseDays(_annualTotalInput);
      final annualUsedDays = _parseDays(_annualUsedInput);
      if (monthlyTotalDays == null) return '월차 총 발생 일수를 입력해 주세요.';
      if (monthlyTotalDays <= 0) return '월차 총 발생 일수는 0일보다 크게 입력해 주세요.';
      if (monthlyUsedDays == null) return '월차 사용한 양을 입력해 주세요.';
      final monthlyTotalMin = daysToMinutesCeil(monthlyTotalDays, avgHours);
      final monthlyUsedMin = daysToMinutesCeil(monthlyUsedDays, avgHours);
      if (monthlyTotalMin < monthlyUsedMin) {
        return '월차는 사용한 양이 총 발생보다 많을 수 없어요.';
      }
      if (annualTotalDays == null) return '연차 총 발생 일수를 입력해 주세요.';
      if (annualTotalDays <= 0) return '연차 총 발생 일수는 0일보다 크게 입력해 주세요.';
      if (annualUsedDays == null) return '연차 사용한 양을 입력해 주세요.';
      final annualTotalMin = daysToMinutesCeil(annualTotalDays, avgHours);
      final annualUsedMin = daysToMinutesCeil(annualUsedDays, avgHours);
      if (annualTotalMin < annualUsedMin) {
        return '연차는 사용한 양이 총 발생보다 많을 수 없어요.';
      }
      if (monthlyUsedMin + annualUsedMin < data.deductedLeaveMinutes) {
        return '캘린더에 등록된 연차 일정이 이미 ${_formatMinutesDays(data.deductedLeaveMinutes, avgHours)}일이라 그보다 적게는 못 해요.';
      }
      return '';
    }
    final totalDays = _parseDays(_totalInput);
    final usedDays = _parseDays(_usedInput);
    final noun = _singleNoun;
    if (totalDays == null) return '총 발생 $noun를 입력해 주세요.';
    if (_setupRequired && totalDays <= 0) {
      return '총 발생 $noun는 0일보다 크게 입력해 주세요.';
    }
    if (usedDays == null) return '사용한 $noun를 입력해 주세요.';
    final totalMin = daysToMinutesCeil(totalDays, avgHours);
    final usedMin = daysToMinutesCeil(usedDays, avgHours);
    if (usedMin < data.deductedLeaveMinutes) {
      return '캘린더에 등록된 연차 일정이 이미 ${_formatMinutesDays(data.deductedLeaveMinutes, avgHours)}일이라 그보다 적게는 못 해요.';
    }
    if (totalMin < usedMin) {
      return '총 연차는 사용한 연차보다 적을 수 없어요.';
    }
    return '';
  }

  String _confirmMessage(LeaveAccrualList data, double avgHours) {
    final detailMode = !_setupRequired && data.accruals.isNotEmpty;
    final dayMin = dayMinutesOf(avgHours);
    String confirmLine;
    if (detailMode) {
      var totalMin = 0;
      var usedMin = 0;
      for (final item in data.accruals) {
        final input = _accrualInputs[item.accrualId] ?? _AccrualInput();
        totalMin += daysToMinutesCeil(_parseDays(input.total) ?? 0.0, avgHours);
        usedMin += daysToMinutesCeil(_parseDays(input.used) ?? 0.0, avgHours);
      }
      final remaining = totalMin - usedMin;
      confirmLine =
          '총 발생 ${trimNumber(totalMin / dayMin, 2)}일 · 사용 ${trimNumber(usedMin / dayMin, 2)}일 → 남은 연차 ${trimNumber(remaining / dayMin, 2)}일';
    } else {
      final monthlyTotalDays = _parseDays(_monthlyTotalInput) ?? 0;
      final monthlyUsedDays = _parseDays(_monthlyUsedInput) ?? 0;
      final annualTotalDays = _parseDays(_annualTotalInput) ?? 0;
      final annualUsedDays = _parseDays(_annualUsedInput) ?? 0;
      final totalMin = _splitMode
          ? daysToMinutesCeil(monthlyTotalDays, avgHours) +
                daysToMinutesCeil(annualTotalDays, avgHours)
          : daysToMinutesCeil(_parseDays(_totalInput) ?? 0.0, avgHours);
      final usedMin = _splitMode
          ? daysToMinutesCeil(monthlyUsedDays, avgHours) +
                daysToMinutesCeil(annualUsedDays, avgHours)
          : daysToMinutesCeil(_parseDays(_usedInput) ?? 0.0, avgHours);
      final breakdown = _splitMode
          ? '월차 ${trimNumber(monthlyTotalDays, 2)}일(사용 ${trimNumber(monthlyUsedDays, 2)}일) · 연차 ${trimNumber(annualTotalDays, 2)}일(사용 ${trimNumber(annualUsedDays, 2)}일)\n'
          : '';
      confirmLine =
          '$breakdown총 발생 ${trimNumber(totalMin / dayMin, 2)}일 · 사용 ${trimNumber(usedMin / dayMin, 2)}일 → 남은 연차 ${trimNumber((totalMin - usedMin) / dayMin, 2)}일';
    }
    final prefix = detailMode
        ? '발생분별로 입력한 총 발생량·사용한 양으로'
        : _splitMode
        ? '월차·연차로 입력한 총 발생량·사용한 양으로'
        : '총 연차·사용한 연차를 다시 입력하면';
    return '$prefix 지금 잔액과 기존 입력이 새 값으로 바뀌어요.\n\n$confirmLine';
  }

  LeaveBalanceResetRequest _buildSaveRequest(LeaveAccrualList data) {
    final detailMode = !_setupRequired && data.accruals.isNotEmpty;
    if (detailMode) {
      return LeaveBalanceResetRequest.byAccruals(
        data.accruals.map((item) {
          final input = _accrualInputs[item.accrualId] ?? _AccrualInput();
          return AccrualResetItem(
            accrualId: item.accrualId,
            totalLeave: _parseDays(input.total) ?? 0,
            usedLeave: _parseDays(input.used) ?? 0,
          );
        }).toList(),
      );
    }
    if (_splitMode) {
      return LeaveBalanceResetRequest.splitInitial(
        monthlyTotal: _parseDays(_monthlyTotalInput) ?? 0,
        monthlyUsed: _parseDays(_monthlyUsedInput) ?? 0,
        annualTotal: _parseDays(_annualTotalInput) ?? 0,
        annualUsed: _parseDays(_annualUsedInput) ?? 0,
      );
    }
    return LeaveBalanceResetRequest.total(
      totalLeave: _parseDays(_totalInput) ?? 0,
      usedLeave: _parseDays(_usedInput) ?? 0,
    );
  }

  /// 저장 실행 — 성공하면 '' , 실패하면 오류 문구
  Future<String> _doSave(LeaveAccrualList data) async {
    final result = await ref
        .read(resetLeaveBalanceUseCaseProvider)
        .execute(_buildSaveRequest(data));
    if (!mounted) return '';
    switch (result) {
      case Success(:final value):
        WebToast.show(
          context,
          '연차일수를 다시 설정했어요. 남은 연차 ${trimNumber(minutesToDays(value.remainingLeaveMinutes, value.avgDailyWorkHours), 2)}일',
        );
        return '';
      case Failure(:final error):
        return error is ServerError
            ? error.message
            : '연차일수를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.';
    }
  }

  Future<void> _handleSaveClick(LeaveAccrualList data, double avgHours) async {
    final err = _validate(data, avgHours);
    if (err.isNotEmpty) {
      _showError(err);
      return;
    }
    setState(() => _formError = '');
    var savingLocal = false;
    String? saveError;
    final confirmed = await showWebDialogFrame<bool>(
      context: context,
      barrierLabel: '연차일수를 다시 설정할까요?',
      panelBuilder: (dialogContext, handleClose) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return WebConfirmDialog(
              title: '연차일수를 다시 설정할까요?',
              message: _confirmMessage(data, avgHours),
              cancelLabel: '아니오',
              confirmLabel: '네',
              busy: savingLocal,
              onCancel: () {
                if (!savingLocal) Navigator.of(dialogContext).pop(false);
              },
              onConfirm: () async {
                if (savingLocal) return;
                setDialogState(() => savingLocal = true);
                if (mounted) setState(() => _saving = true);
                final errMsg = await _doSave(data);
                if (!mounted) return;
                setState(() => _saving = false);
                if (errMsg.isEmpty) {
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop(true);
                  }
                } else {
                  saveError = errMsg;
                  setDialogState(() => savingLocal = false);
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop(false);
                  }
                }
              },
            );
          },
        );
      },
    );
    if (!mounted) return;
    if (saveError != null) {
      _showError(saveError!);
      return;
    }
    if (confirmed == true) {
      widget.onSaved?.call();
      widget.onClose();
    }
  }

  void _closeModal() {
    if (_saving) return;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(calendarDataProvider);
    final data = state.accruals;
    final loadError = state.accrualsError;
    final loading = data == null && loadError.isEmpty;
    final avgHours = _avgHours(data);
    final detailMode = data != null && !_setupRequired && data.accruals.isNotEmpty;

    return WebModal(
      title: '연차일수 재설정',
      maxWidth: 560,
      dismissible: !_saving,
      onClose: _closeModal,
      footer: _buildFooter(data, loading),
      child: _buildBody(
        data: data,
        loadError: loadError,
        loading: loading,
        avgHours: avgHours,
        detailMode: detailMode,
      ),
    );
  }

  Widget _buildFooter(LeaveAccrualList? data, bool loading) {
    final disabled = _saving || loading || data == null || _splitLoading;
    final avgHours = _avgHours(data);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('reset-cancel'),
              onTap: _saving ? null : _closeModal,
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
                  '취소',
                  style: WebTypography.text(
                    size: 14,
                    weight: 700,
                    color: WebColors.gray,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 14,
          child: Semantics(
            button: true,
            enabled: !disabled,
            child: Opacity(
              opacity: disabled ? 0.6 : 1,
              child: InkWell(
                key: const ValueKey('reset-save'),
                onTap: disabled
                    ? null
                    : () => _handleSaveClick(data, avgHours),
                borderRadius: BorderRadius.circular(WebRadius.control),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: WebGradients.brand,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                    boxShadow: WebShadows.cta,
                  ),
                  child: _saving
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const WebSpinner(
                              size: 16,
                              trackColor: Color(0x66FFFFFF),
                              arcColor: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '저장 중…',
                              style: WebTypography.text(
                                size: 14,
                                weight: 800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          '저장',
                          style: WebTypography.text(
                            size: 14,
                            weight: 800,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody({
    required LeaveAccrualList? data,
    required String loadError,
    required bool loading,
    required double avgHours,
    required bool detailMode,
  }) {
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            const WebSpinner(size: 24),
            const SizedBox(height: 12),
            Text(
              '연차 발생 내역을 불러오고 있어요…',
              style: WebTypography.text(
                size: 13,
                weight: 700,
                color: WebColors.muted,
              ),
            ),
          ],
        ),
      );
    }
    if (data == null && loadError.isNotEmpty) {
      return WebErrorBanner(message: loadError, onRetry: _retryLoad);
    }
    if (data == null) return const SizedBox.shrink();

    final dayMin = dayMinutesOf(avgHours);
    final cards = detailMode
        ? _detailCards(data, avgHours)
        : _setupCards();

    // 합계 미리보기
    String? summaryTotal;
    String? summaryUsed;
    String? summaryRemaining;
    if (detailMode) {
      var totalMin = 0;
      var usedMin = 0;
      for (final item in data.accruals) {
        final input = _accrualInputs[item.accrualId] ?? _AccrualInput();
        totalMin += daysToMinutesCeil(_parseDays(input.total) ?? 0.0, avgHours);
        usedMin += daysToMinutesCeil(_parseDays(input.used) ?? 0.0, avgHours);
      }
      summaryTotal = trimNumber(totalMin / dayMin, 2);
      summaryUsed = trimNumber(usedMin / dayMin, 2);
      summaryRemaining = trimNumber((totalMin - usedMin) / dayMin, 2);
    } else if (_setupRequired && !_splitLoading) {
      if (_splitMode) {
        final mt = _parseDays(_monthlyTotalInput);
        final mu = _parseDays(_monthlyUsedInput);
        final at = _parseDays(_annualTotalInput);
        final au = _parseDays(_annualUsedInput);
        final total = mt == null || at == null ? null : round3(mt + at);
        final used = mu == null || au == null ? null : round3(mu + au);
        summaryTotal = total == null ? '-' : trimNumber(total, 2);
        summaryUsed = used == null ? '-' : trimNumber(used, 2);
        summaryRemaining = total != null && used != null
            ? trimNumber(round3(total - used), 2)
            : '-';
      } else {
        final t = _parseDays(_totalInput);
        final u = _parseDays(_usedInput);
        summaryTotal = t == null ? '-' : trimNumber(t, 2);
        summaryUsed = u == null ? '-' : trimNumber(u, 2);
        summaryRemaining = t != null && u != null
            ? trimNumber(round3(t - u), 2)
            : '-';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_formError.isNotEmpty) ...[
          WebErrorBanner(message: _formError),
          const SizedBox(height: 16),
        ],
        if (_setupRequired) ...[
          Container(
            key: const ValueKey('reset-setup-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: WebColors.brandSoft.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '연차일수가 아직 입력되지 않았어요',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _splitMode
                      ? '이번 연차 기간의 총 발생 월차·연차와 사용한 양을 입력해 주세요. 저장하면 바로 연차 잔액과 캘린더 연차 일정 등록이 활성화돼요.'
                      : '이번 연차 기간의 총 발생 연차와 사용한 연차를 입력해 주세요. 저장하면 바로 연차 잔액과 캘린더 연차 일정 등록이 활성화돼요.',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 500,
                    color: const Color(0xFF2C4A6B),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (!detailMode && _splitLoading) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const WebSpinner(size: 16),
                const SizedBox(width: 8),
                Text(
                  '연차 계산 결과를 불러오고 있어요…',
                  style: WebTypography.text(
                    size: 12,
                    weight: 700,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (!detailMode && !_splitLoading) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  '오늘 날짜 기준으로 계산한 값으로 채워 드려요. 반차·반반차는 0.5·0.25처럼 소수로 입력해 주세요.',
                  style: WebTypography.text(
                    size: 12,
                    weight: 700,
                    color: WebColors.muted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('reset-auto-calc'),
                  onTap: _calcLoading || _saving ? null : _runAutoCalc,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  child: Opacity(
                    opacity: _calcLoading ? 0.5 : 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                        border: Border.all(color: WebColors.brandLine),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_calcLoading)
                            const WebSpinner(size: 12)
                          else
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 12,
                              color: WebColors.brandDeep,
                            ),
                          const SizedBox(width: 4),
                          Text(
                            '계산기로 자동 계산',
                            style: WebTypography.text(
                              size: 11.5,
                              weight: 800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (cards.isNotEmpty) ...[
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _ResetAccrualCard(card: cards[i]),
          ],
          const SizedBox(height: 16),
        ],
        if (!detailMode && (_calcError.isNotEmpty || _calcSplitError.isNotEmpty)) ...[
          Text(
            _calcError.isNotEmpty ? _calcError : _calcSplitError,
            style: WebTypography.text(
              size: 11.5,
              weight: 600,
              color: WebColors.dangerText,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (summaryTotal != null &&
            summaryUsed != null &&
            summaryRemaining != null) ...[
          _ResetSummary(
            total: summaryTotal,
            used: summaryUsed,
            remaining: summaryRemaining,
          ),
          const SizedBox(height: 16),
        ],
        Text(
          '저장하면 지금 남은 연차와 사용 기록이 새 값으로 바뀌어요. 입사일·연차 산정 기준·근무 패턴 같은 정책 값은 바뀌지 않아요.',
          style: WebTypography.text(
            size: 11.5,
            weight: 500,
            color: WebColors.muted,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

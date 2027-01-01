import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/calendar_math.dart';
import '../../../domain/calendar/used_leave.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_accrual.dart';
import '../../../domain/entities/leave_yearly_balance.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_modal.dart';
import '../../../shared/widgets/web_number_field.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/providers.dart';

/// 「연차 도래 확인·입력」 모달을 띄운다(웹 `PendingAccrualModal.tsx` 1:1).
///
/// · [onConfirmed] — 확정 성공(item, balance). 부모가 목록에서 빼고 대시보드·발생분·`/users/me` 를 갱신한다.
/// · [onDismiss] — 「나중에 입력하기」·X·바깥 클릭·Esc. 저장하지 않고 이 화면 상태에서만 닫는다.
Future<void> showPendingAccrualModal(
  BuildContext context, {
  required PendingAccrualItem item,
  required int pendingCount,
  required double? avgDailyWorkHours,
  required void Function(PendingAccrualItem item, LeaveYearlyBalance balance)
  onConfirmed,
  required VoidCallback onDismiss,
}) async {
  var confirmed = false;
  await showWebDialogFrame<void>(
    context: context,
    barrierLabel: '이번 연도 연차가 발생했어요!',
    dismissResult: null,
    panelBuilder: (dialogContext, handleClose) {
      return PendingAccrualModal(
        item: item,
        pendingCount: pendingCount,
        avgDailyWorkHours: avgDailyWorkHours,
        onClose: handleClose,
        onConfirmed: (confirmedItem, balance) {
          confirmed = true;
          Navigator.of(dialogContext).pop();
          onConfirmed(confirmedItem, balance);
        },
      );
    },
  );
  if (!confirmed) onDismiss();
}

class PendingAccrualModal extends ConsumerStatefulWidget {
  final PendingAccrualItem item;
  final int pendingCount;
  final double? avgDailyWorkHours;
  final VoidCallback onClose;
  final void Function(PendingAccrualItem item, LeaveYearlyBalance balance)
  onConfirmed;

  const PendingAccrualModal({
    super.key,
    required this.item,
    required this.pendingCount,
    this.avgDailyWorkHours,
    required this.onClose,
    required this.onConfirmed,
  });

  @override
  ConsumerState<PendingAccrualModal> createState() =>
      _PendingAccrualModalState();
}

class _PendingAccrualModalState extends ConsumerState<PendingAccrualModal> {
  String _daysInput = '';
  String _error = '';
  bool _saving = false;
  String? _pendingMode; // 'calculated' | 'manual' | null

  double get _avgHours => effectiveDayWorkHours(
    widget.item.avgDailyWorkHours ?? widget.avgDailyWorkHours,
  );

  @override
  void didUpdateWidget(covariant PendingAccrualModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.accrualId != widget.item.accrualId) {
      setState(() {
        _daysInput = '';
        _error = '';
        _pendingMode = null;
      });
    }
  }

  int get _calculatedMinutes {
    final item = widget.item;
    if (item.calculatedMinutes >= 0) return item.calculatedMinutes;
    return daysToMinutesCeil(item.calculatedDays, _avgHours);
  }

  double get _calculatedDays {
    if (widget.item.calculatedDays.isFinite) return widget.item.calculatedDays;
    return minutesToDays(_calculatedMinutes, _avgHours);
  }

  int get _deductedMinutes => math.max(0, widget.item.deductedLeaveMinutes);

  DateTime _parseDate(String value) => parseLocalDateTime('${value}T00:00:00');

  Future<void> _save(double actualDays, String mode) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _pendingMode = mode;
      _error = '';
    });
    final result = await ref
        .read(confirmPendingAccrualUseCaseProvider)
        .execute(accrualId: widget.item.accrualId, actualDays: actualDays);
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        final remainingDays = trimNumber(
          minutesToDays(
            value.remainingLeaveMinutes,
            value.avgDailyWorkHours > 0 ? value.avgDailyWorkHours : _avgHours,
          ),
          2,
        );
        WebToast.show(
          context,
          '연차 ${trimNumber(actualDays, 3)}일로 확정했어요. 남은 연차 $remainingDays일',
        );
        setState(() {
          _saving = false;
          _pendingMode = null;
        });
        widget.onConfirmed(widget.item, value);
      case Failure(:final error):
        setState(() {
          _saving = false;
          _pendingMode = null;
          _error = error is ServerError
              ? error.message
              : '연차를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.';
        });
    }
  }

  void _confirmWithCalculated() => _save(_calculatedDays, 'calculated');

  void _confirmWithManual(_ParsedDays parsed) {
    if (!parsed.entered || parsed.days == null) {
      setState(() => _error = '실제로 받으신 연차 일수를 입력해 주세요.');
      return;
    }
    if (parsed.error.isNotEmpty) {
      setState(() => _error = parsed.error);
      return;
    }
    _save(parsed.days!, 'manual');
  }

  _ParsedDays _parseInput(String rawInput, String deductedDaysText) {
    final raw = rawInput.trim();
    if (raw.isEmpty || raw == '.') {
      return const _ParsedDays(entered: false, days: null, minutes: 0, error: '');
    }
    final n = double.tryParse(raw);
    if (n == null || !n.isFinite || n < 0) {
      return const _ParsedDays(
        entered: true,
        days: null,
        minutes: 0,
        error: '연차 일수를 다시 확인해 주세요.',
      );
    }
    final days = round3(n);
    final minutes = daysToMinutesCeil(days, _avgHours);
    if (minutes < _deductedMinutes) {
      return _ParsedDays(
        entered: true,
        days: days,
        minutes: minutes,
        error:
            '캘린더에 등록된 연차 일정이 이미 $deductedDaysText일이라 그보다 적게는 못 해요.',
      );
    }
    return _ParsedDays(
      entered: true,
      days: days,
      minutes: minutes,
      error: '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final avgHours = _avgHours;
    final calculatedDays = _calculatedDays;
    final calculatedDaysText = trimNumber(calculatedDays, 3);
    final calculatedMinutes = _calculatedMinutes;
    final deductedMinutes = _deductedMinutes;
    final deductedDaysText = trimNumber(
      minutesToDays(deductedMinutes, avgHours),
      2,
    );
    final periodText =
        '${toDotDate(item.startDate)} ~ ${toDotDate(item.endDate)}';
    final serviceText = item.serviceYears != null
        ? '근속 ${item.serviceYears}년 차'
        : null;
    final parsed = _parseInput(_daysInput, deductedDaysText);
    final manualDaysText = parsed.days == null
        ? ''
        : trimNumber(parsed.days!, 3);
    final manualHoursText = parsed.days == null
        ? ''
        : formatTotalHoursText(parsed.minutes);
    final manualIsSameAsCalculated =
        parsed.days != null && (parsed.days! - calculatedDays).abs() < 0.0005;

    // 기간 표시에 쓰는 날짜(연도 포함) — startDate/endDate 는 YYYY-MM-DD
    final periodStart = _parseDate(item.startDate);
    final periodEnd = _parseDate(item.endDate);
    final periodLabel = periodText.isNotEmpty
        ? periodText
        : '${toDotDate(toYmd(periodStart))} ~ ${toDotDate(toYmd(periodEnd))}';

    return WebModal(
      titleWidget: Row(
        children: [
          const Icon(
            Icons.celebration_rounded,
            size: 17,
            color: WebColors.brandDeep,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '이번 연도 연차가 발생했어요!',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WebTypography.modalTitle(),
            ),
          ),
        ],
      ),
      maxWidth: 480,
      dismissible: !_saving,
      onClose: widget.onClose,
      footer: SizedBox(
        width: double.infinity,
        child: Semantics(
          button: true,
          child: InkWell(
            key: const ValueKey('pending-dismiss'),
            onTap: _saving ? null : widget.onClose,
            borderRadius: BorderRadius.circular(WebRadius.control),
            child: Opacity(
              opacity: _saving ? 0.5 : 1,
              child: Container(
                height: 44,
                alignment: Alignment.center,
                child: Text(
                  '나중에 입력하기',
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.pendingCount > 1) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: WebColors.brandSoft,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.date_range_rounded,
                      size: 14,
                      color: WebColors.brandDeep,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '확인할 연차 ${widget.pendingCount}건 중 먼저 도래한 1건이에요',
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          // 기간 표시
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: WebColors.brandSoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.brandLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  periodLabel,
                  style: WebTypography.text(
                    size: 16,
                    weight: 900,
                    color: WebColors.ink,
                    letterSpacing: -0.32,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '새 연차 기간',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 700,
                        color: WebColors.gray,
                      ),
                    ),
                    if (serviceText != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '·',
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 700,
                          color: const Color(0xFFC4CAD2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        serviceText,
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 700,
                          color: WebColors.gray,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 계산기 예상치
          Column(
            children: [
              Text(
                '연차 계산기 기준으로는',
                style: WebTypography.text(
                  size: 13.5,
                  weight: 600,
                  color: WebColors.gray,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    calculatedDaysText,
                    style: WebTypography.text(
                      size: 34,
                      weight: 900,
                      color: WebColors.brandDeep,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '일',
                    style: WebTypography.text(
                      size: 18,
                      weight: 800,
                      color: WebColors.brandDeep,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '하루 평균 ${trimNumber(avgHours, 2)}시간 기준 · ${formatTotalHoursText(calculatedMinutes)} 발생',
                textAlign: TextAlign.center,
                style: WebTypography.text(
                  size: 11.5,
                  weight: 600,
                  color: WebColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '회사에서 실제로 받으신 연차는 몇 일인가요?',
            textAlign: TextAlign.center,
            style: WebTypography.text(
              size: 13.5,
              weight: 700,
              color: WebColors.ink,
              height: 1.45,
            ),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 14),
            WebErrorBanner(message: _error),
          ],
          const SizedBox(height: 14),
          // 그대로 확정
          Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('pending-confirm-calculated'),
              onTap: _saving ? null : _confirmWithCalculated,
              borderRadius: BorderRadius.circular(WebRadius.control),
              child: Opacity(
                opacity: _saving ? 0.6 : 1,
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: WebGradients.brand,
                    borderRadius: BorderRadius.circular(WebRadius.control),
                    boxShadow: WebShadows.cta,
                  ),
                  child: _saving && _pendingMode == 'calculated'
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
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '계산기 예상 $calculatedDaysText일로 확정',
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
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Divider(color: Color(0xFFEEF1F4), height: 1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '또는 실제 받은 일수를 직접 입력',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 700,
                    color: const Color(0xFF99A3B0),
                  ),
                ),
              ),
              const Expanded(
                child: Divider(color: Color(0xFFEEF1F4), height: 1),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 직접 입력
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: WebNumberField(
                  value: _daysInput,
                  onChange: (v) {
                    setState(() {
                      _daysInput = v;
                      _error = '';
                    });
                  },
                  placeholder: '예: $calculatedDaysText',
                  suffix: '일',
                  allowDecimal: true,
                  height: 48,
                  semanticLabel: '회사에서 실제로 받은 연차 일수',
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('pending-confirm-manual'),
                  onTap: _saving || !parsed.entered
                      ? null
                      : () => _confirmWithManual(parsed),
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(WebRadius.control),
                      border: Border.all(
                        color: _saving || !parsed.entered
                            ? WebColors.line
                            : WebColors.brandDeep,
                      ),
                    ),
                    child: _saving && _pendingMode == 'manual'
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const WebSpinner(size: 16),
                              const SizedBox(width: 6),
                              Text(
                                '저장 중…',
                                style: WebTypography.text(
                                  size: 14,
                                  weight: 800,
                                  color: WebColors.brandDeep,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            '저장',
                            style: WebTypography.text(
                              size: 14,
                              weight: 800,
                              color: _saving || !parsed.entered
                                  ? const Color(0xFF99A3B0)
                                  : WebColors.brandDeep,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '반차·반반차는 0.25 · 0.5처럼 소수로 입력해 주세요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 600,
              color: WebColors.muted,
            ),
          ),
          if (parsed.entered && parsed.error.isEmpty) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$manualDaysText일',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '=',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 600,
                    color: WebColors.mutedLight,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  manualHoursText,
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '(하루 평균 ${trimNumber(avgHours, 2)}시간 기준)',
                    style: WebTypography.text(
                      size: 11,
                      weight: 600,
                      color: WebColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (parsed.entered && parsed.error.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: WebColors.dangerText,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    parsed.error,
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 600,
                      color: WebColors.dangerText,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (deductedMinutes > 0 && parsed.error.isEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: WebColors.brandSoft.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(WebRadius.small),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 14,
                      color: WebColors.brandDeep,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '캘린더에 등록된 연차 일정이 이미 $deductedDaysText일 있어 그보다 적게는 입력할 수 없어요.',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 500,
                        color: const Color(0xFF2C4A6B),
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (manualIsSameAsCalculated) ...[
            const SizedBox(height: 4),
            Text(
              '계산기 예상치($calculatedDaysText일)와 같은 값이에요. 「계산기 예상 $calculatedDaysText일로 확정」을 눌러도 돼요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ParsedDays {
  final bool entered;
  final double? days;
  final int minutes;
  final String error;

  const _ParsedDays({
    required this.entered,
    required this.days,
    required this.minutes,
    required this.error,
  });
}

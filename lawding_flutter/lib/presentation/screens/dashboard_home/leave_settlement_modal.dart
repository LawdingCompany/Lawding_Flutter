import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_settlement.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_mini_calendar.dart';
import '../../../shared/widgets/web_modal.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../providers/calendar_data_controller.dart';
import '../../providers/phase4_providers.dart';

/// 「퇴사할 때 내 연차수당 챙기기」 모달을 띄운다(웹 `LeaveSettlementModal.tsx` 1:1).
Future<void> showLeaveSettlementModal(
  BuildContext context, {
  DateTime? initialToday,
}) {
  return showWebDialogFrame<void>(
    context: context,
    barrierLabel: '퇴사할 때 내 연차수당 챙기기',
    panelBuilder: (dialogContext, handleClose) => LeaveSettlementModal(
      onClose: handleClose,
      initialToday: initialToday,
    ),
  );
}

const int _minYear = 1950;

String _formatDigits(String digits) {
  if (digits.length <= 4) return digits;
  if (digits.length <= 6) {
    return '${digits.substring(0, 4)}.${digits.substring(4)}';
  }
  return '${digits.substring(0, 4)}.${digits.substring(4, 6)}.${digits.substring(6, 8)}';
}

class _DigitsResult {
  final DateTime? date;
  final String error;

  const _DigitsResult(this.date, this.error);
}

_DigitsResult _evaluateDigits(
  String digits,
  DateTime? minDate,
  DateTime? maxDate,
) {
  if (digits.isEmpty) return const _DigitsResult(null, '');
  if (digits.length < 8) return const _DigitsResult(null, '');
  final year = int.tryParse(digits.substring(0, 4)) ?? 0;
  final month = int.tryParse(digits.substring(4, 6)) ?? 0;
  final day = int.tryParse(digits.substring(6, 8)) ?? 0;
  if (year < _minYear) {
    return const _DigitsResult(
      null,
      '퇴사(예정)일은 $_minYear년 이후 날짜로 입력해 주세요.',
    );
  }
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return const _DigitsResult(null, '존재하지 않는 날짜예요. 다시 확인해 주세요.');
  }
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return const _DigitsResult(null, '존재하지 않는 날짜예요. 다시 확인해 주세요.');
  }
  if (minDate != null) {
    final minDay = DateTime(minDate.year, minDate.month, minDate.day);
    if (date.isBefore(minDay)) {
      return _DigitsResult(
        null,
        '퇴사(예정)일은 입사일(${toDotDate(toYmd(minDate))}) 이후 날짜여야 해요.',
      );
    }
  }
  if (maxDate != null) {
    final maxDay = DateTime(maxDate.year, maxDate.month, maxDate.day);
    if (date.isAfter(maxDay)) {
      return const _DigitsResult(null, '퇴사(예정)일은 입사일로부터 50년 이내로 골라 주세요.');
    }
  }
  return _DigitsResult(date, '');
}

const Map<String, String> _kindShort = {
  'MONTHLY': '월차',
  'PRORATED': '비례',
  'ANNUAL': '연차',
};

/// 발생 내역을 "월차 11일 · 비례 7.57일 · 연차 15일" 요약으로
String summarizeSettlementItems(List<LeaveSettlementItem> items) {
  final sums = <String, double>{};
  for (final item in items) {
    sums[item.kind] = (sums[item.kind] ?? 0) + item.days;
  }
  final order = ['MONTHLY', 'PRORATED', 'ANNUAL'];
  final parts = <String>[];
  for (final kind in order) {
    final sum = sums[kind] ?? 0;
    if (sum > 0) parts.add('${_kindShort[kind]} ${trimNumber(sum, 2)}일');
  }
  return parts.isNotEmpty ? parts.join(' · ') : '발생 연차 없음';
}

String _fmtDays(double days) => '${trimNumber(days, 2)}일';

class LeaveSettlementModal extends ConsumerStatefulWidget {
  final VoidCallback onClose;

  /// 테스트 결정성을 위한 오늘 날짜 주입
  final DateTime? initialToday;

  const LeaveSettlementModal({
    super.key,
    required this.onClose,
    this.initialToday,
  });

  @override
  ConsumerState<LeaveSettlementModal> createState() =>
      _LeaveSettlementModalState();
}

class _LeaveSettlementModalState extends ConsumerState<LeaveSettlementModal> {
  late final DateTime _today;
  final TextEditingController _dateController = TextEditingController();
  final FocusNode _dateFocus = FocusNode();
  late DateTime? _value;
  String _digits = '';
  bool _touched = false;
  bool _showCalendar = false;
  bool _showLawGuide = false;
  String? _tab; // null 이면 내 설정 기준(policyBasis) 탭을 따라간다

  LeaveSettlement? _data;
  bool _loading = false;
  String _error = '';
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    final now = widget.initialToday ?? DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _value = _today;
    _digits = toYmd(_today).replaceAll('-', '');
    _dateController.text = _formatDigits(_digits);
    _dateFocus.addListener(_onFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(_today);
    });
  }

  void _onFocusChanged() {
    if (!_dateFocus.hasFocus && _touched == false && mounted) {
      setState(() => _touched = true);
    }
  }

  @override
  void dispose() {
    _dateFocus.removeListener(_onFocusChanged);
    _dateFocus.dispose();
    _dateController.dispose();
    super.dispose();
  }

  DateTime? get _hireDate {
    final policy = ref.read(calendarDataProvider).me?.leavePolicy;
    if (policy == null) return null;
    return parseYmd(policy.hireDate);
  }

  DateTime? get _maxDate {
    final hire = _hireDate;
    if (hire == null) return null;
    return DateTime(hire.year + 50, hire.month, hire.day);
  }

  Future<void> _load(DateTime date) async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = '';
    });
    final result = await ref
        .read(leaveSettlementRepositoryProvider)
        .get(resignDate: toYmd(date));
    if (!mounted || seq != _requestSeq) return;
    switch (result) {
      case Success(:final value):
        setState(() {
          _data = value;
          _loading = false;
        });
      case Failure(:final error):
        setState(() {
          _data = null;
          _loading = false;
          _error = error is ServerError
              ? error.message
              : '퇴사 정산을 계산하지 못했어요. 잠시 후 다시 시도해 주세요.';
        });
    }
  }

  void _handleText(String raw) {
    final nextDigits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final limited = nextDigits.length > 8
        ? nextDigits.substring(0, 8)
        : nextDigits;
    final formatted = _formatDigits(limited);
    if (_dateController.text != formatted) {
      _dateController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    final next = _evaluateDigits(limited, _hireDate, _maxDate);
    final nextDate = next.date;
    setState(() {
      _digits = limited;
      _value = nextDate;
    });
    if (nextDate != null) _load(nextDate);
  }

  void _handlePick(DateTime date) {
    final picked = DateTime(date.year, date.month, date.day);
    final digits = toYmd(picked).replaceAll('-', '');
    final formatted = _formatDigits(digits);
    _dateController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    setState(() {
      _value = picked;
      _digits = digits;
      _touched = false;
      _showCalendar = false;
    });
    _load(picked);
  }

  @override
  Widget build(BuildContext context) {
    final hireDate = _hireDate;
    final maxDate = _maxDate;
    final evaluated = _evaluateDigits(_digits, hireDate, maxDate);
    final dateError =
        evaluated.error.isNotEmpty
            ? evaluated.error
            : (_digits.isNotEmpty && _digits.length < 8 && _touched)
            ? '퇴사(예정)일을 8자리(연·월·일)로 모두 입력해 주세요. 예: 2027.01.31'
            : _value == null
            ? '퇴사(예정)일을 입력해 주세요.'
            : '';

    return WebModal(
      title: '퇴사할 때 내 연차수당 챙기기',
      maxWidth: 640,
      onClose: widget.onClose,
      footer: _buildFooter(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          return _buildBody(compact: compact, dateError: dateError);
        },
      ),
    );
  }

  Widget _buildFooter() {
    return Row(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.shield_outlined,
                  size: 14,
                  color: WebColors.brandSky,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '참고용 계산이에요. 실제 회원 탈퇴와는 무관하고 계정은 그대로 유지돼요.',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 500,
                    color: WebColors.muted,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          button: true,
          child: InkWell(
            key: const ValueKey('settlement-close'),
            onTap: widget.onClose,
            borderRadius: BorderRadius.circular(WebRadius.control),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
              ),
              child: Text(
                '닫기',
                style: WebTypography.text(
                  size: 13.5,
                  weight: 700,
                  color: WebColors.gray,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBody({required bool compact, required String dateError}) {
    final hireDate = _hireDate;
    final maxDate = _maxDate;
    final data = _data;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 퇴사(예정)일 선택 — 모바일 카드, 넓으면 한 줄 폼
        Container(
          padding: EdgeInsets.all(compact ? 14 : 0),
          decoration: compact
              ? BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  border: Border.all(color: WebColors.line),
                )
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                Text(
                  '퇴사(예정)일',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!compact) ...[
                    SizedBox(
                      width: 86,
                      child: Text(
                        '퇴사(예정)일',
                        style: WebTypography.text(
                          size: 12.5,
                          weight: 800,
                          color: WebColors.inkSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Stack(
                      alignment: Alignment.centerRight,
                      children: [
                        Container(
                          height: compact ? 48 : 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(
                              compact ? WebRadius.control : WebRadius.small,
                            ),
                          ),
                          child: TextField(
                            key: const ValueKey('settlement-resign-input'),
                            controller: _dateController,
                            focusNode: _dateFocus,
                            keyboardType: TextInputType.number,
                            inputFormatters: const <TextInputFormatter>[],
                            maxLength: 10,
                            onChanged: _handleText,
                            style: WebTypography.text(
                              size: 15,
                              weight: 800,
                              color: WebColors.ink,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                            cursorColor: WebColors.brandDeep,
                            decoration: InputDecoration(
                              counterText: '',
                              isDense: true,
                              contentPadding: const EdgeInsets.only(
                                left: 14,
                                right: 50,
                                top: 12,
                                bottom: 12,
                              ),
                              hintText: '예: 2027.01.31',
                              hintStyle: WebTypography.text(
                                size: 15,
                                weight: 600,
                                color: const Color(0xFF99A3B0),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  compact ? WebRadius.control : WebRadius.small,
                                ),
                                borderSide: BorderSide(
                                  color: dateError.isNotEmpty
                                      ? WebColors.danger
                                      : _showCalendar
                                      ? WebColors.brandDeep
                                      : WebColors.line,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  compact ? WebRadius.control : WebRadius.small,
                                ),
                                borderSide: BorderSide(
                                  color: dateError.isNotEmpty
                                      ? WebColors.danger
                                      : WebColors.brandDeep,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 6,
                          child: Semantics(
                            button: true,
                            label: _showCalendar ? '달력 닫기' : '달력에서 퇴사(예정)일 고르기',
                            child: InkWell(
                              key: const ValueKey('settlement-calendar-toggle'),
                              onTap: () =>
                                  setState(() => _showCalendar = !_showCalendar),
                              borderRadius: BorderRadius.circular(WebRadius.small),
                              child: Container(
                                width: 36,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _showCalendar
                                      ? WebColors.brandSoft
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    WebRadius.small,
                                  ),
                                ),
                                child: Icon(
                                  Icons.calendar_today_rounded,
                                  size: 18,
                                  color: _showCalendar
                                      ? WebColors.brandDeep
                                      : WebColors.brandSky,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!compact) const SizedBox(width: 10),
                  if (compact) const SizedBox(width: 10),
                  Semantics(
                    button: true,
                    child: InkWell(
                      key: const ValueKey('settlement-today'),
                      onTap: () => _handlePick(_today),
                      borderRadius: BorderRadius.circular(
                        compact ? WebRadius.control : WebRadius.small,
                      ),
                      child: Container(
                        height: compact ? 48 : 44,
                        width: compact ? 84 : null,
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 0 : 16,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(
                            compact ? WebRadius.control : WebRadius.small,
                          ),
                          border: Border.all(color: WebColors.brandLine),
                        ),
                        child: Text(
                          '오늘로',
                          style: WebTypography.text(
                            size: 12.5,
                            weight: 800,
                            color: WebColors.brandDeep,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.only(left: compact ? 0 : 96),
                child: dateError.isNotEmpty
                    ? Text(
                        dateError,
                        key: const ValueKey('settlement-date-error'),
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 600,
                          color: WebColors.dangerText,
                        ),
                      )
                    : Text(
                        '이 날짜까지 발생한 연차를 입사일 기준과 회계연도 기준으로 각각 계산해 비교해요.'
                        '${hireDate != null ? ' 입사일 ${toDotDate(toYmd(hireDate))}' : ''}',
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 500,
                          color: WebColors.muted,
                          height: 1.4,
                        ),
                      ),
              ),
              if (_showCalendar && _value != null) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: EdgeInsets.only(left: compact ? 0 : 96),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(WebRadius.control),
                      border: Border.all(color: WebColors.line),
                    ),
                    child: WebMiniCalendar(
                      value: _value,
                      minDate: hireDate,
                      maxDate: maxDate,
                      onSelect: _handlePick,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_loading && data == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            decoration: BoxDecoration(
              color: WebColors.field,
              borderRadius: BorderRadius.circular(WebRadius.control),
            ),
            child: Column(
              children: [
                const WebSpinner(size: 24),
                const SizedBox(height: 10),
                Text(
                  '퇴사 정산을 계산하고 있어요…',
                  style: WebTypography.text(
                    size: 13,
                    weight: 700,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
        if (_error.isNotEmpty) ...[
          WebErrorBanner(
            message: _error,
            onRetry: _value != null ? () => _load(_value!) : null,
          ),
          const SizedBox(height: 8),
        ],
        if (data != null)
          Opacity(
            opacity: _loading ? 0.6 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSummarySection(data, compact: compact),
                const SizedBox(height: 16),
                _buildGapStrip(data.gapDays),
                const SizedBox(height: 16),
                _buildBreakdownSection(data),
                const SizedBox(height: 16),
                _buildWarningBox(),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSummarySection(
    LeaveSettlement data, {
    required bool compact,
  }) {
    final hireSummary = summarizeSettlementItems(data.hireDateBreakdown);
    final fiscalSummary = summarizeSettlementItems(data.fiscalYearBreakdown);
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryCard(
            tone: _SummaryTone.hire,
            title: '입사일 기준',
            note: '입사일 ${toDotDate(data.hireDate)} 기준',
            days: data.hireDateTotalDays,
            summary: hireSummary,
            current: data.policyBasis == 'HIRE_DATE',
          ),
          const SizedBox(height: 10),
          _SummaryCard(
            tone: _SummaryTone.fiscal,
            title: '회계연도 기준',
            note: '${data.fiscalYearStartMonth}월 1일 시작',
            days: data.fiscalYearTotalDays,
            summary: fiscalSummary,
            current: data.policyBasis == 'FISCAL_YEAR',
          ),
        ],
      );
    }
    return _CompareTable(
      hireDate: data.hireDate,
      fiscalYearStartMonth: data.fiscalYearStartMonth,
      hireDays: data.hireDateTotalDays,
      fiscalDays: data.fiscalYearTotalDays,
      hireSummary: hireSummary,
      fiscalSummary: fiscalSummary,
      policyBasis: data.policyBasis,
    );
  }

  Widget _buildGapStrip(double gap) {
    final Color bg;
    final Color stripe;
    final Color accent;
    if (gap == 0) {
      bg = WebColors.chipBg;
      stripe = const Color(0xFFB0B8C1);
      accent = WebColors.ink;
    } else if (gap > 0) {
      bg = WebColors.brandSoft;
      stripe = WebColors.brandDeep;
      accent = WebColors.brandDeep;
    } else {
      bg = const Color(0xFFE7F8F0);
      stripe = const Color(0xFF0E8A5F);
      accent = const Color(0xFF0E8A5F);
    }
    final basisLabel = gap > 0 ? '입사일 기준' : '회계연도 기준';
    final diffText =
        '${gap > 0 ? '+' : ''}${trimNumber(gap, 2)}일';

    return ClipRRect(
      borderRadius: BorderRadius.circular(WebRadius.control),
      child: Container(
        color: bg,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: stripe),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: gap == 0
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '두 기준이 같아요',
                                    style: WebTypography.text(
                                      size: 14.5,
                                      weight: 900,
                                      color: WebColors.ink,
                                      letterSpacing: -0.29,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '어느 기준으로 계산해도 발생 연차가 같아요.',
                                    style: WebTypography.text(
                                      size: 11.5,
                                      weight: 600,
                                      color: WebColors.gray,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '$basisLabel이 ',
                                          style: WebTypography.text(
                                            size: 14.5,
                                            weight: 900,
                                            color: accent,
                                            letterSpacing: -0.29,
                                          ),
                                        ),
                                        TextSpan(
                                          text:
                                              '${trimNumber(gap.abs(), 2)}일',
                                          style: WebTypography.text(
                                            size: 17.5,
                                            weight: 900,
                                            color: accent,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        TextSpan(
                                          text: ' 더 많아요',
                                          style: WebTypography.text(
                                            size: 14.5,
                                            weight: 900,
                                            color: accent,
                                            letterSpacing: -0.29,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '퇴사 시 회사 기준과 비교해 보세요!',
                                    style: WebTypography.text(
                                      size: 11.5,
                                      weight: 600,
                                      color: WebColors.gray,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '차이',
                            style: WebTypography.text(
                              size: 10.5,
                              weight: 700,
                              color: WebColors.muted,
                            ),
                          ),
                          Text(
                            diffText,
                            style: WebTypography.text(
                              size: 16.5,
                              weight: 900,
                              color: gap == 0 ? WebColors.ink : accent,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBreakdownSection(LeaveSettlement data) {
    final policyTab = data.policyBasis == 'FISCAL_YEAR' ? 'fiscal' : 'hire';
    final activeTab = _tab ?? policyTab;
    final items = activeTab == 'hire'
        ? data.hireDateBreakdown
        : data.fiscalYearBreakdown;
    final total = activeTab == 'hire'
        ? data.hireDateTotalDays
        : data.fiscalYearTotalDays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: WebColors.chipBg,
            borderRadius: BorderRadius.circular(WebRadius.control),
          ),
          child: Row(
            children: [
              Expanded(
                child: _BasisTabButton(
                  key: const ValueKey('settlement-tab-hire'),
                  label: '입사일 기준 발생 내역',
                  active: activeTab == 'hire',
                  isPolicy: policyTab == 'hire',
                  onTap: () => setState(() => _tab = 'hire'),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _BasisTabButton(
                  key: const ValueKey('settlement-tab-fiscal'),
                  label: '회계연도 기준 발생 내역',
                  active: activeTab == 'fiscal',
                  isPolicy: policyTab == 'fiscal',
                  onTap: () => setState(() => _tab = 'fiscal'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(color: WebColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: WebColors.cellOutOfMonth,
                      borderRadius: BorderRadius.circular(WebRadius.small),
                      border: Border.all(color: WebColors.line),
                    ),
                    child: Text(
                      '아직 발생한 연차가 없어요',
                      style: WebTypography.text(
                        size: 12,
                        weight: 600,
                        color: WebColors.mutedLight,
                      ),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 252),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          _SettlementItemRow(
                            item: items[i],
                            showBottomBorder: i < items.length - 1,
                            dotColor: activeTab == 'hire'
                                ? WebColors.brandDeep
                                : const Color(0xFF0E8A5F),
                          ),
                      ],
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: const BoxDecoration(
                  color: WebColors.cellOutOfMonth,
                  border: Border(top: BorderSide(color: WebColors.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '합계',
                        style: WebTypography.text(
                          size: 12,
                          weight: 800,
                          color: WebColors.gray,
                        ),
                      ),
                    ),
                    Text(
                      _fmtDays(total),
                      style: WebTypography.text(
                        size: 15,
                        weight: 900,
                        color: WebColors.brandDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWarningBox() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EC),
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: const Color(0xFFFFE0B2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: Color(0xFF8A5300),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '실제 연차수당은 사내 취업규칙, 미사용일 수 등에 따라 달라질 수 있어요. 법적으로 발생한 연차에 대해서만 반영하고 기타 회사의 약정휴일 등은 반영하지 않았습니다.',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 600,
                    color: const Color(0xFF8A5300),
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('settlement-law-guide-toggle'),
              onTap: () => setState(() => _showLawGuide = !_showLawGuide),
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  border: Border.all(color: const Color(0xFFFFD59E)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _showLawGuide ? '접기' : '행정해석 포함 자세히 보기',
                      style: WebTypography.text(
                        size: 11,
                        weight: 800,
                        color: const Color(0xFF8A5300),
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _showLawGuide ? 0.5 : 0,
                      duration: WebDurations.fadeUp,
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 14,
                        color: Color(0xFF8A5300),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_showLawGuide) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.only(top: 8),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFFFE0B2))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final para in const [
                    '연차유급휴가는 입사일을 기준으로 산정하는 것이 원칙이지만, 노무관리의 편의상 회계연도를 기준으로 부여할 수도 있어요.',
                    '회계연도 기준으로 연차유급휴가를 부여하는 경우, 퇴직 시 입사일 기준과 회계연도 기준으로 산정한 연차유급휴가일수를 비교하여 근로자에게 유리한 기준을 적용하는 것이 원칙이에요.',
                    '다만, 취업규칙이나 근로계약서 등에 퇴직 시 입사일을 기준으로 재산정한다는 별도의 규정이 있다면, 근로자에게 유리한지 여부와 관계없이 입사일을 기준으로 재산정하여 정산할 수 있어요.',
                    '따라서 입사일 기준으로 산정한 연차유급휴가일수가 더 많다면 부족분을 추가로 지급해야 하고, 반대로 입사일 기준으로 산정한 일수보다 이미 사용한 연차유급휴가일수가 더 많다면 초과 사용분에 대해 정산할 수 있어요.',
                    '※ 관련 행정해석: 근기 68207-620(2003.5.23.), 임금근로시간정책팀-489(2008.2.28.), 근로기준과-5802(2009.12.31.)',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        para,
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 500,
                          color: const Color(0xFF6B4A12),
                          height: 1.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _SummaryTone { hire, fiscal }

class _SummaryCard extends StatelessWidget {
  final _SummaryTone tone;
  final String title;
  final String note;
  final double days;
  final String summary;
  final bool current;

  const _SummaryCard({
    required this.tone,
    required this.title,
    required this.note,
    required this.days,
    required this.summary,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final hire = tone == _SummaryTone.hire;
    final accentBg = hire ? WebColors.brandSoft : const Color(0xFFE7F8F0);
    final accentFg = hire ? WebColors.brandDeep : const Color(0xFF0E8A5F);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  title,
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: accentFg,
                  ),
                ),
              ),
              const Spacer(),
              if (current)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: WebColors.chipBg,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                  ),
                  child: Text(
                    '내 설정 기준',
                    style: WebTypography.text(
                      size: 10.5,
                      weight: 800,
                      color: WebColors.gray,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: trimNumber(days, 2),
                  style: WebTypography.text(
                    size: 30,
                    weight: 900,
                    color: WebColors.ink,
                    height: 1.0,
                    letterSpacing: -0.9,
                  ),
                ),
                TextSpan(
                  text: ' 일',
                  style: WebTypography.text(
                    size: 15,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$note · $summary',
            style: WebTypography.text(
              size: 11.5,
              weight: 600,
              color: WebColors.muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareTable extends StatelessWidget {
  final String hireDate;
  final int fiscalYearStartMonth;
  final double hireDays;
  final double fiscalDays;
  final String hireSummary;
  final String fiscalSummary;
  final String? policyBasis;

  const _CompareTable({
    required this.hireDate,
    required this.fiscalYearStartMonth,
    required this.hireDays,
    required this.fiscalDays,
    required this.hireSummary,
    required this.fiscalSummary,
    required this.policyBasis,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // 헤더
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 86,
                  child: Container(
                    color: WebColors.cellOutOfMonth,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      '구분',
                      style: WebTypography.text(
                        size: 10.5,
                        weight: 700,
                        color: WebColors.muted,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _CompareHeadCell(
                    title: '입사일 기준',
                    titleBg: WebColors.brandSoft,
                    titleFg: WebColors.brandDeep,
                    note: '입사일 ${toDotDate(hireDate)} 기준',
                    current: policyBasis == 'HIRE_DATE',
                  ),
                ),
                Expanded(
                  child: _CompareHeadCell(
                    title: '회계연도 기준',
                    titleBg: const Color(0xFFE7F8F0),
                    titleFg: const Color(0xFF0E8A5F),
                    note: '$fiscalYearStartMonth월 1일 시작',
                    current: policyBasis == 'FISCAL_YEAR',
                  ),
                ),
              ],
            ),
          ),
          // 발생 연차
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 86,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      '발생 연차',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 700,
                        color: WebColors.muted,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _CompareDayCell(days: hireDays, showLeftBorder: true),
                ),
                Expanded(
                  child: _CompareDayCell(days: fiscalDays, showLeftBorder: true),
                ),
              ],
            ),
          ),
          // 구성
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 86,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      '구성',
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 700,
                        color: WebColors.muted,
                      ),
                    ),
                  ),
                ),
                Expanded(child: _CompareSummaryCell(text: hireSummary)),
                Expanded(child: _CompareSummaryCell(text: fiscalSummary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareHeadCell extends StatelessWidget {
  final String title;
  final Color titleBg;
  final Color titleFg;
  final String note;
  final bool current;

  const _CompareHeadCell({
    required this.title,
    required this.titleBg,
    required this.titleFg,
    required this.note,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: WebColors.cellOutOfMonth,
        border: Border(
          left: BorderSide(color: WebColors.line),
          bottom: BorderSide(color: WebColors.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Wrap(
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
                  color: titleBg,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  title,
                  style: WebTypography.text(
                    size: 11,
                    weight: 800,
                    color: titleFg,
                    height: 1.0,
                  ),
                ),
              ),
              if (current)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                    border: Border.all(color: WebColors.line),
                  ),
                  child: Text(
                    '내 설정 기준',
                    style: WebTypography.text(
                      size: 10,
                      weight: 800,
                      color: WebColors.gray,
                      height: 1.0,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            note,
            style: WebTypography.text(
              size: 11,
              weight: 600,
              color: WebColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompareDayCell extends StatelessWidget {
  final double days;
  final bool showLeftBorder;

  const _CompareDayCell({required this.days, this.showLeftBorder = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          left: showLeftBorder
              ? const BorderSide(color: WebColors.line)
              : BorderSide.none,
          bottom: const BorderSide(color: WebColors.divider),
        ),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: trimNumber(days, 2),
              style: WebTypography.text(
                size: 26,
                weight: 900,
                color: WebColors.ink,
                height: 1.0,
                letterSpacing: -0.78,
              ),
            ),
            TextSpan(
              text: ' 일',
              style: WebTypography.text(
                size: 14,
                weight: 800,
                color: WebColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompareSummaryCell extends StatelessWidget {
  final String text;

  const _CompareSummaryCell({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: WebColors.line)),
      ),
      child: Text(
        text,
        style: WebTypography.text(
          size: 11.5,
          weight: 600,
          color: WebColors.gray,
          height: 1.45,
        ),
      ),
    );
  }
}

class _BasisTabButton extends StatelessWidget {
  final String label;
  final bool active;
  final bool isPolicy;
  final VoidCallback onTap;

  const _BasisTabButton({
    super.key,
    required this.label,
    required this.active,
    required this.isPolicy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.small),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(WebRadius.small),
            boxShadow: active ? WebShadows.pill : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: active ? WebColors.brandDeep : WebColors.gray,
                  ),
                ),
              ),
              if (isPolicy) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: active ? WebColors.chipBg : Colors.white,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                  ),
                  child: Text(
                    '내 설정 기준',
                    style: WebTypography.text(
                      size: 10,
                      weight: 800,
                      color: active ? WebColors.gray : WebColors.mutedLight,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SettlementItemRow extends StatelessWidget {
  final LeaveSettlementItem item;
  final bool showBottomBorder;
  final Color dotColor;

  const _SettlementItemRow({
    required this.item,
    required this.showBottomBorder,
    required this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: showBottomBorder
            ? const Border(bottom: BorderSide(color: Color(0xB3E5E8EB)))
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.label,
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${toDotDate(item.startDate)} ~ ${toDotDate(item.endDate)}',
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _fmtDays(item.days),
            style: WebTypography.text(
              size: 12.5,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}

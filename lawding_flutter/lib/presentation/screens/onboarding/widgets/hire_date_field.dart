import 'package:flutter/material.dart';

import '../../../../domain/calendar/calendar_formatters.dart';
import '../../../../shared/theme/web_tokens.dart';
import '../../../../shared/widgets/web_mini_calendar.dart';

/// 웹 `components/HireDateField.tsx` 1:1 이식 — 입사일 입력.
///
/// · 직접 타이핑(2023.03.02 / 20230302 → 2023.03.02 자동 포맷, 숫자 8자리)
/// · 입력칸 오른쪽 달력 아이콘으로 미니 캘린더에서 고르기
/// · 1950년 이후·실존 날짜·오늘 이후 불가 검증 문구 그대로
class HireDateField extends StatefulWidget {
  final DateTime? value;
  final ValueChanged<DateTime?> onChange;
  final DateTime? maxDate;

  /// 바깥(단계 검증)에서 같은 오류를 쓰고 싶을 때 전달
  final ValueChanged<String>? onErrorChange;
  final double height;

  const HireDateField({
    super.key,
    required this.value,
    required this.onChange,
    this.maxDate,
    this.onErrorChange,
    this.height = 52,
  });

  @override
  State<HireDateField> createState() => _HireDateFieldState();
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

_DigitsResult _evaluateDigits(String digits, DateTime? maxDate) {
  if (digits.isEmpty) return const _DigitsResult(null, '');
  if (digits.length < 8) return const _DigitsResult(null, '');
  final year = int.parse(digits.substring(0, 4));
  final month = int.parse(digits.substring(4, 6));
  final day = int.parse(digits.substring(6, 8));
  if (year < _minYear) {
    return const _DigitsResult(null, '입사일은 1950년 이후 날짜로 입력해 주세요.');
  }
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return const _DigitsResult(null, '존재하지 않는 날짜예요. 다시 확인해 주세요.');
  }
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return const _DigitsResult(null, '존재하지 않는 날짜예요. 다시 확인해 주세요.');
  }
  if (maxDate != null &&
      date.isAfter(DateTime(maxDate.year, maxDate.month, maxDate.day))) {
    return const _DigitsResult(null, '입사일은 오늘 이후로 정할 수 없어요.');
  }
  return _DigitsResult(date, '');
}

class _HireDateFieldState extends State<HireDateField> {
  late final TextEditingController _controller;
  late String _digits;
  bool _touched = false;
  bool _showCalendar = false;
  String? _lastReportedError;

  @override
  void initState() {
    super.initState();
    _digits = widget.value != null ? toYmd(widget.value!).replaceAll('-', '') : '';
    _controller = TextEditingController(text: _formatDigits(_digits));
  }

  @override
  void didUpdateWidget(covariant HireDateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.value;
    if (value == null) return;
    final next = toYmd(value).replaceAll('-', '');
    if (next != _digits) {
      _digits = next;
      _controller.value = TextEditingValue(
        text: _formatDigits(next),
        selection: TextSelection.collapsed(offset: _formatDigits(next).length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _error {
    final evaluated = _evaluateDigits(_digits, widget.maxDate);
    if (evaluated.error.isNotEmpty) return evaluated.error;
    if (_digits.isNotEmpty && _digits.length < 8 && _touched) {
      return '입사일을 8자리(연·월·일)로 모두 입력해 주세요. 예: 2023.03.02';
    }
    return '';
  }

  void _reportErrorAfterFrame() {
    final error = _error;
    if (error == _lastReportedError) return;
    _lastReportedError = error;
    final callback = widget.onErrorChange;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(error);
    });
  }

  void _handleText(String raw) {
    final onlyDigits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final nextDigits = onlyDigits.length > 8
        ? onlyDigits.substring(0, 8)
        : onlyDigits;
    final formatted = _formatDigits(nextDigits);
    if (formatted != _controller.text) {
      _controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    setState(() => _digits = nextDigits);
    final next = _evaluateDigits(nextDigits, widget.maxDate);
    if (next.date != null) {
      widget.onChange(next.date);
    } else if (widget.value != null) {
      widget.onChange(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    _reportErrorAfterFrame();
    final evaluated = _evaluateDigits(_digits, widget.maxDate);
    final error = _error;
    final selectedDate = evaluated.date ?? widget.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(
              color: error.isNotEmpty
                  ? WebColors.danger
                  : _showCalendar
                      ? WebColors.brandDeep
                      : WebColors.line,
            ),
            boxShadow: _showCalendar || error.isNotEmpty
                ? [
                    BoxShadow(
                      color: error.isNotEmpty
                          ? const Color(0x1FE5484D)
                          : const Color(0x1F0057B8),
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: '입사일',
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    onChanged: _handleText,
                    onTap: () => setState(() => _touched = false),
                    onEditingComplete: () => setState(() => _touched = true),
                    onTapOutside: (_) {
                      FocusScope.of(context).unfocus();
                      if (_digits.isNotEmpty && _digits.length < 8) {
                        setState(() => _touched = true);
                      }
                    },
                    style: WebTypography.text(
                      size: 15,
                      weight: 800,
                      color: WebColors.ink,
                      height: 1.0,
                    ),
                    cursorColor: WebColors.brandDeep,
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.only(left: 14),
                      hintText: '예: 2023.03.02',
                      hintStyle: WebTypography.text(
                        size: 15,
                        weight: 600,
                        color: const Color(0xFF99A3B0),
                      ),
                    ),
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: _showCalendar ? '달력 닫기' : '달력에서 입사일 고르기',
                child: InkResponse(
                  key: const ValueKey('hire-date-calendar-toggle'),
                  onTap: () => setState(() => _showCalendar = !_showCalendar),
                  radius: 20,
                  child: Container(
                    width: 40,
                    height: 40,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: _showCalendar
                          ? WebColors.brandSoft
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(WebRadius.small),
                    ),
                    child: Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: _showCalendar
                          ? WebColors.brandDeep
                          : WebColors.brandSky,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (error.isNotEmpty)
          Text(
            error,
            style: WebTypography.text(
              size: 11.5,
              weight: 600,
              color: WebColors.dangerText,
              height: 1.4,
            ),
          )
        else
          Text(
            widget.value != null
                ? formatFullDate(widget.value!)
                : '직접 입력하거나 오른쪽 달력 아이콘을 눌러 고를 수 있어요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.45,
            ),
          ),
        if (_showCalendar)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: WebColors.surface,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: WebMiniCalendar(
              value: selectedDate,
              maxDate: widget.maxDate,
              onSelect: (d) {
                widget.onChange(d);
                final nextDigits = toYmd(d).replaceAll('-', '');
                setState(() {
                  _touched = false;
                  _digits = nextDigits;
                  _showCalendar = false;
                });
                _controller.value = TextEditingValue(
                  text: _formatDigits(nextDigits),
                  selection: TextSelection.collapsed(
                    offset: _formatDigits(nextDigits).length,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

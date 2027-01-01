import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../domain/calendar/calendar_formatters.dart';
import '../../../../domain/calendar/policy_form.dart';
import '../../../../domain/entities/leave_usage_type.dart';
import '../../../../shared/theme/web_tokens.dart';
import '../../../../shared/widgets/web_switch.dart';
import '../../../../shared/widgets/web_time_field.dart';

const Color _noticeBg = Color(0xFFFFF8EC);
const Color _noticeBorder = Color(0xFFFFE0B2);
const Color _noticeText = Color(0xFF8A5300);

enum _BulkTone { ok, warn, error }

class _BulkNote {
  final _BulkTone tone;
  final String text;

  const _BulkNote(this.tone, this.text);
}

/// 웹 `pages/CalendarPage/WorkPatternEditor.tsx` 1:1 이식 —
/// 요일별 근무/휴게시간 + 일괄 적용 + 연차 사용 단위 4종.
///
/// · 하루 8시간·한 주 40시간 상한 보정/차단과 안내 문구
/// · 주 소정근로시간 15시간 미만이면 사용 단위 4개 전부 비활성
/// · 하루 평균이 `n시간 m분`이거나 요일별 근로시간이 다르면 `시간 단위(HOURLY)`만 허용하고
///   다른 단위가 골라져 있으면 자동 전환 + 안내
class WorkPatternEditor extends StatefulWidget {
  final PolicyFormState form;
  final ValueChanged<PolicyFormState> onChanged;

  const WorkPatternEditor({
    super.key,
    required this.form,
    required this.onChanged,
  });

  @override
  State<WorkPatternEditor> createState() => _WorkPatternEditorState();
}

class _WorkPatternEditorState extends State<WorkPatternEditor> {
  static const List<LeaveUsageType> _usageTypes = [
    LeaveUsageType.fullDay,
    LeaveUsageType.halfDay,
    LeaveUsageType.quarterDay,
    LeaveUsageType.hourly,
  ];

  String? _workNotice;
  bool _autoSwitched = false;

  late TimeValue _bulkStart;
  late TimeValue _bulkEnd;
  _BulkNote? _bulkNote;
  Timer? _noteTimer;

  @override
  void initState() {
    super.initState();
    final monday = widget.form.days['MONDAY']!;
    _bulkStart = monday.start;
    _bulkEnd = monday.end;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncAutoSwitch();
    });
  }

  @override
  void didUpdateWidget(covariant WorkPatternEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncAutoSwitch();
    });
  }

  @override
  void dispose() {
    _noteTimer?.cancel();
    super.dispose();
  }

  /// 하루 평균이 정각이 아니거나 요일별 근로시간이 다르면 시간 단위(HOURLY)만 고를 수 있다 —
  /// 이미 연차·반차·반반차를 골라 둔 상태라면 시간 단위로 자동으로 바꾼다.
  void _syncAutoSwitch() {
    final rule = usageTypeRuleOf(widget.form);
    final hourlyOnly = rule.restriction == UsageTypeRestriction.hourlyOnly;
    if (hourlyOnly && widget.form.usageType != LeaveUsageType.hourly) {
      widget.onChanged(widget.form.copyWith(usageType: LeaveUsageType.hourly));
      if (!_autoSwitched) setState(() => _autoSwitched = true);
    } else if (!hourlyOnly && _autoSwitched) {
      setState(() => _autoSwitched = false);
    }
  }

  void _showBulkNote(_BulkTone tone, String text, {bool autoClear = false}) {
    _noteTimer?.cancel();
    _noteTimer = null;
    setState(() => _bulkNote = _BulkNote(tone, text));
    if (autoClear) {
      _noteTimer = Timer(const Duration(milliseconds: 4000), () {
        if (mounted) setState(() => _bulkNote = null);
      });
    }
  }

  void _applyBulkToWeekdays() {
    if (_bulkEnd.totalMinutes <= _bulkStart.totalMinutes) {
      _showBulkNote(_BulkTone.error, '종료 시간은 시작 시간보다 늦어야 해요.');
      return;
    }
    final enabledWeekdays =
        weekdayKeys.where((k) => widget.form.days[k]?.enabled ?? false).toList();
    if (enabledWeekdays.isEmpty) {
      _showBulkNote(_BulkTone.error, '월~금 중 근무하는 요일이 없어서 적용할 곳이 없어요.');
      return;
    }
    final res = applyBulkWeekdayEdit(widget.form, _bulkStart, _bulkEnd);
    setState(() => _workNotice = null);
    if (res.notice != null) {
      if (identical(res.form, widget.form)) {
        // 상한 때문에 일괄 적용 자체가 불가한 경우(주말 근무로 주 40시간이 이미 찬 경우 등)
        _showBulkNote(_BulkTone.error, res.notice!);
        return;
      }
      // 하루 8시간·한 주 40시간에 맞게 종료 시간을 보정해 적용한 경우
      final appliedEnd = res.form.days[enabledWeekdays.first]!.end;
      setState(() => _bulkEnd = appliedEnd);
      widget.onChanged(res.form);
      _showBulkNote(_BulkTone.warn, res.notice!);
      return;
    }
    widget.onChanged(res.form);
    final appliedEnd = res.form.days[enabledWeekdays.first]!.end;
    _showBulkNote(
      _BulkTone.ok,
      '월~금 근무 ${enabledWeekdays.length}일에 ${formatTimeKo(_bulkStart.h, _bulkStart.m)} ~ ${formatTimeKo(appliedEnd.h, appliedEnd.m)}을 적용했어요.',
      autoClear: true,
    );
  }

  void _setDayEnabled(String key, bool next) {
    final res = applyDayEnabledEdit(widget.form, key, next);
    widget.onChanged(res.form);
    setState(() => _workNotice = res.notice);
  }

  void _setDayTime(String key, WorkTimeField field, TimeValue value) {
    final res = applyDayTimeEdit(widget.form, key, field, value);
    final prev = field == WorkTimeField.start
        ? widget.form.days[key]!.start
        : widget.form.days[key]!.end;
    final changed = prev.h != value.h || prev.m != value.m;
    widget.onChanged(res.form);
    // 상한에 맞게 보정된 안내는 유지한다 — 시간을 고른 직후 분을 고르는 동작으로 값이 그대로일 때 지우지 않는다.
    if (res.notice != null) {
      setState(() => _workNotice = res.notice);
    } else if (changed) {
      setState(() => _workNotice = null);
    }
  }

  void _changeBreak({
    bool? breakEnabled,
    TimeValue? breakStart,
    TimeValue? breakEnd,
  }) {
    final res = applyBreakEdit(
      widget.form,
      breakEnabled: breakEnabled,
      breakStart: breakStart,
      breakEnd: breakEnd,
    );
    widget.onChanged(res.form);
    setState(() => _workNotice = res.notice);
  }

  String _unitHint(LeaveUsageType type, double avgHours) {
    switch (type) {
      case LeaveUsageType.fullDay:
        return '1일 = ${trimNumber(avgHours, 2)}시간';
      case LeaveUsageType.halfDay:
        return '반차 0.5일 = ${trimNumber(avgHours / 2, 2)}시간';
      case LeaveUsageType.quarterDay:
        return '반반차 0.25일 = ${trimNumber(avgHours / 4, 2)}시간';
      case LeaveUsageType.hourly:
        return '시간 단위로 자유롭게 사용';
    }
  }

  List<Widget> _grid({
    required List<Widget> children,
    required int columns,
    double spacing = 8,
  }) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final cells = <Widget>[];
      for (var c = 0; c < columns; c++) {
        if (c > 0) cells.add(SizedBox(width: spacing));
        if (i + c < children.length) {
          cells.add(Expanded(child: children[i + c]));
        } else {
          cells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    final rule = usageTypeRuleOf(form);
    final avgHours = rule.avgHours;
    final weeklyDays = weeklyWorkingDaysOf(form);
    final avgMinutes = rule.avgMinutes;
    final avgLabel = avgMinutes % 60 == 0
        ? '${avgMinutes ~/ 60}시간'
        : '${avgMinutes ~/ 60}시간 ${avgMinutes % 60}분';
    final weeklyLabel = formatWorkMinutes(rule.weeklyMinutes);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 근무 요일 · 시간 ──
            Row(
              children: [
                Expanded(
                  child: Text(
                    '근무 요일 · 시간',
                    style: WebTypography.cardTitle(),
                  ),
                ),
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
                    '주 $weeklyDays일 · 하루 $avgLabel',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 800,
                      color: WebColors.brandDeep,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '실 근로시간이 아닌, 근로계약서상 소정근로시간 기준으로 기재해주세요',
              style: WebTypography.text(
                size: 11.5,
                weight: 400,
                color: WebColors.muted,
                height: 1.55,
              ),
            ),
            if (_workNotice != null) ...[
              const SizedBox(height: 8),
              Container(
                key: const ValueKey('work-notice'),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _noticeBg,
                  borderRadius: BorderRadius.circular(WebRadius.small),
                  border: Border.all(color: _noticeBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: _noticeText,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _workNotice!,
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 600,
                          color: _noticeText,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),

            // ── 월~금 같은 시간 일괄 적용 ──
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: WebColors.brandSoft.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.brandLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.edit_calendar_rounded,
                        size: 14,
                        color: WebColors.brandDeep,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '월~금 같은 시간 일괄 적용',
                        style: WebTypography.text(
                          size: 12,
                          weight: 800,
                          color: WebColors.brandDeep,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: WebTimeField(
                          key: const ValueKey('bulk-start'),
                          compact: true,
                          label: '월~금 일괄 시작 시간',
                          value: _bulkStart,
                          align: WebTimeFieldAlign.left,
                          onChange: (v) => setState(() => _bulkStart = v),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '~',
                          style: WebTypography.text(
                            size: 12,
                            weight: 700,
                            color: WebColors.mutedLight,
                          ),
                        ),
                      ),
                      Expanded(
                        child: WebTimeField(
                          key: const ValueKey('bulk-end'),
                          compact: true,
                          label: '월~금 일괄 종료 시간',
                          value: _bulkEnd,
                          align: WebTimeFieldAlign.right,
                          onChange: (v) => setState(() => _bulkEnd = v),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Semantics(
                        button: true,
                        label: '월~금에 같은 시간 일괄 적용',
                        child: GestureDetector(
                          key: const ValueKey('work-bulk-apply'),
                          behavior: HitTestBehavior.opaque,
                          onTap: _applyBulkToWeekdays,
                          child: Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: WebColors.brandDeep,
                              borderRadius: BorderRadius.circular(
                                WebRadius.control,
                              ),
                            ),
                            child: Text(
                              '일괄 적용',
                              style: WebTypography.text(
                                size: 12,
                                weight: 800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_bulkNote != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        _bulkNote!.text,
                        key: const ValueKey('bulk-note'),
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 600,
                          color: _bulkNote!.tone == _BulkTone.error
                              ? WebColors.dangerText
                              : _bulkNote!.tone == _BulkTone.warn
                                  ? _noticeText
                                  : WebColors.brandDeep,
                          height: 1.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // ── 평일 (월~금) ──
            ..._grid(
              columns: wide ? 2 : 1,
              children: [
                for (final key in weekdayKeys) _weekdayCard(key),
              ],
            ),
            const SizedBox(height: 12),

            // ── 주말 (토·일) ──
            Row(
              children: [
                Text(
                  '주말',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.muted,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Divider(height: 1, thickness: 1, color: Color(0xFFE7EBF0)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _weekendCard('SATURDAY', wide)),
                const SizedBox(width: 6),
                Expanded(child: _weekendCard('SUNDAY', wide)),
              ],
            ),
            const SizedBox(height: 20),

            // ── 휴게시간 ──
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('휴게시간', style: WebTypography.cardTitle()),
                            const SizedBox(height: 2),
                            Text(
                              '근무일마다 같은 시간대에 휴게시간이 있어요.',
                              style: WebTypography.text(
                                size: 11.5,
                                weight: 400,
                                color: WebColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      WebSwitch(
                        key: const ValueKey('break-enabled'),
                        value: form.breakEnabled,
                        semanticLabel: '휴게시간 사용',
                        onChanged: (next) => _changeBreak(breakEnabled: next),
                      ),
                    ],
                  ),
                  if (form.breakEnabled) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: WebTimeField(
                            key: const ValueKey('break-start'),
                            label: '휴게 시작 시간',
                            value: form.breakStart,
                            align: WebTimeFieldAlign.left,
                            onChange: (v) => _changeBreak(breakStart: v),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '~',
                            style: WebTypography.text(
                              size: 12,
                              weight: 700,
                              color: WebColors.mutedLight,
                            ),
                          ),
                        ),
                        Expanded(
                          child: WebTimeField(
                            key: const ValueKey('break-end'),
                            label: '휴게 종료 시간',
                            value: form.breakEnd,
                            align: WebTimeFieldAlign.right,
                            onChange: (v) => _changeBreak(breakEnd: v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── 연차 사용 단위 ──
            Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: WebColors.divider)),
              ),
              padding: const EdgeInsets.only(top: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('연차 사용 단위', style: WebTypography.cardTitle()),
                      Text(
                        '회사가 연차를 쪼개 쓸 수 있게 하는 최소 단위',
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 700,
                          color: WebColors.muted,
                        ),
                      ),
                    ],
                  ),
                  if (rule.restriction != UsageTypeRestriction.none ||
                      _autoSwitched) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('usage-notice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _noticeBg,
                        borderRadius: BorderRadius.circular(WebRadius.small),
                        border: Border.all(color: _noticeBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.warning_amber_rounded,
                              size: 14,
                              color: _noticeText,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    style: WebTypography.text(
                                      size: 11.5,
                                      weight: 600,
                                      color: _noticeText,
                                      height: 1.55,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: rule.restriction ==
                                                UsageTypeRestriction
                                                    .weeklyUnder15
                                            ? weeklyMinLeaveMessage
                                            : (rule.message ?? ''),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      TextSpan(
                                        text: rule.restriction ==
                                                UsageTypeRestriction
                                                    .weeklyUnder15
                                            ? ' 지금 주 소정근로시간은 $weeklyLabel이에요.'
                                            : ' 지금 하루 평균 근로시간은 ${formatWorkMinutes(rule.avgMinutes)}이에요.',
                                      ),
                                    ],
                                  ),
                                ),
                                if (_autoSwitched) ...[
                                  const SizedBox(height: 4),
                                  Text.rich(
                                    TextSpan(
                                      style: WebTypography.text(
                                        size: 11.5,
                                        weight: 600,
                                        color: _noticeText,
                                        height: 1.55,
                                      ),
                                      children: const [
                                        TextSpan(text: '연차 사용 단위를 '),
                                        TextSpan(
                                          text: '시간 단위',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        TextSpan(text: '로 자동으로 바꿨어요.'),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ..._grid(
                    columns: wide ? 4 : 2,
                    children: [
                      for (final type in _usageTypes)
                        _usageButton(type, rule, avgHours),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: WebColors.field,
                      borderRadius: BorderRadius.circular(WebRadius.small),
                    ),
                    child: Text.rich(
                      TextSpan(
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 400,
                          color: WebColors.muted,
                          height: 1.55,
                        ),
                        children: [
                          const TextSpan(
                            text: '연차 1일은 하루 평균 근로시간 기준이에요.',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: WebColors.gray,
                            ),
                          ),
                          const TextSpan(
                            text: ' 위에서 입력한 근무 요일·시간과 휴게시간으로 계산한 하루 평균 근로시간은 ',
                          ),
                          TextSpan(
                            text: '$avgLabel (${trimNumber(avgHours, 2)}시간)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                          TextSpan(
                            text:
                                ' 이라서 연차 1일 = ${trimNumber(avgHours, 2)}시간이에요. (예: 하루 8시간이면 1일=8시간, 9시간이면 1일=9시간)',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _weekdayCard(String key) {
    final day = widget.form.days[key]!;
    final label = dayLabels[key]!;
    final radius = day.enabled ? WebColors.brandLine : WebColors.line;
    final bg = day.enabled
        ? WebColors.brandSoft.withValues(alpha: 0.45)
        : const Color(0xFFF7F9FC);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: radius),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: day.enabled ? WebColors.brandDeep : WebColors.surface,
                  shape: BoxShape.circle,
                  border: day.enabled ? null : Border.all(color: WebColors.line),
                ),
                child: Text(
                  label,
                  style: WebTypography.text(
                    size: 13,
                    weight: 800,
                    color: day.enabled ? Colors.white : WebColors.mutedLight,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$label요일 ${day.enabled ? '근무' : '휴무'}',
                  style: WebTypography.text(
                    size: 13,
                    weight: 700,
                    color: WebColors.inkSoft,
                  ),
                ),
              ),
              WebSwitch(
                key: ValueKey('work-toggle-$key'),
                value: day.enabled,
                semanticLabel: '$label요일 근무',
                onChanged: (next) => _setDayEnabled(key, next),
              ),
            ],
          ),
          if (day.enabled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: WebTimeField(
                    key: ValueKey('work-start-$key'),
                    label: '$label요일 시작 시간',
                    value: day.start,
                    align: WebTimeFieldAlign.left,
                    onChange: (v) => _setDayTime(key, WorkTimeField.start, v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '~',
                    style: WebTypography.text(
                      size: 12,
                      weight: 700,
                      color: WebColors.mutedLight,
                    ),
                  ),
                ),
                Expanded(
                  child: WebTimeField(
                    key: ValueKey('work-end-$key'),
                    label: '$label요일 종료 시간',
                    value: day.end,
                    align: WebTimeFieldAlign.right,
                    onChange: (v) => _setDayTime(key, WorkTimeField.end, v),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _weekendCard(String key, bool wide) {
    final day = widget.form.days[key]!;
    final label = dayLabels[key]!;
    final radius = day.enabled ? WebColors.brandLine : WebColors.line;
    final bg = day.enabled
        ? WebColors.brandSoft.withValues(alpha: 0.45)
        : const Color(0xFFF7F9FC);

    final startField = WebTimeField(
      key: ValueKey('work-start-$key'),
      compact: true,
      label: '$label요일 시작 시간',
      value: day.start,
      align: WebTimeFieldAlign.left,
      onChange: (v) => _setDayTime(key, WorkTimeField.start, v),
    );
    final endField = WebTimeField(
      key: ValueKey('work-end-$key'),
      compact: true,
      label: '$label요일 종료 시간',
      value: day.end,
      align: WebTimeFieldAlign.right,
      onChange: (v) => _setDayTime(key, WorkTimeField.end, v),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: day.enabled ? WebColors.brandDeep : WebColors.surface,
                  shape: BoxShape.circle,
                  border: day.enabled ? null : Border.all(color: WebColors.line),
                ),
                child: Text(
                  label,
                  style: WebTypography.text(
                    size: 12,
                    weight: 800,
                    color: day.enabled ? Colors.white : WebColors.mutedLight,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$label요일',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 700,
                        color: WebColors.inkSoft,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      day.enabled ? '근무' : '휴무',
                      style: WebTypography.text(
                        size: 11,
                        weight: 600,
                        color: WebColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              WebSwitch(
                key: ValueKey('work-toggle-$key'),
                value: day.enabled,
                semanticLabel: '$label요일 근무',
                onChanged: (next) => _setDayEnabled(key, next),
              ),
            ],
          ),
          if (day.enabled) ...[
            const SizedBox(height: 8),
            if (wide)
              Row(
                children: [
                  Expanded(child: startField),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '~',
                      style: WebTypography.text(
                        size: 12,
                        weight: 700,
                        color: WebColors.mutedLight,
                      ),
                    ),
                  ),
                  Expanded(child: endField),
                ],
              )
            else ...[
              startField,
              const SizedBox(height: 6),
              endField,
            ],
          ],
        ],
      ),
    );
  }

  Widget _usageButton(
    LeaveUsageType type,
    UsageTypeRule rule,
    double avgHours,
  ) {
    final selected = widget.form.usageType == type;
    final allowed = rule.isAllowed(type);
    final radius = !allowed
        ? WebColors.line
        : selected
            ? WebColors.brandDeep
            : WebColors.line;

    return Opacity(
      opacity: allowed ? 1 : 0.55,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: allowed,
        child: GestureDetector(
          key: ValueKey('usage-${type.apiValue}'),
          behavior: HitTestBehavior.opaque,
          onTap: allowed
              ? () => widget.onChanged(widget.form.copyWith(usageType: type))
              : null,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: !allowed
                  ? const Color(0xFFF7F9FC)
                  : selected
                      ? WebColors.brandSoft
                      : WebColors.surface,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: radius),
              boxShadow: allowed && selected
                  ? const [BoxShadow(color: Color(0x1A0057B8), spreadRadius: 3)]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  leaveUsageTypeLabel[type]!,
                  style: WebTypography.text(
                    size: 13,
                    weight: 800,
                    color: allowed && selected
                        ? WebColors.brandDeep
                        : WebColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  leaveUsageTypeHint[type]!,
                  style: WebTypography.text(
                    size: 11,
                    weight: 400,
                    color: WebColors.muted,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: allowed && selected
                        ? WebColors.surface
                        : WebColors.chipBg,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                  ),
                  child: Text(
                    _unitHint(type, avgHours),
                    style: WebTypography.text(
                      size: 10.5,
                      weight: 800,
                      color: allowed && selected
                          ? WebColors.brandDeep
                          : WebColors.gray,
                    ),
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

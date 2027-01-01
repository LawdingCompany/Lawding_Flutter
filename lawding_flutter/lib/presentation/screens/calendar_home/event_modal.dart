import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/calendar_math.dart';
import '../../../domain/calendar/used_leave.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/calendar_event.dart';
import '../../../domain/entities/calendar_event_request.dart';
import '../../../domain/entities/event_color_code.dart';
import '../../../domain/entities/leave_policy.dart';
import '../../../domain/entities/leave_usage_type.dart';
import '../../../domain/repositories/calendar_event_repository.dart';
import '../../../shared/theme/event_colors.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_confirm_dialog.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_mini_calendar.dart';
import '../../../shared/widgets/web_modal.dart';
import '../../../shared/widgets/web_number_field.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_switch.dart';
import '../../../shared/widgets/web_time_field.dart';
import '../../../shared/widgets/web_toast.dart';

/// 일정 등록·수정 모달 모드
enum EventModalMode { create, edit }

/// 저장·삭제 결과 종류 — 부모(CalendarView)가 월 캐시를 재조회 없이 로컬 패치한다
enum EventChangeKind { created, updated, deleted }

/// 일정 저장·삭제 결과 — 웹 `EventChange` 와 같은 의미
class EventChange {
  final EventChangeKind kind;
  final CalendarEventEntity? before;
  final CalendarEventEntity? after;

  const EventChange({required this.kind, this.before, this.after});
}

/// 저장 중에는 바깥 클릭·Esc 로 닫히지 않게 하는 공유 플래그
class EventModalBusyFlag {
  bool value = false;
}

class _QuickChip {
  final String label;
  final int minutes;
  const _QuickChip(this.label, this.minutes);
}

List<_QuickChip> _buildQuickChips(LeaveUsageType? usageType, int dayMin) {
  String hourLabel(int min) {
    final h = min ~/ 60;
    final m = min % 60;
    return m == 0 ? '$h시간' : '$h시간 $m분';
  }

  switch (usageType) {
    case LeaveUsageType.fullDay:
      return [
        _QuickChip('1일 (${hourLabel(dayMin)})', dayMin),
        _QuickChip('2일 (${hourLabel(dayMin * 2)})', dayMin * 2),
      ];
    case LeaveUsageType.halfDay:
      return [
        _QuickChip('반차 (${hourLabel(dayMin ~/ 2)})', (dayMin / 2).round()),
        _QuickChip('1일 (${hourLabel(dayMin)})', dayMin),
      ];
    case LeaveUsageType.quarterDay:
      return [
        _QuickChip('반반차 (${hourLabel(dayMin ~/ 4)})', (dayMin / 4).round()),
        _QuickChip('반차 (${hourLabel(dayMin ~/ 2)})', (dayMin / 2).round()),
        _QuickChip('1일 (${hourLabel(dayMin)})', dayMin),
      ];
    case LeaveUsageType.hourly:
    case null:
      return const [
        _QuickChip('1시간', 60),
        _QuickChip('2시간', 120),
        _QuickChip('4시간', 240),
        _QuickChip('8시간', 480),
      ];
  }
}

int _defaultLeaveMinutes(LeaveUsageType? usageType, int dayMin) {
  switch (usageType) {
    case LeaveUsageType.quarterDay:
      return (dayMin / 4).round();
    case LeaveUsageType.halfDay:
      return (dayMin / 2).round();
    case LeaveUsageType.fullDay:
    case LeaveUsageType.hourly:
    case null:
      return dayMin;
  }
}

const String _leaveSetupMessage =
    '연차일수가 아직 입력되지 않았어요. 대시보드에서 연차일수를 먼저 재설정해 주세요.';

/// 웹 `EventModal.tsx` 1:1 이식 — 일정 등록·수정 모달을 띄운다.
Future<void> showEventModal(
  BuildContext context, {
  required EventModalMode mode,
  required DateTime initialDate,
  CalendarEventEntity? event,
  LeavePolicy? policy,
  required double avgDailyWorkHours,
  required int? remainingMinutes,
  bool leaveSetupRequired = false,
  VoidCallback? onOpenLeaveReset,
  required CalendarEventRepository repository,
  required ValueChanged<EventChange> onSaved,
}) {
  final busy = EventModalBusyFlag();
  return showWebDialogFrame<void>(
    context: context,
    barrierLabel: mode == EventModalMode.edit ? '일정 수정' : '일정 등록',
    canDismiss: () => !busy.value,
    panelBuilder: (dialogContext, handleClose) => EventModal(
      mode: mode,
      initialDate: initialDate,
      event: event,
      policy: policy,
      avgDailyWorkHours: avgDailyWorkHours,
      remainingMinutes: remainingMinutes,
      leaveSetupRequired: leaveSetupRequired,
      onOpenLeaveReset: onOpenLeaveReset,
      repository: repository,
      busy: busy,
      onClose: handleClose,
      onSaved: onSaved,
    ),
  );
}

class EventModal extends StatefulWidget {
  final EventModalMode mode;
  final DateTime initialDate;
  final CalendarEventEntity? event;
  final LeavePolicy? policy;
  final double avgDailyWorkHours;
  final int? remainingMinutes;
  final bool leaveSetupRequired;
  final VoidCallback? onOpenLeaveReset;
  final CalendarEventRepository repository;
  final EventModalBusyFlag busy;
  final VoidCallback onClose;
  final ValueChanged<EventChange> onSaved;

  const EventModal({
    super.key,
    required this.mode,
    required this.initialDate,
    this.event,
    this.policy,
    required this.avgDailyWorkHours,
    required this.remainingMinutes,
    this.leaveSetupRequired = false,
    this.onOpenLeaveReset,
    required this.repository,
    required this.busy,
    required this.onClose,
    required this.onSaved,
  });

  @override
  State<EventModal> createState() => _EventModalState();
}

class _EventModalState extends State<EventModal> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();

  bool _isLeaveEvent = false;
  EventColorCode _color = EventColorCode.defaultEventColor;
  bool _colorPicked = false;
  bool _isAllDay = false;
  late DateTime _startDate;
  late DateTime _endDate;
  TimeValue _startTime = const TimeValue(9, 0);
  TimeValue _endTime = const TimeValue(18, 0);
  String _usedHours = '0';
  String _usedMinutes = '0';
  String? _datePicker; // 'start' | 'end'
  String _error = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _resetFields();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _resetFields() {
    final event = widget.event;
    _error = '';
    _datePicker = null;
    if (widget.mode == EventModalMode.edit && event != null) {
      final s = event.startDatetime;
      final e = event.endDatetime;
      _isLeaveEvent = event.isLeaveEvent;
      _isAllDay = event.isAllDay;
      _titleController.text = event.title;
      _descController.text = event.description;
      _startDate = startOfDay(s);
      _endDate = startOfDay(e);
      _startTime = TimeValue(s.hour, s.minute);
      _endTime = TimeValue(e.hour, e.minute);
      final mins = event.usedLeaveMinutes < 0 ? 0 : event.usedLeaveMinutes;
      _usedHours = '${mins ~/ 60}';
      _usedMinutes = '${mins % 60}';
      // 저장된 색이 있으면 그 색, null(미지정)이면 그 일정 종류의 기본색 —
      // 저장된 색은 사용자가 고른 색이므로 스위치를 바꿔도 유지한다.
      final storedColor = event.color;
      _color = storedColor ?? EventColorCode.defaultFor(isLeaveEvent: event.isLeaveEvent);
      _colorPicked = storedColor != null;
    } else {
      final base = startOfDay(widget.initialDate);
      _isLeaveEvent = false;
      _isAllDay = false;
      _titleController.text = '';
      _descController.text = '';
      _startDate = base;
      _endDate = base;
      _startTime = const TimeValue(9, 0);
      _endTime = const TimeValue(18, 0);
      _usedHours = '0';
      _usedMinutes = '0';
      _color = EventColorCode.defaultEventColor;
      _colorPicked = false;
    }
  }

  LeaveUsageType? get _usageType => widget.policy?.leaveUsageType ?? LeaveUsageType.hourly;

  int get _dayMin => dayMinutesOf(widget.avgDailyWorkHours);

  int get _unitMinutes => unitMinutesFor(_usageType, widget.avgDailyWorkHours);

  int get _usedMinutesTotal {
    final h = int.tryParse(_usedHours) ?? 0;
    final m = int.tryParse(_usedMinutes) ?? 0;
    return (h * 60 + m).clamp(0, 1 << 30);
  }

  bool get _hasLegacyMinutes => (int.tryParse(_usedMinutes) ?? 0) > 0;

  /// 반반차·반차·연차(1일) 단위 사용자 → 「분」 입력칸을 빼고 「시간」 1칸만.
  /// 예전에 분이 남아 있는 일정을 수정할 때는 분값을 보존하도록 두 칸을 그대로 보여 준다.
  bool get _hoursOnly =>
      _usageType != LeaveUsageType.hourly &&
      _unitMinutes > 0 &&
      _unitMinutes % 60 == 0 &&
      !_hasLegacyMinutes;

  String _messageOf(Object? error, String fallback) {
    if (error is ServerError) return error.message;
    return fallback;
  }

  void _handleToggleLeave(bool next) {
    if (next && widget.leaveSetupRequired) {
      setState(() {
        _isLeaveEvent = false;
        _error = _leaveSetupMessage;
      });
      return;
    }
    setState(() {
      _isLeaveEvent = next;
      // 사용자가 직접 색을 고르지 않았을 때만 종류별 기본색을 따라간다(연차 ON → BLUE, OFF → VIOLET)
      if (!_colorPicked) {
        _color = EventColorCode.defaultFor(isLeaveEvent: next);
      }
      if (next && _usedMinutesTotal == 0) {
        final mins = _defaultLeaveMinutes(_usageType, _dayMin);
        _usedHours = '${mins ~/ 60}';
        _usedMinutes = '${mins % 60}';
      }
    });
  }

  void _pickDate(DateTime d) {
    setState(() {
      if (_datePicker == 'start') {
        final nextStart = startOfDay(d);
        _startDate = nextStart;
        if (_endDate.isBefore(nextStart)) _endDate = nextStart;
      } else if (_datePicker == 'end') {
        final nextEnd = startOfDay(d);
        if (nextEnd.isBefore(_startDate)) return;
        _endDate = nextEnd;
      }
      _datePicker = null;
    });
  }

  String? _validate() {
    if (_titleController.text.trim().isEmpty) return '제목을 입력해 주세요.';
    if (_endDate.isBefore(_startDate)) return '종료일은 시작일보다 빠를 수 없어요.';
    if (!_isAllDay) {
      if (toYmd(_startDate) == toYmd(_endDate)) {
        final startMin = _startTime.h * 60 + _startTime.m;
        final endMin = _endTime.h * 60 + _endTime.m;
        if (endMin <= startMin) return '종료 시간은 시작 시간보다 늦어야 해요.';
      }
    }
    if (_isLeaveEvent) {
      if (widget.leaveSetupRequired) return _leaveSetupMessage;
      if (_usedMinutesTotal <= 0) return '사용시간을 입력해 주세요.';
      if (_unitMinutes > 0 && _usedMinutesTotal % _unitMinutes != 0) {
        return '${usageUnitTitle(_usageType)}에 맞는 시간으로 입력해 주세요. 예: ${formatLeaveDuration(_unitMinutes, widget.avgDailyWorkHours)}의 배수';
      }
      if (widget.remainingMinutes != null &&
          _usedMinutesTotal > widget.remainingMinutes!) {
        return '남은 연차(${formatLeaveDuration(widget.remainingMinutes, widget.avgDailyWorkHours)})보다 많이 사용할 수 없어요.';
      }
    }
    return null;
  }

  CalendarEventRequest _buildRequest() {
    final start = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
      _isAllDay ? 0 : _startTime.h,
      _isAllDay ? 0 : _startTime.m,
      0,
    );
    final end = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
      _isAllDay ? 23 : _endTime.h,
      _isAllDay ? 59 : _endTime.m,
      _isAllDay ? 59 : 0,
    );
    return CalendarEventRequest(
      title: _titleController.text.trim(),
      description: _descController.text.trim(),
      startDatetime: start,
      endDatetime: end,
      usedLeaveMinutes: _isLeaveEvent ? _usedMinutesTotal : 0,
      isAllDay: _isAllDay,
      isLeaveEvent: _isLeaveEvent,
      // 색을 직접 고르지 않았으면 null(미지정)로 보내 서버가 종류별 기본색으로 보이게 둔다
      color: _colorPicked ? _color : null,
    );
  }

  CalendarEventEntity _entityFromRequest(
    CalendarEventRequest req, {
    required int id,
    EventColorCode? colorOverride,
  }) {
    return CalendarEventEntity(
      id: id,
      title: req.title,
      description: req.description,
      startDatetime: req.startDatetime,
      endDatetime: req.endDatetime,
      usedLeaveMinutes: req.usedLeaveMinutes,
      isAllDay: req.isAllDay,
      isLeaveEvent: req.isLeaveEvent,
      color: colorOverride ?? req.color,
    );
  }

  Future<void> _handleSave() async {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _error = '';
      _saving = true;
      widget.busy.value = true;
    });
    final payload = _buildRequest();
    try {
      if (widget.mode == EventModalMode.edit && widget.event != null) {
        final result = await widget.repository.updateCalendarEvent(
          id: widget.event!.id,
          request: payload,
        );
        if (!mounted) return;
        switch (result) {
          case Success():
            WebToast.show(context, '일정을 수정했어요.');
            widget.onSaved(
              EventChange(
                kind: EventChangeKind.updated,
                before: widget.event,
                after: _entityFromRequest(payload, id: widget.event!.id),
              ),
            );
            widget.busy.value = false;
            if (mounted) setState(() => _saving = false);
            widget.onClose();
          case Failure(:final error):
            setState(
              () => _error = _messageOf(error, '일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
            );
        }
      } else {
        final result = await widget.repository.createCalendarEventReturning(
          request: payload,
        );
        if (!mounted) return;
        switch (result) {
          case Success(:final value):
            WebToast.show(
              context,
              _isLeaveEvent ? '연차 일정을 등록했어요.' : '일정을 등록했어요.',
            );
            // POST 응답의 color(서버가 저장한 색)를 로컬 패치에 그대로 반영한다
            widget.onSaved(
              EventChange(
                kind: EventChangeKind.created,
                before: null,
                after: _entityFromRequest(
                  payload,
                  id: value.id,
                  colorOverride: value.color ?? payload.color,
                ),
              ),
            );
            widget.busy.value = false;
            if (mounted) setState(() => _saving = false);
            widget.onClose();
          case Failure(:final error):
            setState(
              () => _error = _messageOf(error, '일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
            );
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
      widget.busy.value = false;
    }
  }

  Future<void> _confirmDelete() async {
    final ev = widget.event;
    if (ev == null) return;
    final deleting = ValueNotifier<bool>(false);
    final ok = await showWebDialogFrame<bool>(
      context: context,
      barrierLabel: '일정을 삭제할까요?',
      canDismiss: () => !deleting.value,
      panelBuilder: (dialogContext, handleClose) {
        return ValueListenableBuilder<bool>(
          valueListenable: deleting,
          builder: (context, busy, _) {
            return WebConfirmDialog(
              title: '일정을 삭제할까요?',
              message: _isLeaveEvent
                  ? '연차 일정을 삭제하면 차감된 연차 사용시간이 다시 남은 연차로 돌아와요.'
                  : '삭제한 일정은 되돌릴 수 없어요.',
              confirmLabel: '삭제',
              tone: WebConfirmTone.danger,
              busy: busy,
              onCancel: () => Navigator.of(dialogContext).pop(false),
              onConfirm: () async {
                deleting.value = true;
                final result = await widget.repository.deleteCalendarEvent(
                  id: ev.id,
                );
                switch (result) {
                  case Success():
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(true);
                    }
                  case Failure(:final error):
                    deleting.value = false;
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop(false);
                    }
                    if (mounted) {
                      setState(
                        () => _error = _messageOf(error, '일정을 삭제하지 못했어요.'),
                      );
                    }
                }
              },
            );
          },
        );
      },
    );
    deleting.dispose();
    if (ok == true && mounted) {
      WebToast.show(context, '일정을 삭제했어요.');
      widget.onSaved(
        EventChange(kind: EventChangeKind.deleted, before: ev, after: null),
      );
      widget.onClose();
    }
  }

  // ─────────────────────────── UI ───────────────────────────

  TextStyle get _fieldLabel =>
      WebTypography.text(size: 12.5, weight: 800, color: WebColors.inkSoft);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 640;
    return WebModal(
      title: widget.mode == EventModalMode.edit ? '일정 수정' : '일정 등록',
      maxWidth: 460,
      dismissible: !_saving,
      onClose: widget.onClose,
      bodyPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      footer: _buildFooter(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.leaveSetupRequired) ...[
            _buildLeaveSetupNotice(),
            const SizedBox(height: 16),
          ],
          _buildLeaveSwitchCard(),
          if (_isLeaveEvent) ...[
            const SizedBox(height: 16),
            _buildUsedTimePanel(),
          ],
          const SizedBox(height: 16),
          _buildColorSection(wide: wide),
          const SizedBox(height: 16),
          _buildDateSection(),
          const SizedBox(height: 16),
          _buildAllDayCard(),
          if (!_isAllDay) ...[
            const SizedBox(height: 16),
            _buildTimeSection(),
          ],
          const SizedBox(height: 16),
          _buildTitleField(),
          const SizedBox(height: 16),
          _buildDescriptionField(),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 16),
            WebErrorBanner(message: _error),
          ],
        ],
      ),
    );
  }

  Widget _buildLeaveSetupNotice() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: WebColors.brandSoft.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.brandLine),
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
                  Icons.error_outline_rounded,
                  size: 16,
                  color: WebColors.brandDeep,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '연차일수가 아직 입력되지 않았어요',
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.brandDeep,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 22),
            child: Text(
              '연차 일정을 등록하려면 대시보드에서 연차일수를 먼저 재설정해 주세요. 일반 일정은 지금도 등록할 수 있어요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 500,
                color: const Color(0xFF2C4A6B),
                height: 1.5,
              ),
            ),
          ),
          if (widget.onOpenLeaveReset != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 22),
              child: _PillDarkButton(
                buttonKey: const ValueKey('ev-open-leave-reset'),
                label: '연차일수 재설정',
                onTap: () {
                  widget.onClose();
                  widget.onOpenLeaveReset!();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLeaveSwitchCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: WebColors.field,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '연차 사용 여부',
                  style: WebTypography.text(
                    size: 13.5,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.leaveSetupRequired
                      ? '연차일수를 먼저 입력해야 연차 일정을 등록할 수 있어요.'
                      : '켜면 남은 연차에서 사용시간만큼 차감돼요.',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 500,
                    color: WebColors.muted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          WebSwitch(
            key: const ValueKey('ev-leave-switch'),
            value: _isLeaveEvent && !widget.leaveSetupRequired,
            semanticLabel: '연차 사용 여부',
            onChanged: widget.leaveSetupRequired ? null : _handleToggleLeave,
          ),
        ],
      ),
    );
  }

  Widget _buildUsedTimePanel() {
    final usageType = _usageType;
    return Container(
      padding: const EdgeInsets.all(14),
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
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(text: '사용시간', style: _fieldLabel),
                      TextSpan(
                        text: ' (${usageUnitTitle(usageType)})',
                        style: WebTypography.text(
                          size: 11,
                          weight: 700,
                          color: WebColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.remainingMinutes != null)
                Text(
                  '남은 연차 ${formatLeaveDuration(widget.remainingMinutes, widget.avgDailyWorkHours)}',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 700,
                    color: WebColors.brandDeep,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_hoursOnly) ...[
            WebNumberField(
              key: const ValueKey('ev-hour'),
              value: _usedHours,
              onChange: (v) => setState(() => _usedHours = v),
              placeholder: '0',
              suffix: '시간',
              height: 48,
              semanticLabel: '사용시간 시',
            ),
            const SizedBox(height: 6),
            Text(
              '${usageUnitTitle(usageType)} 사용자는 분 입력 없이 시간으로만 입력해요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 500,
                color: WebColors.muted,
                height: 1.45,
              ),
            ),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: WebNumberField(
                    key: const ValueKey('ev-hour'),
                    value: _usedHours,
                    onChange: (v) => setState(() => _usedHours = v),
                    placeholder: '0',
                    suffix: '시간',
                    height: 48,
                    semanticLabel: '사용시간 시',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: WebNumberField(
                    key: const ValueKey('ev-minute'),
                    value: _usedMinutes,
                    onChange: (v) => setState(() => _usedMinutes = v),
                    placeholder: '0',
                    suffix: '분',
                    height: 48,
                    semanticLabel: '사용시간 분',
                  ),
                ),
              ],
            ),
            if (usageType != LeaveUsageType.hourly && _hasLegacyMinutes) ...[
              const SizedBox(height: 6),
              Text(
                '이 일정에는 예전에 입력한 ${int.tryParse(_usedMinutes) ?? 0}분이 저장되어 있어요. 지금 사용 단위(${usageUnitTitle(usageType)})에 맞춰 저장하려면 시간·분을 단위에 맞게 고쳐 주세요.',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 500,
                  color: WebColors.muted,
                  height: 1.45,
                ),
              ),
            ],
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in _buildQuickChips(usageType, _dayMin))
                _QuickChipButton(
                  chip: chip,
                  selected: _usedMinutesTotal == chip.minutes,
                  onTap: () {
                    setState(() {
                      _usedHours = '${chip.minutes ~/ 60}';
                      _usedMinutes = '${chip.minutes % 60}';
                    });
                  },
                ),
            ],
          ),
          if (_usedMinutesTotal > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${formatLeaveDuration(_usedMinutesTotal, widget.avgDailyWorkHours)} 사용',
              style: WebTypography.text(
                size: 11.5,
                weight: 700,
                color: WebColors.brandDeep,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildColorSection({required bool wide}) {
    final spec = EventColors.of(_color);
    final swatches = <Widget>[
      for (var i = 0; i < EventColors.order.length; i++) ...[
        if (wide && i > 0) const SizedBox(width: 12),
        _buildSwatch(EventColors.of(EventColors.order[i])),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('색상', style: _fieldLabel)),
            Text(
              spec.label,
              key: const ValueKey('ev-color-label'),
              style: WebTypography.text(
                size: 11.5,
                weight: 700,
                color: WebColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment:
              wide ? MainAxisAlignment.start : MainAxisAlignment.spaceBetween,
          children: swatches,
        ),
      ],
    );
  }

  Widget _buildSwatch(EventColorSpec spec) {
    final selected = _color == spec.code;
    return Semantics(
      button: true,
      selected: selected,
      label: '${spec.label} 색상',
      child: GestureDetector(
        key: ValueKey('ev-color-${spec.code.apiValue}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _color = spec.code;
          _colorPicked = true;
        }),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: spec.bg,
            shape: BoxShape.circle,
            boxShadow: selected
                ? [
                    BoxShadow(color: spec.dot, spreadRadius: 4),
                    const BoxShadow(color: Colors.white, spreadRadius: 2),
                  ]
                : [BoxShadow(color: spec.line, spreadRadius: 1)],
          ),
          child: selected
              ? Icon(
                  Icons.check_rounded,
                  key: ValueKey('ev-color-check-${spec.code.apiValue}'),
                  size: 16,
                  color: spec.text,
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildDateSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('날짜', style: _fieldLabel),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _DateButton(
                buttonKey: const ValueKey('ev-start-date'),
                label: '시작일',
                date: _startDate,
                active: _datePicker == 'start',
                onTap: () => setState(
                  () => _datePicker = _datePicker == 'start' ? null : 'start',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _DateButton(
                buttonKey: const ValueKey('ev-end-date'),
                label: '종료일',
                date: _endDate,
                active: _datePicker == 'end',
                onTap: () => setState(
                  () => _datePicker = _datePicker == 'end' ? null : 'end',
                ),
              ),
            ),
          ],
        ),
        if (_datePicker != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: WebColors.surface,
              borderRadius: BorderRadius.circular(WebRadius.control),
              border: Border.all(color: WebColors.line),
            ),
            child: WebMiniCalendar(
              value: _datePicker == 'start' ? _startDate : _endDate,
              onSelect: _pickDate,
              minDate: _datePicker == 'end' ? _startDate : null,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAllDayCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: WebColors.surface,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.calendar_today_rounded,
            size: 16,
            color: WebColors.brandSky,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '종일',
              style: WebTypography.text(
                size: 13.5,
                weight: 800,
                color: WebColors.ink,
              ),
            ),
          ),
          WebSwitch(
            key: const ValueKey('ev-allday-switch'),
            value: _isAllDay,
            semanticLabel: '종일 일정',
            onChanged: (v) => setState(() => _isAllDay = v),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.access_time_rounded,
              size: 14,
              color: WebColors.brandSky,
            ),
            const SizedBox(width: 6),
            Text('시간', style: _fieldLabel),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: WebTimeField(
                key: const ValueKey('ev-start-time'),
                label: '시작 시간',
                value: _startTime,
                align: WebTimeFieldAlign.left,
                onChange: (v) => setState(() => _startTime = v),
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
                key: const ValueKey('ev-end-time'),
                label: '종료 시간',
                value: _endTime,
                align: WebTimeFieldAlign.right,
                onChange: (v) => setState(() => _endTime = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${formatTimeKo(_startTime.h, _startTime.m)} ~ ${formatTimeKo(_endTime.h, _endTime.m)}',
          style: WebTypography.text(
            size: 11.5,
            weight: 500,
            color: WebColors.muted,
          ),
        ),
      ],
    );
  }

  Widget _buildTitleField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('제목', style: _fieldLabel),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: TextField(
            key: const ValueKey('ev-title'),
            controller: _titleController,
            maxLines: 1,
            textAlignVertical: TextAlignVertical.center,
            inputFormatters: [LengthLimitingTextInputFormatter(50)],
            style: WebTypography.text(
              size: 14,
              weight: 700,
              color: WebColors.ink,
            ),
            cursorColor: WebColors.brandDeep,
            decoration: InputDecoration(
              isCollapsed: true,
              hintText: '제목을 입력해주세요',
              hintStyle: WebTypography.text(
                size: 14,
                weight: 600,
                color: const Color(0xFF99A3B0),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              filled: true,
              fillColor: WebColors.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(WebRadius.control),
                borderSide: const BorderSide(color: WebColors.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(WebRadius.control),
                borderSide: const BorderSide(color: WebColors.brandDeep),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('메모', style: _fieldLabel),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ev-desc'),
          controller: _descController,
          minLines: 3,
          maxLines: 3,
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
          style: WebTypography.text(
            size: 13.5,
            weight: 500,
            color: WebColors.ink,
            height: 1.5,
          ),
          cursorColor: WebColors.brandDeep,
          decoration: InputDecoration(
            hintText: '메모를 입력해주세요',
            hintStyle: WebTypography.text(
              size: 13.5,
              weight: 500,
              color: const Color(0xFF99A3B0),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            filled: true,
            fillColor: WebColors.surface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(WebRadius.control),
              borderSide: const BorderSide(color: WebColors.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(WebRadius.control),
              borderSide: const BorderSide(color: WebColors.brandDeep),
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '${_descController.text.length}/200',
            style: WebTypography.text(
              size: 11,
              weight: 400,
              color: const Color(0xFF99A3B0),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final busy = _saving;
    return Row(
      children: [
        if (widget.mode == EventModalMode.edit) ...[
          _DeleteGhostButton(
            enabled: !busy,
            onTap: _confirmDelete,
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: _FooterButton(
                  buttonKey: const ValueKey('ev-btn-cancel'),
                  label: '취소',
                  enabled: !busy,
                  onTap: widget.onClose,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 7,
                child: _FooterButton(
                  buttonKey: const ValueKey('ev-btn-save'),
                  label: widget.mode == EventModalMode.edit ? '저장' : '등록',
                  enabled: !busy,
                  primary: true,
                  busy: busy,
                  onTap: _handleSave,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DateButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final DateTime date;
  final bool active;
  final VoidCallback onTap;

  const _DateButton({
    this.buttonKey,
    required this.label,
    required this.date,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      expanded: active,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.control),
        hoverColor: WebColors.field,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(
              color: active ? WebColors.brandDeep : WebColors.line,
            ),
            boxShadow: active
                ? const [BoxShadow(color: Color(0x1F0057B8), spreadRadius: 3)]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WebTypography.text(
                  size: 10.5,
                  weight: 700,
                  color: WebColors.mutedLight,
                  height: 1.15,
                ),
              ),
              Text(
                formatMonthDay(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WebTypography.text(
                  size: 13.5,
                  weight: 800,
                  color: WebColors.ink,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickChipButton extends StatelessWidget {
  final _QuickChip chip;
  final bool selected;
  final VoidCallback onTap;

  const _QuickChipButton({
    required this.chip,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('ev-quick-${chip.minutes}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? WebColors.brandDeep : WebColors.surface,
          borderRadius: BorderRadius.circular(WebRadius.pill),
          border: Border.all(
            color: selected ? WebColors.brandDeep : WebColors.brandLine,
          ),
        ),
        child: Text(
          chip.label,
          style: WebTypography.text(
            size: 12,
            weight: 700,
            color: selected ? Colors.white : WebColors.brandDeep,
          ),
        ),
      ),
    );
  }
}

class _PillDarkButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final VoidCallback onTap;

  const _PillDarkButton({this.buttonKey, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: buttonKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(WebRadius.pill),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: WebColors.brandDeep,
          borderRadius: BorderRadius.circular(WebRadius.pill),
        ),
        child: Text(
          label,
          style: WebTypography.text(size: 12, weight: 800, color: Colors.white),
        ),
      ),
    );
  }
}

class _DeleteGhostButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _DeleteGhostButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: InkWell(
          key: const ValueKey('ev-btn-delete'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(WebRadius.control),
          hoverColor: const Color(0xFFFFF1F1),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: WebColors.dangerText,
                ),
                const SizedBox(width: 6),
                Text(
                  '삭제',
                  style: WebTypography.text(
                    size: 13.5,
                    weight: 700,
                    color: WebColors.dangerText,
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

class _FooterButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final bool enabled;
  final bool primary;
  final bool busy;
  final VoidCallback onTap;

  const _FooterButton({
    this.buttonKey,
    required this.label,
    required this.enabled,
    required this.onTap,
    this.primary = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (primary) {
      content = Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: WebGradients.brand,
          borderRadius: BorderRadius.circular(WebRadius.control),
          boxShadow: WebShadows.cta,
        ),
        child: busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const WebSpinner(
                    size: 16,
                    arcColor: Colors.white,
                    trackColor: Color(0x66FFFFFF),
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
                label,
                style: WebTypography.text(
                  size: 14,
                  weight: 800,
                  color: Colors.white,
                ),
              ),
      );
    } else {
      content = Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: WebColors.surface,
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
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: InkWell(
          key: buttonKey,
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(WebRadius.control),
          child: content,
        ),
      ),
    );
  }
}

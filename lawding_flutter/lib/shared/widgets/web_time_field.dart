import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/calendar/calendar_formatters.dart';
import '../theme/web_tokens.dart';

/// 드롭다운이 필드의 어느 쪽에 붙을지 — 왼쪽 칸(시작 시간)은 left, 오른쪽 칸은 right
enum WebTimeFieldAlign { left, right }

/// 웹 `components/pickers.tsx` 의 `TimeField` 1:1 이식 — 커스텀 시간(시·분) 드롭다운.
///
/// · 버튼: 높이 48(compact 44), radius 16, `오전 9:00` 형태 13/600(compact 12)
/// · 누르면 필드 아래(공간이 없으면 위)에 폭 188·높이 224 패널 — 시 24개(오전/오후) · 분 5분 간격
/// · 선택된 항목 `--brand-soft` 배경 + `--brand-deep` 800, 바깥을 누르면 닫힘
/// · 기본 분 간격 5분(`minuteStep`), 고른 시/분은 즉시 [onChange] 로 알린다
class WebTimeField extends StatefulWidget {
  final TimeValue value;
  final ValueChanged<TimeValue> onChange;
  final String label;
  final int minuteStep;
  final bool disabled;
  final WebTimeFieldAlign align;
  final bool compact;

  const WebTimeField({
    super.key,
    required this.value,
    required this.onChange,
    required this.label,
    this.minuteStep = 5,
    this.disabled = false,
    this.align = WebTimeFieldAlign.right,
    this.compact = false,
  });

  @override
  State<WebTimeField> createState() => _WebTimeFieldState();
}

class _WebTimeFieldState extends State<WebTimeField> {
  final GlobalKey _fieldKey = GlobalKey();
  final ValueNotifier<TimeValue> _shownValue = ValueNotifier(
    const TimeValue(0, 0),
  );
  OverlayEntry? _entry;
  ScrollController? _hourController;
  ScrollController? _minuteController;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _shownValue.value = widget.value;
  }

  static const double _panelWidth = 188;
  static const double _panelHeight = 224;
  static const double _itemExtent = 34;

  List<int> get _minutes {
    final step = math.max(1, widget.minuteStep);
    final list = <int>[];
    for (var m = 0; m < 60; m += step) {
      list.add(m);
    }
    return list;
  }

  int _nearestMinuteIndexFor(TimeValue value) {
    final minutes = _minutes;
    var best = 0;
    for (var i = 0; i < minutes.length; i++) {
      if ((minutes[i] - value.m).abs() <
          (minutes[best] - value.m).abs()) {
        best = i;
      }
    }
    return best;
  }

  @override
  void didUpdateWidget(covariant WebTimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 드롭다운은 ValueListenableBuilder 로 그린다 — 빌드 도중 알리지 않도록 프레임 뒤에 값만 맞춘다
    // (상한 보정으로 값이 되돌아간 경우 등)
    final next = widget.value;
    if (_shownValue.value != next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _shownValue.value = next;
      });
    }
  }

  @override
  void dispose() {
    _removeEntry();
    _shownValue.dispose();
    super.dispose();
  }

  void _removeEntry() {
    _entry?.remove();
    _entry = null;
    _hourController?.dispose();
    _hourController = null;
    _minuteController?.dispose();
    _minuteController = null;
  }

  void _close() {
    if (!_open && _entry == null) return;
    _removeEntry();
    if (mounted) setState(() => _open = false);
  }

  void _toggle() {
    if (widget.disabled) return;
    if (_open) {
      _close();
    } else {
      _openDropdown();
    }
  }

  void _openDropdown() {
    final box =
        _fieldKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.of(context).size;

    double left = widget.align == WebTimeFieldAlign.left
        ? offset.dx
        : offset.dx + box.size.width - _panelWidth;
    left = left
        .clamp(8.0, math.max(8.0, screen.width - _panelWidth - 8.0))
        .toDouble();
    var top = offset.dy + box.size.height + 6;
    if (top + _panelHeight + 8 > screen.height) {
      top = math.max(8.0, offset.dy - _panelHeight - 6);
    }

    final hourIndex = math.min(23, math.max(0, widget.value.h));
    final minuteIndex = _nearestMinuteIndexFor(widget.value);
    const maxOffset = 24 * _itemExtent - _panelHeight + 12;
    _hourController = ScrollController(
      initialScrollOffset: (hourIndex * _itemExtent - 95)
          .clamp(0.0, math.max(0.0, maxOffset))
          .toDouble(),
    );
    final maxMinuteOffset = _minutes.length * _itemExtent - _panelHeight + 12;
    _minuteController = ScrollController(
      initialScrollOffset: (minuteIndex * _itemExtent - 95)
          .clamp(0.0, math.max(0.0, maxMinuteOffset))
          .toDouble(),
    );

    _entry = OverlayEntry(
      builder: (_) => _buildPanel(left, top),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    setState(() => _open = true);
  }

  Widget _buildPanel(double left, double top) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: const ColoredBox(color: Colors.transparent),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: _panelWidth,
          height: _panelHeight,
          child: Material(
            color: Colors.transparent,
            child: Container(
              decoration: BoxDecoration(
                color: WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x290F172A),
                    blurRadius: 36,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: ValueListenableBuilder<TimeValue>(
                valueListenable: _shownValue,
                builder: (context, value, _) => _buildLists(value),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLists(TimeValue value) {
    final minutes = _minutes;
    final nearest = _nearestMinuteIndexFor(value);
    return Row(
      children: [
        Expanded(
          child: ListView.builder(
            key: const ValueKey('time-hour-list'),
            controller: _hourController,
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemExtent: _itemExtent,
            itemCount: 24,
            itemBuilder: (_, h) {
              final selected = h == value.h;
              final label = '${h < 12 ? '오전' : '오후'} ${h % 12 == 0 ? 12 : h % 12}';
              return _option(
                key: ValueKey('time-option-hour-$h'),
                text: label,
                selected: selected,
                onTap: () {
                  final next = TimeValue(h, value.m);
                  _shownValue.value = next;
                  widget.onChange(next);
                },
              );
            },
          ),
        ),
        Container(width: 1, color: WebColors.divider),
        Expanded(
          child: ListView.builder(
            key: const ValueKey('time-minute-list'),
            controller: _minuteController,
            padding: const EdgeInsets.symmetric(vertical: 6),
            itemExtent: _itemExtent,
            itemCount: minutes.length,
            itemBuilder: (_, idx) {
              final m = minutes[idx];
              return _option(
                key: ValueKey('time-option-minute-$m'),
                text: pad2(m),
                selected: idx == nearest,
                onTap: () {
                  final next = TimeValue(value.h, m);
                  _shownValue.value = next;
                  widget.onChange(next);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _option({
    required Key key,
    required String text,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        color: selected ? WebColors.brandSoft : Colors.transparent,
        alignment: Alignment.center,
        child: Text(
          text,
          style: WebTypography.text(
            size: 13,
            weight: selected ? 800 : 400,
            color: selected ? WebColors.brandDeep : WebColors.inkSoft,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final minutes = _minutes;
    final nearestMinute = minutes[_nearestMinuteIndexFor(widget.value)];
    final textColor = widget.disabled ? WebColors.mutedLight : WebColors.inkSoft;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Container(
          key: _fieldKey,
          height: widget.compact ? 44 : 48,
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 10 : 14),
          decoration: BoxDecoration(
            color: widget.disabled ? WebColors.field : WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(
              color: _open && !widget.disabled
                  ? WebColors.brandDeep
                  : WebColors.line,
            ),
            boxShadow: _open && !widget.disabled
                ? const [BoxShadow(color: Color(0x1F0057B8), spreadRadius: 3)]
                : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  formatTimeKo(widget.value.h, nearestMinute),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: widget.compact ? 12 : 13,
                    weight: 600,
                    color: textColor,
                  ),
                ),
              ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: widget.compact ? 12 : 14,
                  color: WebColors.mutedLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

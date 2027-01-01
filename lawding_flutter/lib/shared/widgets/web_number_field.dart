import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/web_tokens.dart';

/// 웹 `components/NumberField.tsx` 1:1 이식 — 커스텀 스타일 숫자 입력.
///
/// · 네이티브 number 스피너 대신 텍스트 입력 + 필터(숫자만 / 소수는 소수점 1개·셋째 자리까지·전체 8자)
/// · 정수는 최대 6자리
/// · 높이 52(`h-13`), radius 16, 테두리 `--line` → 포커스 시 `--brand-deep` + 3px 연파랑 링
/// · 접미사(일·시간·분·명) 13/800 `#8B95A1`
class WebNumberField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChange;
  final String? placeholder;
  final String? suffix;
  final bool allowDecimal;
  final String? semanticLabel;
  final double height;

  const WebNumberField({
    super.key,
    required this.value,
    required this.onChange,
    this.placeholder,
    this.suffix,
    this.allowDecimal = false,
    this.semanticLabel,
    this.height = 52,
  });

  @override
  State<WebNumberField> createState() => _WebNumberFieldState();
}

class _WebNumberInputFormatter extends TextInputFormatter {
  final bool allowDecimal;

  const _WebNumberInputFormatter({required this.allowDecimal});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var next = newValue.text.replaceAll(
      allowDecimal ? RegExp(r'[^0-9.]') : RegExp(r'[^0-9]'),
      '',
    );
    if (allowDecimal) {
      // 소수점은 하나만, 소수 셋째 자리까지
      final firstDot = next.indexOf('.');
      if (firstDot >= 0) {
        final rest = next.substring(firstDot + 1).replaceAll('.', '');
        final cut = rest.length > 3 ? rest.substring(0, 3) : rest;
        next = '${next.substring(0, firstDot + 1)}$cut';
      }
      if (next.length > 8) next = next.substring(0, 8);
    } else if (next.length > 6) {
      next = next.substring(0, 6);
    }
    return TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }
}

class _WebNumberFieldState extends State<WebNumberField> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant WebNumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focusNode.hasFocus;
    final field = Container(
      height: widget.height,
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
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              keyboardType: TextInputType.numberWithOptions(
                decimal: widget.allowDecimal,
              ),
              inputFormatters: [
                _WebNumberInputFormatter(allowDecimal: widget.allowDecimal),
              ],
              onChanged: widget.onChange,
              style: WebTypography.text(
                size: 16,
                weight: 800,
                color: WebColors.ink,
              ),
              cursorColor: WebColors.brandDeep,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: widget.placeholder,
                hintStyle: WebTypography.text(
                  size: 14,
                  weight: 600,
                  color: const Color(0xFF99A3B0),
                ),
              ),
            ),
          ),
          if (widget.suffix != null) ...[
            const SizedBox(width: 8),
            Text(
              widget.suffix!,
              style: WebTypography.text(
                size: 13,
                weight: 800,
                color: WebColors.mutedLight,
              ),
            ),
          ],
        ],
      ),
    );
    if (widget.semanticLabel == null) return field;
    return Semantics(label: widget.semanticLabel, child: field);
  }
}

import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';

/// 웹 `components/ui.tsx` 의 `Switch` 1:1 이식.
/// 트랙 46×26, thumb 20(좌우 3px 여백), 꺼짐 `#D5DAE1` / 켜짐 `--brand-deep`, 비활성 opacity .5.
class WebSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  const WebSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Semantics(
      label: semanticLabel,
      toggled: value,
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: AnimatedContainer(
            duration: WebDurations.switchToggle,
            curve: Curves.easeOut,
            width: 46,
            height: 26,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: value ? WebColors.brandDeep : WebColors.switchOff,
              borderRadius: BorderRadius.circular(WebRadius.pill),
            ),
            child: AnimatedAlign(
              duration: WebDurations.switchToggle,
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: WebShadows.thumb,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

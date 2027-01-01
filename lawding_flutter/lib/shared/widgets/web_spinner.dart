import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';

/// 웹 `components/ui.tsx` 의 `Spinner` 1:1 이식.
/// 2px 회전 링 — 트랙 `--brand-line`, 도는 호 `--brand-deep`.
class WebSpinner extends StatelessWidget {
  final double size;
  final Color? trackColor;
  final Color? arcColor;

  const WebSpinner({
    super.key,
    this.size = 20,
    this.trackColor,
    this.arcColor,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '불러오는 중',
      child: SizedBox(
        width: size,
        height: size,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(
            arcColor ?? WebColors.brandDeep,
          ),
          backgroundColor: trackColor ?? WebColors.brandLine,
        ),
      ),
    );
  }
}

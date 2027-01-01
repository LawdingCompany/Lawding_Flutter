import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';

/// 웹 `components/ui.tsx` 의 `ErrorBanner` 1:1 이식.
///
/// 연빨강 `#FFF5F5` + `#FFD5D8` 테두리 + `#C02A30` 글자 13/600, radius 16,
/// 선택적 「다시 시도」 버튼(흰 배경·`#FFC2C6` 테두리·12/700).
class WebErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const WebErrorBanner({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: WebColors.dangerBg,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.dangerBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: WebColors.dangerText,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: WebTypography.text(
                size: 13,
                weight: 600,
                color: WebColors.dangerText,
                height: 1.4,
              ),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 12),
            Semantics(
              button: true,
              child: InkWell(
                onTap: onRetry,
                borderRadius: BorderRadius.circular(WebRadius.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: WebColors.surface,
                    borderRadius: BorderRadius.circular(WebRadius.pill),
                    border: Border.all(color: const Color(0xFFFFC2C6)),
                  ),
                  child: Text(
                    '다시 시도',
                    style: WebTypography.text(
                      size: 12,
                      weight: 700,
                      color: WebColors.dangerText,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

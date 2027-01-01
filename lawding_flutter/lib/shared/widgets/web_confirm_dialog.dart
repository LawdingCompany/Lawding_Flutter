import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';
import 'web_modal.dart';

/// 확인 모달 톤 — 브랜드(파란 그라데이션) 또는 위험(빨강)
enum WebConfirmTone { brand, danger }

/// 웹 `ConfirmDialog` 1:1 이식 — 제목 17/800 가운데 + 본문 13.5,
/// 아래 2열 `[왼쪽 취소(아니오)][오른쪽 확인(네)]` 순서.
///
/// 기본 버튼 문구는 웹의 연차일수 재설정 확인 모달과 같은 **`아니오` / `네`** 이며,
/// 필요하면 `cancelLabel`·`confirmLabel` 로 바꾼다(예: `취소` / `삭제`).
/// 처리 중([busy])에는 두 버튼이 잠기고 확인 버튼 문구가 「처리 중…」으로 바뀐다.
class WebConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final WebConfirmTone tone;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final double maxWidth;

  const WebConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.cancelLabel = '아니오',
    this.confirmLabel = '네',
    this.tone = WebConfirmTone.brand,
    this.busy = false,
    required this.onCancel,
    required this.onConfirm,
    this.maxWidth = 380,
  });

  @override
  Widget build(BuildContext context) {
    return WebModal(
      maxWidth: maxWidth,
      dismissible: !busy,
      onClose: onCancel,
      bodyPadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: WebTypography.confirmTitle(),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: WebTypography.dialogMessage(),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _DialogButton(
                  label: cancelLabel,
                  onTap: busy ? null : onCancel,
                  isPrimary: false,
                  tone: tone,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DialogButton(
                  label: busy ? '처리 중…' : confirmLabel,
                  onTap: busy ? null : onConfirm,
                  isPrimary: true,
                  tone: tone,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _DialogButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool isPrimary;
  final WebConfirmTone tone;

  const _DialogButton({
    required this.label,
    required this.onTap,
    required this.isPrimary,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final child = SizedBox(
      height: 48,
      child: Center(
        child: Text(
          label,
          style: WebTypography.button(
            color: isPrimary
                ? Colors.white
                : enabled
                ? WebColors.gray
                : WebColors.disabledText,
          ),
        ),
      ),
    );

    if (!isPrimary) {
      return Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(WebRadius.control),
            child: Ink(
              decoration: BoxDecoration(
                color: WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    final decoration = tone == WebConfirmTone.danger
        ? BoxDecoration(
            color: enabled ? WebColors.danger : const Color(0x99E5484D),
            borderRadius: BorderRadius.circular(WebRadius.control),
          )
        : BoxDecoration(
            gradient: WebGradients.brand,
            borderRadius: BorderRadius.circular(WebRadius.control),
            boxShadow: WebShadows.cta,
          );

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(WebRadius.control),
          child: Ink(decoration: decoration, child: child),
        ),
      ),
    );
  }
}

/// [WebConfirmDialog] 를 띄우고 확인(true)·취소·바깥 닫힘(false) 결과를 돌려준다.
Future<bool?> showWebConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String cancelLabel = '아니오',
  String confirmLabel = '네',
  WebConfirmTone tone = WebConfirmTone.brand,
  double maxWidth = 380,
}) {
  return showWebDialogFrame<bool>(
    context: context,
    barrierLabel: title,
    // 웹 ConfirmDialog 는 바깥 클릭·Esc 도 onClose(=취소)로 처리한다
    dismissResult: false,
    panelBuilder: (dialogContext, handleClose) => WebConfirmDialog(
      title: title,
      message: message,
      cancelLabel: cancelLabel,
      confirmLabel: confirmLabel,
      tone: tone,
      maxWidth: maxWidth,
      // 취소(아니오)·X·Esc → false, 확인(네) → true, 바깥 클릭 → null
      onCancel: () => Navigator.of(dialogContext).pop(false),
      onConfirm: () => Navigator.of(dialogContext).pop(true),
    ),
  );
}

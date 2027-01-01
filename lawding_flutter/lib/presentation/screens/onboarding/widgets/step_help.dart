import 'package:flutter/material.dart';

import '../../../../shared/theme/web_tokens.dart';
import '../../../../shared/widgets/web_modal.dart';
import '../onboarding_steps.dart';

/// 웹 `components/StepHelp.tsx` 의 `StepHelpBody` 1:1 이식 — 한 줄 요약 + 불릿 목록.
class StepHelpBody extends StatelessWidget {
  final StepHelpContent content;

  const StepHelpBody({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          content.summary,
          style: WebTypography.text(
            size: 12.5,
            weight: 700,
            color: WebColors.inkSoft,
            height: 1.55,
          ),
        ),
        const SizedBox(height: 10),
        for (final line in content.bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(top: 7),
                  decoration: const BoxDecoration(
                    color: WebColors.brandSky,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line,
                    style: WebTypography.text(
                      size: 12,
                      weight: 400,
                      color: WebColors.muted,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 온보딩 단계별 「?」 도움말 버튼 — 누르면 모달(웹 모바일 바텀시트)로 같은 도움말을 보여 준다.
class StepHelpButton extends StatelessWidget {
  final StepHelpContent content;

  /// 도움말 창 제목 (예: "입사일 도움말")
  final String title;
  final String label;

  const StepHelpButton({
    super.key,
    required this.content,
    required this.title,
    this.label = '도움말 보기',
  });

  Future<void> _open(BuildContext context) {
    return showWebModal<void>(
      context: context,
      title: title,
      maxWidth: 440,
      builder: (dialogContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          StepHelpBody(content: content),
          const SizedBox(height: 20),
          Semantics(
            button: true,
            child: GestureDetector(
              onTap: () => Navigator.of(dialogContext).pop(),
              child: Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WebColors.surface,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  border: Border.all(color: WebColors.line),
                ),
                child: Text(
                  '확인했어요',
                  style: WebTypography.text(
                    size: 14,
                    weight: 700,
                    color: WebColors.gray,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: () => _open(context),
        radius: 18,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: WebColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: WebColors.brandLine),
          ),
          child: const Icon(
            Icons.help_outline_rounded,
            size: 14,
            color: WebColors.brandDeep,
          ),
        ),
      ),
    );
  }
}

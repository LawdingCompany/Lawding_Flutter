import 'package:flutter/material.dart';

import '../../../../domain/calendar/terms_content.dart';
import '../../../../shared/theme/web_tokens.dart';

/// 웹 `components/TermsStep.tsx` 1:1 이식 — 온보딩 1단계 약관 동의.
///
/// · 「전체 동의」 카드 + 필수 3항목(서비스 이용약관·개인정보 수집·이용·통계 활용)
/// · 각 항목 오른쪽 「내용」 토글로 그 줄 아래 인라인 아코디언(시행일·요약·섹션 문단)
/// · 체크 영역과 펼침 토글을 분리해 펼칠 때 체크가 바뀌지 않는다
class TermsStep extends StatefulWidget {
  final TermsAgreement value;
  final ValueChanged<TermsAgreement> onChange;

  const TermsStep({super.key, required this.value, required this.onChange});

  @override
  State<TermsStep> createState() => _TermsStepState();
}

class _TermsStepState extends State<TermsStep> {
  final Map<TermsKey, bool> _expanded = {
    TermsKey.service: false,
    TermsKey.privacy: false,
    TermsKey.analytics: false,
  };

  IconData _iconOf(TermsKey key) {
    switch (key) {
      case TermsKey.service:
        return Icons.description_outlined;
      case TermsKey.privacy:
        return Icons.verified_user_outlined;
      case TermsKey.analytics:
        return Icons.bar_chart_rounded;
    }
  }

  void _toggleAll() {
    final next = !widget.value.allAgreed;
    widget.onChange(
      TermsAgreement(service: next, privacy: next, analytics: next),
    );
  }

  void _toggleOne(TermsKey key) {
    switch (key) {
      case TermsKey.service:
        widget.onChange(widget.value.copyWith(service: !widget.value.service));
        break;
      case TermsKey.privacy:
        widget.onChange(widget.value.copyWith(privacy: !widget.value.privacy));
        break;
      case TermsKey.analytics:
        widget.onChange(
          widget.value.copyWith(analytics: !widget.value.analytics),
        );
        break;
    }
  }

  void _toggleExpanded(TermsKey key) {
    setState(() {
      _expanded[key] = !(_expanded[key] ?? false);
    });
  }

  bool _checkedOf(TermsKey key) {
    switch (key) {
      case TermsKey.service:
        return widget.value.service;
      case TermsKey.privacy:
        return widget.value.privacy;
      case TermsKey.analytics:
        return widget.value.analytics;
    }
  }

  Widget _checkMark({required bool checked, bool large = false}) {
    final size = large ? 24.0 : 20.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? WebColors.brandDeep : WebColors.surface,
        shape: BoxShape.circle,
        border: Border.all(
          color: checked ? WebColors.brandDeep : const Color(0xFFC9CED6),
          width: 2,
        ),
      ),
      child: checked
          ? Icon(
              Icons.check_rounded,
              size: large ? 14 : 12,
              color: Colors.white,
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.value.allAgreed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 전체 동의
        Semantics(
          button: true,
          checked: all,
          child: GestureDetector(
            key: const ValueKey('terms-all'),
            behavior: HitTestBehavior.opaque,
            onTap: _toggleAll,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: all ? WebColors.brandSoft : WebColors.surface,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(
                  color: all ? WebColors.brandDeep : WebColors.line,
                ),
                boxShadow: all
                    ? const [
                        BoxShadow(color: Color(0x1A0057B8), spreadRadius: 3),
                      ]
                    : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _checkMark(checked: all, large: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '전체 동의',
                          style: WebTypography.text(
                            size: 15,
                            weight: 800,
                            color: all ? WebColors.brandDeep : WebColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '이용약관, 개인정보 수집·이용, 통계 활용에 모두 동의합니다.',
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 400,
                            color: WebColors.muted,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 약관 문서 3개
        Container(
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(color: WebColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var idx = 0; idx < termsDocs.length; idx++)
                _buildDoc(idx, termsDocs[idx]),
            ],
          ),
        ),
        const SizedBox(height: 12),

        Text.rich(
          TextSpan(
            style: WebTypography.text(
              size: 11.5,
              weight: 400,
              color: WebColors.muted,
              height: 1.55,
            ),
            children: const [
              TextSpan(text: '서비스를 이용하려면 '),
              TextSpan(
                text: '서비스 이용약관',
                style: TextStyle(fontWeight: FontWeight.w800, color: WebColors.gray),
              ),
              TextSpan(text: ', '),
              TextSpan(
                text: '개인정보 수집·이용',
                style: TextStyle(fontWeight: FontWeight.w800, color: WebColors.gray),
              ),
              TextSpan(text: ', '),
              TextSpan(
                text: '통계 활용',
                style: TextStyle(fontWeight: FontWeight.w800, color: WebColors.gray),
              ),
              TextSpan(text: ' 세 항목에 모두 동의해 주셔야 합니다.'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDoc(int idx, TermsDoc item) {
    final checked = _checkedOf(item.key);
    final open = _expanded[item.key] ?? false;
    final keyName = item.key.name;

    return Container(
      decoration: BoxDecoration(
        color: checked
            ? WebColors.brandSoft.withValues(alpha: 0.45)
            : Colors.transparent,
        border: idx > 0
            ? const Border(top: BorderSide(color: WebColors.divider))
            : null,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    checked: checked,
                    child: GestureDetector(
                      key: ValueKey('terms-$keyName'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _toggleOne(item.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            _checkMark(checked: checked),
                            const SizedBox(width: 10),
                            Icon(
                              _iconOf(item.key),
                              size: 16,
                              color: WebColors.brandSky,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '[필수] ',
                                      style: WebTypography.text(
                                        size: 12,
                                        weight: 900,
                                        color: WebColors.brandDeep,
                                      ),
                                    ),
                                    TextSpan(
                                      text: item.title,
                                      style: WebTypography.text(
                                        size: 13,
                                        weight: 800,
                                        color: WebColors.ink,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  button: true,
                  label: '${item.title} 내용 ${open ? '접기' : '펼치기'}',
                  child: GestureDetector(
                    key: ValueKey('terms-toggle-$keyName'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleExpanded(item.key),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: open ? WebColors.brandSoft : WebColors.surface,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                        border: Border.all(
                          color:
                              open ? WebColors.brandDeep : WebColors.brandLine,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            open ? '접기' : '내용',
                            style: WebTypography.text(
                              size: 11.5,
                              weight: 800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                          const SizedBox(width: 2),
                          AnimatedRotation(
                            turns: open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: const Icon(
                              Icons.expand_more_rounded,
                              size: 16,
                              color: WebColors.brandDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (open)
            Container(
              key: ValueKey('terms-panel-$keyName'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              decoration: const BoxDecoration(
                color: Color(0xD9FFFFFF),
                border: Border(top: BorderSide(color: WebColors.divider)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '시행일 ${item.effectiveDate}',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 700,
                      color: WebColors.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.summary,
                    style: WebTypography.text(
                      size: 13,
                      weight: 800,
                      color: WebColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final section in item.sections)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            section.heading,
                            style: WebTypography.text(
                              size: 12,
                              weight: 800,
                              color: WebColors.brandDeep,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final line in section.body)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                line,
                                style: WebTypography.text(
                                  size: 12,
                                  weight: 400,
                                  color: WebColors.gray,
                                  height: 1.6,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Text(
                    '더 궁금한 점이 있으면 서비스 내 피드백으로 문의해 주십시오.',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 400,
                      color: WebColors.muted,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

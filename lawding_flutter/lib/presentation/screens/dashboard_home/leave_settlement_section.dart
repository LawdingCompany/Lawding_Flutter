import 'package:flutter/material.dart';

import '../../../shared/theme/web_tokens.dart';
import 'leave_settlement_modal.dart';

/// 대시보드의 「퇴사할 때 내 연차수당 챙기기」 배너 카드 — 웹 `LeaveSettlementSection.tsx` 1:1.
/// 부담 없이 눌러볼 수 있도록 정산 비교 모달만 연다(실제 회원 탈퇴·계정 변경 없음).
class LeaveSettlementSection extends StatelessWidget {
  /// 테스트 결정성을 위해 모달로 전달할 오늘 날짜
  final DateTime? initialToday;

  const LeaveSettlementSection({super.key, this.initialToday});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        final left = Row(
            crossAxisAlignment: wide
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Container(
                width: wide ? 48 : 44,
                height: wide ? 48 : 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  border: Border.all(color: WebColors.brandLine),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x240057B8),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.savings_rounded,
                  size: 22,
                  color: WebColors.brandDeep,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '퇴사할 때 내 연차수당 챙기기',
                      style: WebTypography.text(
                        size: wide ? 17 : 15.5,
                        weight: 900,
                        color: WebColors.ink,
                        height: 1.3,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '퇴사(예정)일을 고르면 입사일 기준과 회계연도 기준으로 연차를 비교해 차이를 알려드려요 (2017.5.30 이후 입사자)',
                      style: WebTypography.text(
                        size: 12,
                        weight: 600,
                        color: WebColors.gray,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        final button = Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('open-leave-settlement'),
              onTap: () => showLeaveSettlementModal(
                context,
                initialToday: initialToday,
              ),
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                height: 44,
                width: wide ? null : double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  gradient: WebGradients.brand,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  boxShadow: WebShadows.cta,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '정산 비교해 보기',
                      style: WebTypography.text(
                        size: 13.5,
                        weight: 800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          );

        return Container(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 24 : 16,
            vertical: wide ? 20 : 16,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(WebRadius.card),
            border: Border.all(color: WebColors.brandLine),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFEBF5FF),
                Color(0xFFFFFFFF),
                Color(0xFFF2F9F5),
              ],
              stops: [0.0, 0.58, 1.0],
            ),
            boxShadow: WebShadows.card,
          ),
          child: wide
              ? Row(
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: 20),
                    button,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [left, const SizedBox(height: 14), button],
                ),
        );
      },
    );
  }
}

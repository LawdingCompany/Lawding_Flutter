import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/web_tokens.dart';
import '../../../providers/calendar_data_controller.dart';
import '../../../providers/pending_accrual_controller.dart';
import '../../../providers/providers.dart';

/// 미확인 연차(도래 확인·입력) 상단 앰버 배너 — 웹 CalendarPage 의 한 줄 배너 1:1.
///
/// · `leaveSetupRequired=true` 면 보이지 않는다(미입력 안내가 우선)
/// · 미확인 연차가 있으면 캘린더·대시보드 위에 뜨고, 「입력하기」로 닫아 둔 팝업을 다시 연다
/// · 설정 탭에서는 보여 주지 않는다
class PendingAccrualBanner extends ConsumerWidget {
  const PendingAccrualBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingAccrualProvider);
    final me = ref.watch(calendarDataProvider.select((s) => s.me));
    if (!ref.watch(calendarAuthStateProvider)) return const SizedBox.shrink();
    if (pending.count == 0) return const SizedBox.shrink();
    if (me?.leaveSetupRequired ?? false) return const SizedBox.shrink();
    if (me?.needsOnboarding ?? true) return const SizedBox.shrink();

    final count = pending.count;
    final message = count == 1
        ? '이번 연도에 발생한 연차를 입력하지 않았어요. 입력해 주세요.'
        : '이번 연도에 발생한 연차 $count건을 입력하지 않았어요. 입력해 주세요.';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
      key: const ValueKey('pending-accrual-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: WebColors.amberBg,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.amberBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: WebColors.amberIcon,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.amberText,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('pending-accrual-banner-open'),
              onTap: () => ref.read(pendingAccrualProvider.notifier).reopen(),
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WebColors.brandDeep,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  '입력하기',
                  style: WebTypography.text(
                    size: 12,
                    weight: 800,
                    color: Colors.white,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

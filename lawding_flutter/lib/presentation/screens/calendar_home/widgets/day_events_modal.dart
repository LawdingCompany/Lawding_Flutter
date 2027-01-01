import 'package:flutter/material.dart';

import '../../../../domain/calendar/calendar_formatters.dart';
import '../../../../domain/entities/calendar_event.dart';
import '../../../../shared/theme/web_tokens.dart';
import '../../../../shared/widgets/web_modal.dart';
import 'event_card.dart';

/// 웹 `DayEventsModal` 1:1 — `+N개 더보기` 로 여는 그 날짜 전체 일정 모달(최대 폭 440).
///
/// · 제목 `{M월 D일 (요일)} 일정` + 회색 개수 배지 `{n}개`
/// · 각 일정 = 파스텔 카드(도트·제목·연차 사용시간 배지·기간·메모 2줄)
/// · 일정을 누르면 이 모달을 닫고 수정 모달로 이어진다([onSelect])
/// · 빈 목록 「등록된 일정이 없어요」 · 아래 「일정을 누르면 수정할 수 있어요.」
Future<void> showDayEventsModal(
  BuildContext context, {
  required DateTime date,
  required List<CalendarEventEntity> events,
  required double? avgDailyWorkHours,
  required ValueChanged<CalendarEventEntity> onSelect,
}) {
  return showWebDialogFrame<void>(
    context: context,
    barrierLabel: '${formatMonthDay(date)} 일정',
    panelBuilder: (dialogContext, handleClose) {
      return WebModal(
        maxWidth: 440,
        onClose: handleClose,
        titleWidget: Row(
          children: [
            Flexible(
              child: Text(
                '${formatMonthDay(date)} 일정',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WebTypography.modalTitle(),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              key: const ValueKey('day-events-count'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: WebColors.chipBg,
                borderRadius: BorderRadius.circular(WebRadius.pill),
              ),
              child: Text(
                '${events.length}개',
                style: WebTypography.text(
                  size: 11,
                  weight: 800,
                  color: WebColors.gray,
                ),
              ),
            ),
          ],
        ),
        bodyPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          key: const ValueKey('day-events-modal'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (events.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    '등록된 일정이 없어요',
                    style: WebTypography.text(
                      size: 12.5,
                      weight: 700,
                      color: WebColors.mutedLight,
                    ),
                  ),
                ),
              )
            else
              for (var i = 0; i < events.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                CalendarEventCard(
                  cardKey: ValueKey('day-event-${events[i].id}'),
                  event: events[i],
                  avgDailyWorkHours: avgDailyWorkHours,
                  onTap: () {
                    Navigator.of(dialogContext).pop();
                    onSelect(events[i]);
                  },
                ),
              ],
            const SizedBox(height: 4),
            Center(
              child: Text(
                '일정을 누르면 수정할 수 있어요.',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 600,
                  color: WebColors.muted,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

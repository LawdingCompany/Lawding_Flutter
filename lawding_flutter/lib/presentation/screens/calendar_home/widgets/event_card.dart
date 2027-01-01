import 'package:flutter/material.dart';

import '../../../../domain/calendar/calendar_math.dart';
import '../../../../domain/entities/calendar_event.dart';
import '../../../../shared/theme/event_colors.dart';
import '../../../../shared/theme/web_tokens.dart';

/// 웹 `.ld-ev-card` 1:1 — 파스텔 배경 + 1px 같은 계열 선, 도트·제목·(연차면)사용시간 배지·기간·메모 2줄.
/// 선택한 날짜 카드 목록과 `+N개 더보기` 모달이 함께 쓴다.
class CalendarEventCard extends StatelessWidget {
  final CalendarEventEntity event;
  final double? avgDailyWorkHours;
  final VoidCallback onTap;
  final Key? cardKey;

  const CalendarEventCard({
    super.key,
    required this.event,
    required this.avgDailyWorkHours,
    required this.onTap,
    this.cardKey,
  });

  @override
  Widget build(BuildContext context) {
    final spec = EventColors.resolve(
      color: event.color,
      isLeaveEvent: event.isLeaveEvent,
    );
    return Semantics(
      button: true,
      label: '${event.title}, ${eventRangeText(event)}',
      child: InkWell(
        key: cardKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.eventCard),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: spec.bg,
            borderRadius: BorderRadius.circular(WebRadius.eventCard),
            border: Border.all(color: spec.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: spec.dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      event.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WebTypography.text(
                        size: 13.5,
                        weight: 800,
                        color: WebColors.ink,
                      ),
                    ),
                  ),
                  if (event.isLeaveEvent) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(WebRadius.pill),
                      ),
                      child: Text(
                        formatLeaveDuration(
                          event.usedLeaveMinutes,
                          avgDailyWorkHours,
                        ),
                        style: WebTypography.text(
                          size: 11,
                          weight: 800,
                          color: spec.text,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 12,
                    color: WebColors.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      eventRangeText(event),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WebTypography.text(
                        size: 11.5,
                        weight: 600,
                        color: WebColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (event.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  event.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 400,
                    color: WebColors.gray,
                    height: 1.55,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

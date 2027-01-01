import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../domain/entities/leave_dashboard.dart';
import '../../presentation/providers/providers.dart';
import 'calendar_widget_sync.dart';
import 'widget_service.dart';

/// 대시보드 데이터를 받을 때마다 홈 위젯 6종(2×2·중형·캘린더·다음 일정·대형)을 갱신한다.
///
/// 기존 `DashboardScreen` 이 하던 위젯 동기화를 웹 1:1 대시보드(`WebDashboardView`)로 옮긴 것 —
/// 위젯 데이터 소스(remainingLeaveMinutes·avgDailyWorkHours·최근 사용)는 그대로라 위젯 코드는 바뀌지 않는다.
/// 실패(테스트 환경의 플러그인 없음 등)는 조용히 무시한다 — 화면 표시를 막지 않는다.
class HomeWidgetDashboardSync {
  HomeWidgetDashboardSync._();

  static Future<void> sync(WidgetRef ref, LeaveDashboard value) async {
    try {
      await CalendarWidgetSync(
        ref.read(getHolidaysUseCaseProvider),
        ref.read(getCalendarEventsUseCaseProvider),
      ).sync();
    } catch (_) {
      // 위젯 동기화 실패는 무시
    }
    try {
      final totalHours = value.remainingLeaveMinutes ~/ 60;
      final daysDouble = value.avgDailyWorkHours > 0
          ? value.remainingLeaveMinutes / 60 / value.avgDailyWorkHours
          : 0.0;
      final daysStr = daysDouble
          .toStringAsFixed(3)
          .replaceAll(RegExp(r'\.?0+$'), '');
      await WidgetService.save('widgetDays', daysStr);
      await WidgetService.save('widgetTotalHours', totalHours);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final upcoming =
          value.recentLeaveUsages.where((u) {
            final dt = DateTime.parse(u.startDatetime);
            return !DateTime(dt.year, dt.month, dt.day).isBefore(today);
          }).toList()..sort(
            (a, b) => a.startDatetime.compareTo(b.startDatetime),
          );
      String fmtDate(RecentLeaveUsage u) {
        final dt = DateTime.parse(u.startDatetime);
        return '${dt.month}월 ${dt.day}일';
      }

      String fmtType(RecentLeaveUsage u) {
        final h = u.usedLeaveMinutes / 60;
        final hStr = (h % 1 == 0) ? '${h.toInt()}' : h.toStringAsFixed(1);
        return '$hStr시간 사용 예정';
      }

      String fmtDDay(RecentLeaveUsage u) {
        final dt = DateTime.parse(u.startDatetime);
        final leaveDay = DateTime(dt.year, dt.month, dt.day);
        final diff = leaveDay.difference(today).inDays;
        return diff == 0 ? 'D-Day' : 'D-$diff';
      }

      await WidgetService.save(
        'widgetMediumNextDate',
        upcoming.isNotEmpty ? fmtDate(upcoming[0]) : null,
      );
      await WidgetService.save(
        'widgetMediumNextType',
        upcoming.isNotEmpty ? fmtType(upcoming[0]) : null,
      );
      await WidgetService.save(
        'widgetMediumAfterNextDate',
        upcoming.length >= 2 ? fmtDate(upcoming[1]) : null,
      );
      await WidgetService.save(
        'widgetMediumAfterNextType',
        upcoming.length >= 2 ? fmtType(upcoming[1]) : null,
      );
      await WidgetService.save(
        'widgetCalNextDDay',
        upcoming.isNotEmpty ? fmtDDay(upcoming[0]) : null,
      );
      await WidgetService.save(
        'widgetCalAfterDDay',
        upcoming.length >= 2 ? fmtDDay(upcoming[1]) : null,
      );
      await WidgetService.save(
        'widgetNextDateIso',
        upcoming.isNotEmpty
            ? upcoming[0].startDatetime.substring(0, 10)
            : null,
      );
      await WidgetService.save(
        'widgetAfterNextDateIso',
        upcoming.length >= 2
            ? upcoming[1].startDatetime.substring(0, 10)
            : null,
      );
      await WidgetService.save(
        'widgetThirdDate',
        upcoming.length >= 3 ? fmtDate(upcoming[2]) : null,
      );
      await WidgetService.save(
        'widgetThirdType',
        upcoming.length >= 3 ? fmtType(upcoming[2]) : null,
      );
      await WidgetService.save(
        'widgetThirdDateIso',
        upcoming.length >= 3
            ? upcoming[2].startDatetime.substring(0, 10)
            : null,
      );
      await WidgetService.save(
        'widgetNextEndIso',
        upcoming.isNotEmpty ? upcoming[0].endDatetime.substring(0, 10) : null,
      );
      await WidgetService.save(
        'widgetAfterNextEndIso',
        upcoming.length >= 2
            ? upcoming[1].endDatetime.substring(0, 10)
            : null,
      );
      await WidgetService.save(
        'widgetThirdEndIso',
        upcoming.length >= 3 ? upcoming[2].endDatetime.substring(0, 10) : null,
      );
      final totalMinutes = value.totalLeaveMinutes;
      final usedMinutes = (totalMinutes - value.remainingLeaveMinutes).clamp(
        0,
        totalMinutes,
      );
      final totalDaysDouble = value.avgDailyWorkHours > 0
          ? totalMinutes / 60 / value.avgDailyWorkHours
          : 0.0;
      final totalDaysStr = totalDaysDouble
          .toStringAsFixed(3)
          .replaceAll(RegExp(r'\.?0+$'), '');
      final usageRateStr = totalMinutes > 0
          ? '${(usedMinutes / totalMinutes * 100).toStringAsFixed(1)}%'
          : '0.0%';
      final progressPct = totalMinutes > 0
          ? (usedMinutes * 100 ~/ totalMinutes)
          : 0;
      await WidgetService.save('widgetLargeTotalDays', totalDaysStr);
      await WidgetService.save('widgetLargeUsageRate', usageRateStr);
      await WidgetService.save('widgetLargeProgressPct', progressPct);
      await WidgetService.save(
        'widgetLargePeriod',
        '${value.leavePeriodStartDate} ~ ${value.leavePeriodEndDate}',
      );
      await WidgetService.save('widgetLargeExpiry', value.leavePeriodEndDate);
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetSmallRemain',
        iOSName: 'LawdingWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetMediumSchedule',
        iOSName: 'LawdingWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetMediumPlus',
        iOSName: 'LawdingCalendarWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetSmallNext',
        iOSName: 'LawdingNextWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetLargeOverview',
        iOSName: 'LawdingLargeWidget',
      );
    } catch (_) {
      // 위젯 동기화 실패는 무시
    }
  }

  /// 로그아웃·계정 변경 시 홈 위젯 데이터를 비운다 (기존 설정 화면 로그아웃 로직 유지)
  static Future<void> clear() async {
    try {
      for (final key in [
        'widgetDays',
        'widgetTotalHours',
        'widgetMediumNextDate',
        'widgetMediumNextType',
        'widgetMediumAfterNextDate',
        'widgetMediumAfterNextType',
        'widgetCalNextDDay',
        'widgetCalAfterDDay',
        CalendarWidgetSync.dataKey,
      ]) {
        await WidgetService.save(key, null);
      }
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetSmallRemain',
        iOSName: 'LawdingWidget',
      );
      await HomeWidget.updateWidget(
        androidName: 'LawdingWidgetMediumSchedule',
        iOSName: 'LawdingWidget',
      );
      await HomeWidget.updateWidget(
        androidName: CalendarWidgetSync.androidName,
        iOSName: CalendarWidgetSync.iOSName,
      );
    } catch (_) {
      // 무시
    }
  }
}

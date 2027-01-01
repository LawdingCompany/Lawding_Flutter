import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calendar/calendar_formatters.dart';
import '../../../domain/calendar/calendar_math.dart';
import '../../../domain/calendar/leave_dashboard_calc.dart';
import '../../../domain/entities/leave_accrual.dart';
import '../../../domain/entities/leave_dashboard.dart';
import '../../../infrastructure/services/home_widget_dashboard_sync.dart';
import '../../../shared/theme/event_colors.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_error_banner.dart';
import '../../../shared/widgets/web_spinner.dart';
import '../../../shared/widgets/web_toast.dart';
import '../../providers/calendar_data_controller.dart';
import '../../providers/providers.dart';
import 'leave_settlement_section.dart';
import 'monthly_expiry_queue.dart';
import 'widgets/pending_accrual_banner.dart';

/// 웹 `pages/CalendarPage/DashboardView.tsx` 1:1 이식 — 대시보드(연차 현황) 탭.
///
/// · 히어로(남은 연차) + 요약 4카드(총 발생·사용·남은·만료 예정)
/// · 퇴사 연차수당 배너(`(2017.5.30 이후 입사자)`) → `LeaveSettlementModal`
/// · 연차별 현황(월차/연차 카드 — 발생분이 있는 구분만. 연차 전용이면 월차 UI 없음)
/// · 월차 만료일 2칸 세그먼트(회계연도 기준 + 활성 월차 보유자만) — 0ms 낙관적 즉시 토글 + 백그라운드 PATCH(실패 시 롤백)
/// · 연차 정보 4행 · 최근 연차 사용 내역(일정 색 도트)
/// · 데이터는 [calendarDataProvider] 공유 캐시에서 읽는다(탭을 오갈 때 재조회 0회)
class WebDashboardView extends ConsumerStatefulWidget {
  /// 「연차일수 재설정」 — 부모가 재설정 모달을 연다
  final VoidCallback? onOpenLeaveReset;

  /// 홈 위젯 동기화 (테스트에서는 끈다)
  final bool enableWidgetSync;

  /// 테스트 결정성을 위해 오늘 날짜를 고정할 수 있다(퇴사 정산 모달 기본값)
  final DateTime? initialToday;

  const WebDashboardView({
    super.key,
    this.onOpenLeaveReset,
    this.enableWidgetSync = true,
    this.initialToday,
  });

  @override
  ConsumerState<WebDashboardView> createState() => _WebDashboardViewState();
}

class _WebDashboardViewState extends ConsumerState<WebDashboardView> {
  MonthlyExpiryQueue? _expiryQueue;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(calendarDataProvider.notifier).loadDashboard();
    });
  }

  MonthlyExpiryQueue _queue() {
    final existing = _expiryQueue;
    if (existing != null) return existing;
    final queue = MonthlyExpiryQueue(
      readDashboard: () => ref.read(calendarDataProvider).dashboard,
      applyDashboard: (next) {
        ref.read(calendarDataProvider.notifier).applyDashboard(next);
      },
      save: (value) => ref
          .read(leavePolicyRepositoryProvider)
          .updateMonthlyExpiry(useFiscalYearExpiry: value),
      onError: (message) {
        if (!mounted) return;
        WebToast.show(context, message, tone: WebToastTone.error);
      },
    );
    queue.syncFromData(ref.read(calendarDataProvider).dashboard);
    _expiryQueue = queue;
    return queue;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(calendarDataProvider);

    ref.listen<int>(
      calendarDataProvider.select((s) => s.dashboardVersion),
      (prev, next) {
        if (prev != next) {
          ref.read(calendarDataProvider.notifier).loadDashboard();
        }
      },
    );
    ref.listen<LeaveDashboard?>(
      calendarDataProvider.select((s) => s.dashboard),
      (prev, next) {
        _queue().syncFromData(next);
        if (next != null && widget.enableWidgetSync) {
          unawaited(HomeWidgetDashboardSync.sync(ref, next));
        }
      },
    );

    final data = state.dashboard;
    final error = state.dashboardError;
    final loading = data == null && error.isEmpty;
    final refreshing = state.dashboardLoading && data != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final pageWidth = constraints.maxWidth;
        final wide = pageWidth >= 1024;
        final hPad = pageWidth >= 640 ? 24.0 : 16.0;
        final maxContentWidth = pageWidth >= 1280
            ? 1280.0
            : pageWidth >= 1024
            ? 1152.0
            : double.infinity;

        return SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContentWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PendingAccrualBanner(),
                    _buildHeader(
                      context,
                      wide: wide,
                      loading: loading && data == null,
                      refreshing: refreshing,
                    ),
                    gap(12),
                    if (error.isNotEmpty) ...[
                      WebErrorBanner(
                        message: error,
                        onRetry: () => ref
                            .read(calendarDataProvider.notifier)
                            .loadDashboard(force: true),
                      ),
                      gap(12),
                    ],
                    if (loading && data == null) _buildLoadingCard(),
                    if (data != null)
                      ..._buildContent(context, data, wide: wide),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget gap(double h) => SizedBox(height: h);

  Widget _buildHeader(
    BuildContext context, {
    required bool wide,
    required bool loading,
    required bool refreshing,
  }) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: WebColors.brandSoft,
            borderRadius: BorderRadius.circular(WebRadius.pill),
          ),
          child: Text(
            '연차 현황',
            style: WebTypography.text(
              size: 11.5,
              weight: 800,
              color: WebColors.brandDeep,
              height: 1.0,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '내 연차, 이렇게 남아 있어요',
          style: WebTypography.text(
            size: wide ? 22 : 20,
            weight: 900,
            color: WebColors.ink,
            height: 1.35,
            letterSpacing: -0.6,
          ),
        ),
      ],
    );

    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          enabled: !loading,
          child: Opacity(
            opacity: loading ? 0.5 : 1,
            child: InkWell(
              key: const ValueKey('dash-leave-reset'),
              onTap: loading ? null : widget.onOpenLeaveReset,
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: WebColors.brandSoft,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  border: Border.all(color: WebColors.brandLine),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.tune_rounded,
                      size: 14,
                      color: WebColors.brandDeep,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '연차일수 재설정',
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 800,
                        color: WebColors.brandDeep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          enabled: !refreshing,
          child: Opacity(
            opacity: refreshing ? 0.6 : 1,
            child: InkWell(
              key: const ValueKey('dash-refresh'),
              onTap: refreshing
                  ? null
                  : () => ref
                        .read(calendarDataProvider.notifier)
                        .loadDashboard(force: true),
              borderRadius: BorderRadius.circular(WebRadius.pill),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                  border: Border.all(color: WebColors.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.refresh_rounded,
                      size: 15,
                      color: WebColors.gray,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '새로고침',
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 700,
                        color: WebColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [Expanded(child: left), const SizedBox(width: 12), buttons],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        left,
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerRight, child: buttons),
      ],
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 16),
      decoration: _cardDecoration(),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const WebSpinner(size: 20),
          const SizedBox(width: 8),
          Text(
            '연차 현황을 불러오고 있어요…',
            style: WebTypography.text(
              size: 13,
              weight: 700,
              color: WebColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildContent(
    BuildContext context,
    LeaveDashboard data, {
    required bool wide,
  }) {
    final avgHours = data.avgDailyWorkHours;
    final groups = data.leaveGroups;
    final leavePeriod = resolveLeavePeriod(data);
    final periodStart = leavePeriod?.start ?? data.leavePeriodStartDate;
    final periodEnd = leavePeriod?.end ?? data.leavePeriodEndDate;
    final expiringDate = data.expiringLeaveDate ?? periodEnd;
    final usedMinutes = math.max(
      0,
      data.totalLeaveMinutes - data.remainingLeaveMinutes,
    );
    final usedPercent = data.totalLeaveMinutes > 0
        ? math.min(
            100,
            (usedMinutes / data.totalLeaveMinutes * 100).round(),
          )
        : 0;
    // 발생분이 없는 구분(빈 월차 카드)은 그리지 않는다 — 연차 전용 사용자에게 월차 UI를 숨긴다
    final visibleGroups = groups
        .where((group) => group.accruals.isNotEmpty)
        .toList();
    final hasActiveMonthly = visibleGroups.any(
      (group) => group.leaveType == LeaveType.monthly,
    );
    final isFiscalYearBasis = data.leaveAccrualBasis == 2;
    final showMonthlyExpiry = isFiscalYearBasis && hasActiveMonthly;
    final useFiscalYearExpiry = data.useFiscalYearMonthlyExpiry;

    LeaveBalanceGroup? monthlyGroup;
    for (final g in visibleGroups) {
      if (g.leaveType == LeaveType.monthly) {
        monthlyGroup = g;
        break;
      }
    }
    LeaveAccrualItem? monthlyAccrual;
    if (monthlyGroup != null) {
      for (final a in monthlyGroup.accruals) {
        if (a.remainingLeaveMinutes > 0) {
          monthlyAccrual = a;
          break;
        }
      }
      monthlyAccrual ??= monthlyGroup.accruals.isNotEmpty
          ? monthlyGroup.accruals.first
          : null;
    }
    final legalEndDate = monthlyAccrual?.endDate;
    final fiscalYearEndDate = monthlyAccrual?.fiscalYearEndDate;
    final pageWidth = MediaQuery.sizeOf(context).width;

    final children = <Widget>[];

    if (data.leaveSetupRequired) {
      children.add(_buildSetupRequiredCard());
      children.add(gap(16));
    } else {
      // 상단: 히어로(남은 연차) + 요약 카드 4개
      final hero = _HeroCard(
        remainingMinutes: data.remainingLeaveMinutes,
        totalMinutes: data.totalLeaveMinutes,
        usedMinutes: usedMinutes,
        usedPercent: usedPercent,
        avgHours: avgHours,
        periodStart: periodStart,
        periodEnd: periodEnd,
        showRing: wide,
      );
      final stats = Column(
        children: [
          IntrinsicHeight(
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.account_balance_wallet_rounded,
                  tone: _StatTone.sky,
                  label: '총 발생 연차',
                  value: formatLeaveDuration(
                    data.totalLeaveMinutes,
                    avgHours,
                  ),
                  sub:
                      periodStart.isNotEmpty && periodEnd.isNotEmpty
                      ? '${toDotDate(periodStart)} ~ ${toDotDate(periodEnd)}'
                      : '-',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.check_circle_rounded,
                  tone: _StatTone.mint,
                  label: '사용 연차',
                  value: formatLeaveDuration(usedMinutes, avgHours),
                  sub: '총 연차의 $usedPercent%',
                ),
              ),
            ],
          ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.hourglass_top_rounded,
                  tone: _StatTone.brand,
                  label: '남은 연차',
                  value: formatLeaveDuration(
                    data.remainingLeaveMinutes,
                    avgHours,
                  ),
                  sub: '지금 바로 사용할 수 있어요',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.alarm_rounded,
                  tone: _StatTone.rose,
                  label: '만료 예정 연차',
                  value: formatLeaveDuration(
                    data.expiringLeaveMinutes,
                    avgHours,
                  ),
                  sub: expiringDate.isNotEmpty
                      ? '${toDotDate(expiringDate)} 만료'
                      : '만료 예정 없음',
                ),
              ),
            ],
          ),
          ),
        ],
      );
      if (wide) {
        children.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 5, child: hero),
                const SizedBox(width: 12),
                Expanded(flex: 7, child: stats),
              ],
            ),
          ),
        );
      } else {
        children.add(hero);
        children.add(gap(16));
        children.add(stats);
      }
      children.add(gap(16));

      // 퇴사할 때 내 연차수당 챙기기
      children.add(LeaveSettlementSection(initialToday: widget.initialToday));
      children.add(gap(16));

      // 연차별 현황
      if (visibleGroups.isNotEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  '연차별 현황',
                  style: WebTypography.text(
                    size: 14,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
                const Spacer(),
                Text(
                  '발생분 기준으로 계산했어요',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
        );
        children.add(gap(12));
        if (wide && visibleGroups.length > 1) {
          children.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < visibleGroups.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _LeaveGroupCard(
                      group: visibleGroups[i],
                      avgHours: avgHours,
                      split: false,
                      wideScreen: true,
                    ),
                  ),
                ],
              ],
            ),
          );
        } else {
          for (var i = 0; i < visibleGroups.length; i++) {
            if (i > 0) children.add(gap(12));
            children.add(
              _LeaveGroupCard(
                group: visibleGroups[i],
                avgHours: avgHours,
                split: wide && visibleGroups.length == 1,
                wideScreen: wide,
              ),
            );
          }
        }
        children.add(gap(16));
      }
    }

    // 회계연도 월차 만료일 선택 — 회계연도 기준이면서 활성 월차가 있는 사용자에게만 노출
    if (showMonthlyExpiry) {
      children.add(
        _MonthlyExpiryCard(
          useFiscalYearExpiry: useFiscalYearExpiry,
          legalEndDate: legalEndDate,
          fiscalYearEndDate: fiscalYearEndDate,
          wide: pageWidth >= 1024,
          onSelect: (next) => _queue().toggle(next),
        ),
      );
      children.add(gap(16));
    }

    // 하단: 연차 정보 + 최근 사용 내역
    final infoCard = _LeaveInfoCard(
      basis: data.leaveAccrualBasis,
      fiscalYearBaseMonth: data.fiscalYearBaseMonth,
      periodStart: periodStart,
      periodEnd: periodEnd,
      nextAccrualDate: data.nextLeaveAccrualDate,
      avgHours: avgHours,
    );
    final recentCard = _RecentUsagesCard(
      usages: data.recentLeaveUsages,
      avgHours: avgHours,
      wide: wide,
    );
    if (wide) {
      children.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: infoCard),
            const SizedBox(width: 12),
            Expanded(child: recentCard),
          ],
        ),
      );
    } else {
      children.add(infoCard);
      children.add(gap(16));
      children.add(recentCard);
    }
    children.add(gap(24));

    return children;
  }

  Widget _buildSetupRequiredCard() {
    return Container(
      key: const ValueKey('dash-setup-required'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: WebColors.brandSoft,
              borderRadius: BorderRadius.circular(WebRadius.control),
            ),
            child: const Icon(
              Icons.tune_rounded,
              size: 20,
              color: WebColors.brandDeep,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '아직 연차일수가 입력되지 않았어요',
            textAlign: TextAlign.center,
            style: WebTypography.text(
              size: 17,
              weight: 900,
              color: WebColors.ink,
              letterSpacing: -0.34,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(
              '연차 정책이 바뀌어 기존 연차 정보가 초기화됐어요. 이번 연차 기간의 총 연차와 사용한 연차를 입력하면 연차 현황과 캘린더 연차 일정 등록이 바로 활성화돼요.',
              textAlign: TextAlign.center,
              style: WebTypography.text(
                size: 12.5,
                weight: 500,
                color: WebColors.muted,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            button: true,
            child: InkWell(
              key: const ValueKey('dash-setup-reset'),
              onTap: widget.onOpenLeaveReset,
              borderRadius: BorderRadius.circular(WebRadius.control),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  gradient: WebGradients.brand,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  boxShadow: WebShadows.cta,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.tune_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '연차일수 재설정',
                      style: WebTypography.text(
                        size: 13.5,
                        weight: 800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: WebColors.surface,
  borderRadius: BorderRadius.circular(WebRadius.card),
  border: Border.all(color: WebColors.line),
  boxShadow: WebShadows.card,
);

/* ─────────────────────────── 히어로 카드 ─────────────────────────── */

class _HeroCard extends StatelessWidget {
  final int remainingMinutes;
  final int totalMinutes;
  final int usedMinutes;
  final int usedPercent;
  final double avgHours;
  final String periodStart;
  final String periodEnd;
  final bool showRing;

  const _HeroCard({
    required this.remainingMinutes,
    required this.totalMinutes,
    required this.usedMinutes,
    required this.usedPercent,
    required this.avgHours,
    required this.periodStart,
    required this.periodEnd,
    required this.showRing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('dash-hero'),
      padding: EdgeInsets.symmetric(
        horizontal: showRing ? 24 : 20,
        vertical: showRing ? 20 : 24,
      ),
      decoration: BoxDecoration(
        gradient: WebGradients.brand,
        borderRadius: BorderRadius.circular(WebRadius.card),
        boxShadow: const [
          BoxShadow(
            color: Color(0x400057B8),
            blurRadius: 40,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '남은 연차',
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 700,
                        color: const Color(0xCCFFFFFF),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatLeaveDuration(remainingMinutes, avgHours),
                      key: const ValueKey('dash-hero-remaining'),
                      style: WebTypography.text(
                        size: showRing ? 38 : 38,
                        weight: 900,
                        color: Colors.white,
                        height: 1.05,
                        letterSpacing: -1.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '총 ${formatLeaveDuration(totalMinutes, avgHours)} 중 ${formatLeaveDuration(usedMinutes, avgHours)} 사용',
                      style: WebTypography.text(
                        size: 12.5,
                        weight: 600,
                        color: const Color(0xD9FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              if (showRing) ...[
                const SizedBox(width: 16),
                _HeroUsageRing(percent: usedPercent),
              ],
            ],
          ),
          SizedBox(height: showRing ? 10 : 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(WebRadius.pill),
            child: Container(
              height: showRing ? 8 : 12,
              color: const Color(0x40FFFFFF),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (usedPercent.clamp(0, 100)) / 100,
                child: Container(color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                periodStart.isNotEmpty ? toDotDate(periodStart) : '',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 700,
                  color: const Color(0xD9FFFFFF),
                ),
              ),
              Text(
                periodEnd.isNotEmpty ? toDotDate(periodEnd) : '',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 700,
                  color: const Color(0xD9FFFFFF),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroUsageRing extends StatelessWidget {
  final int percent;

  const _HeroUsageRing({required this.percent});

  @override
  Widget build(BuildContext context) {
    final value = percent.clamp(0, 100);
    return Semantics(
      image: true,
      label: '연차 사용률 $value%',
      child: SizedBox(
        width: 88,
        height: 88,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 88,
              height: 88,
              child: CircularProgressIndicator(
                value: value / 100,
                strokeWidth: 7,
                backgroundColor: const Color(0x3DFFFFFF),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$value%',
                  style: WebTypography.text(
                    size: 20,
                    weight: 900,
                    color: Colors.white,
                    height: 1.0,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '사용',
                  style: WebTypography.text(
                    size: 10,
                    weight: 700,
                    color: const Color(0xCCFFFFFF),
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ─────────────────────────── 요약 카드 ─────────────────────────── */

enum _StatTone { sky, mint, brand, rose }

class _StatCard extends StatelessWidget {
  final IconData icon;
  final _StatTone tone;
  final String label;
  final String value;
  final String sub;

  const _StatCard({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
    required this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (tone) {
      _StatTone.sky => (const Color(0xFFE6F4FF), const Color(0xFF0070C9)),
      _StatTone.mint => (const Color(0xFFE7F8F0), const Color(0xFF0E8A5F)),
      _StatTone.brand => (WebColors.brandSoft, WebColors.brandDeep),
      _StatTone.rose => (const Color(0xFFFFF1F1), const Color(0xFFD53A3F)),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(WebRadius.small),
            ),
            child: Icon(icon, size: 17, color: fg),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 20,
                    weight: 900,
                    color: WebColors.ink,
                    height: 1.25,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: WebColors.mutedLight,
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

/* ─────────────────────────── 연차별 현황 카드 ─────────────────────────── */

class _LeaveGroupCard extends StatelessWidget {
  final LeaveBalanceGroup group;
  final double avgHours;
  final bool split;
  final bool wideScreen;

  const _LeaveGroupCard({
    required this.group,
    required this.avgHours,
    required this.split,
    required this.wideScreen,
  });

  @override
  Widget build(BuildContext context) {
    final isMonthly = group.leaveType == LeaveType.monthly;
    final label = isMonthly ? '월차' : '연차';
    final usedPct = group.totalLeaveMinutes > 0
        ? math.min(
            100,
            (group.usedLeaveMinutes / group.totalLeaveMinutes * 100).round(),
          )
        : 0;
    final expiringDate =
        group.expiringDate ??
        (group.remainingLeaveMinutes > 0 ? group.periodEndDate : null);

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '잔여 $label',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 700,
                      color: WebColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatLeaveDuration(group.remainingLeaveMinutes, avgHours),
                    style: WebTypography.text(
                      size: 26,
                      weight: 900,
                      color: WebColors.ink,
                      height: 1.0,
                      letterSpacing: -0.78,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '총 ${formatLeaveDuration(group.totalLeaveMinutes, avgHours)} 중 ${formatLeaveDuration(group.usedLeaveMinutes, avgHours)} 사용',
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(WebRadius.pill),
          child: Container(
            height: 10,
            color: const Color(0xFFE9EEF4),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: usedPct / 100,
              child: Container(
                decoration: BoxDecoration(
                  color: isMonthly ? WebColors.monthlyAccent : null,
                  gradient: isMonthly ? null : WebGradients.brand,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _MiniStat(label: '발생', value: formatLeaveDuration(group.totalLeaveMinutes, avgHours)),
            const SizedBox(width: 8),
            _MiniStat(label: '사용', value: formatLeaveDuration(group.usedLeaveMinutes, avgHours)),
            const SizedBox(width: 8),
            _MiniStat(label: '잔여', value: formatLeaveDuration(group.remainingLeaveMinutes, avgHours)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6F6),
            borderRadius: BorderRadius.circular(WebRadius.small),
          ),
          child: Row(
            children: [
              Text(
                '만료 예정',
                style: WebTypography.text(
                  size: 11.5,
                  weight: 800,
                  color: const Color(0xFFD53A3F),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${formatLeaveDuration(group.expiringLeaveMinutes, avgHours)}${expiringDate != null && expiringDate.isNotEmpty ? ' · ${toDotDate(expiringDate)} 만료' : ''}',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.ink,
                  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ),
        ),
        if (group.nextAccrualDate != null && group.nextAccrualDate!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  '다음 발생일',
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
                const Spacer(),
                Text(
                  toDotDate(group.nextAccrualDate!),
                  style: WebTypography.text(
                    size: 11.5,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    final accrualsBlock = group.accruals.isNotEmpty
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    '발생 내역 ',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 800,
                      color: WebColors.muted,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: WebColors.chipBg,
                      borderRadius: BorderRadius.circular(WebRadius.pill),
                    ),
                    child: Text(
                      '${group.accruals.length}건',
                      style: WebTypography.text(
                        size: 10.5,
                        weight: 700,
                        color: WebColors.gray,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (wideScreen)
                _AccrualTable(accruals: group.accruals, avgHours: avgHours)
              else
                Column(
                  children: [
                    for (var i = 0; i < group.accruals.length; i++) ...[
                      if (i > 0) const SizedBox(height: 6),
                      _AccrualRow(
                        accrual: group.accruals[i],
                        avgHours: avgHours,
                      ),
                    ],
                  ],
                ),
            ],
          )
        : const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final headerLeft = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isMonthly
                          ? const Color(0xFFE6F4FF)
                          : WebColors.brandSoft,
                      borderRadius: BorderRadius.circular(WebRadius.small),
                    ),
                    child: Icon(
                      isMonthly
                          ? Icons.calendar_today_rounded
                          : Icons.date_range_rounded,
                      size: 18,
                      color: isMonthly
                          ? const Color(0xFF0070C9)
                          : WebColors.brandDeep,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 14.5,
                            weight: 800,
                            color: WebColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isMonthly ? '입사 1년 미만 동안 매월 지급' : '근속 1년마다 발생',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 11,
                            weight: 600,
                            color: WebColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final periodPill = Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: WebColors.chipBg,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  '${toDotDate(group.periodStartDate)} ~ ${toDotDate(group.periodEndDate)}',
                  style: WebTypography.text(
                    size: 11,
                    weight: 800,
                    color: WebColors.gray,
                  ),
                ),
              );
              if (constraints.maxWidth < 400) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    headerLeft,
                    const SizedBox(height: 6),
                    periodPill,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: headerLeft),
                  const SizedBox(width: 8),
                  periodPill,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (split)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 340, child: summary),
                Container(
                  width: 1,
                  constraints: const BoxConstraints(minHeight: 120),
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  color: WebColors.line,
                ),
                Expanded(child: accrualsBlock),
              ],
            )
          else ...[
            summary,
            if (group.accruals.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(height: 1, color: WebColors.line),
              const SizedBox(height: 12),
              accrualsBlock,
            ],
          ],
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;

  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: WebColors.field,
          borderRadius: BorderRadius.circular(WebRadius.small),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: WebTypography.text(
                size: 11.5,
                weight: 600,
                color: WebColors.muted,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WebTypography.text(
                size: 13,
                weight: 800,
                color: WebColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccrualTable extends StatelessWidget {
  final List<LeaveAccrualItem> accruals;
  final double avgHours;

  const _AccrualTable({required this.accruals, required this.avgHours});

  @override
  Widget build(BuildContext context) {
    TextStyle headStyle() => WebTypography.text(
      size: 10.5,
      weight: 700,
      color: WebColors.muted,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 224),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 6),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: WebColors.line)),
              ),
              child: Row(
                children: [
                  Expanded(flex: 42, child: Text('발생일 ~ 만료일', style: headStyle())),
                  Expanded(flex: 16, child: Text('지급', style: headStyle())),
                  Expanded(
                    flex: 14,
                    child: Text(
                      '발생',
                      textAlign: TextAlign.right,
                      style: headStyle(),
                    ),
                  ),
                  Expanded(
                    flex: 14,
                    child: Text(
                      '사용',
                      textAlign: TextAlign.right,
                      style: headStyle(),
                    ),
                  ),
                  Expanded(
                    flex: 14,
                    child: Text(
                      '잔여',
                      textAlign: TextAlign.right,
                      style: headStyle(),
                    ),
                  ),
                ],
              ),
            ),
            for (final accrual in accruals)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xB3E5E8EB))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 42,
                      child: Text(
                        '${toDotDate(accrual.startDate)} ~ ${toDotDate(accrual.appliedEndDate)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WebTypography.text(
                          size: 11.5,
                          weight: 800,
                          color: accrual.remainingLeaveMinutes <= 0
                              ? WebColors.mutedLight
                              : WebColors.ink,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 16,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          accrual.grantType?.label ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 10.5,
                            weight: 600,
                            color: WebColors.muted,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 14,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          formatLeaveDuration(
                            accrual.totalLeaveMinutes,
                            avgHours,
                          ),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 800,
                            color: WebColors.ink,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 14,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          formatLeaveDuration(
                            accrual.usedLeaveMinutes,
                            avgHours,
                          ),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 600,
                            color: WebColors.gray,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 14,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          formatLeaveDuration(
                            accrual.remainingLeaveMinutes,
                            avgHours,
                          ),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WebTypography.text(
                            size: 11.5,
                            weight: 800,
                            color: accrual.remainingLeaveMinutes <= 0
                                ? WebColors.mutedLight
                                : WebColors.brandDeep,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AccrualRow extends StatelessWidget {
  final LeaveAccrualItem accrual;
  final double avgHours;

  const _AccrualRow({required this.accrual, required this.avgHours});

  @override
  Widget build(BuildContext context) {
    final empty = accrual.remainingLeaveMinutes <= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: empty ? WebColors.cellOutOfMonth : Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.small),
        border: Border.all(color: WebColors.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${toDotDate(accrual.startDate)} ~ ${toDotDate(accrual.appliedEndDate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 12,
                    weight: 800,
                    color: empty ? WebColors.mutedLight : WebColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${accrual.grantType?.label ?? ''} · 만료 ${toDotDate(accrual.appliedEndDate)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 10.5,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatLeaveDuration(accrual.totalLeaveMinutes, avgHours),
                style: WebTypography.text(
                  size: 12,
                  weight: 800,
                  color: empty ? WebColors.mutedLight : WebColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '사용 ${formatLeaveDuration(accrual.usedLeaveMinutes, avgHours)} · 잔여 ${formatLeaveDuration(accrual.remainingLeaveMinutes, avgHours)}',
                style: WebTypography.text(
                  size: 10.5,
                  weight: 600,
                  color: WebColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ─────────────────────────── 월차 만료일 세그먼트 ─────────────────────────── */

class _MonthlyExpiryCard extends StatelessWidget {
  final bool useFiscalYearExpiry;
  final String? legalEndDate;
  final String? fiscalYearEndDate;
  final bool wide;
  final ValueChanged<bool> onSelect;

  const _MonthlyExpiryCard({
    required this.useFiscalYearExpiry,
    required this.legalEndDate,
    required this.fiscalYearEndDate,
    required this.wide,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                borderRadius: BorderRadius.circular(WebRadius.small),
              ),
              child: const Icon(
                Icons.event_repeat_rounded,
                size: 16,
                color: Color(0xFFD53A3F),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '월차 만료일',
              style: WebTypography.text(
                size: 14,
                weight: 800,
                color: WebColors.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '회사가 월차도 회계연도 말일까지 쓰게 해 줘요',
          style: WebTypography.text(
            size: 13,
            weight: 800,
            color: WebColors.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '법정 만료일은 입사 1주년 전날이지만, 회사 규정에 따라 회계연도 말일까지 월차를 쓸 수 있는 곳도 있어요. 켜면 대시보드와 캘린더의 월차 만료일이 회계연도 말일로 바뀌어요.',
          style: WebTypography.text(
            size: 11.5,
            weight: 500,
            color: WebColors.muted,
            height: 1.5,
          ),
        ),
      ],
    );

    final hasSegment = legalEndDate != null && fiscalYearEndDate != null;
    final segment = hasSegment
        ? Container(
            key: const ValueKey('monthly-expiry-segment'),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: WebColors.chipBg,
              borderRadius: BorderRadius.circular(WebRadius.control),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ExpiryOption(
                    optionKey: const ValueKey('monthly-expiry-legal'),
                    label: '법정 만료일',
                    date: legalEndDate!,
                    active: !useFiscalYearExpiry,
                    onTap: () => onSelect(false),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _ExpiryOption(
                    optionKey: const ValueKey('monthly-expiry-fiscal'),
                    label: '회계연도 말일',
                    date: fiscalYearEndDate!,
                    active: useFiscalYearExpiry,
                    onTap: () => onSelect(true),
                  ),
                ),
              ],
            ),
          )
        : null;

    return Container(
      key: const ValueKey('dash-monthly-expiry-card'),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: info),
                if (segment != null) ...[
                  const SizedBox(width: 24),
                  SizedBox(width: 320, child: segment),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                if (segment != null) ...[const SizedBox(height: 12), segment],
              ],
            ),
    );
  }
}

class _ExpiryOption extends StatelessWidget {
  final Key optionKey;
  final String label;
  final String date;
  final bool active;
  final VoidCallback onTap;

  const _ExpiryOption({
    required this.optionKey,
    required this.label,
    required this.date,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: '$label ${toDotDate(date)}',
      child: InkWell(
        key: optionKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.small),
        child: AnimatedContainer(
          duration: WebDurations.switchToggle,
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: active ? WebColors.brandSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(WebRadius.small),
            // 선택 칸 테두리 0px — 면 채움만
            border: null,
            boxShadow: active ? WebShadows.pill : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WebTypography.text(
                  size: 11.5,
                  weight: 800,
                  color: active ? WebColors.brandDeep : WebColors.gray,
                  letterSpacing: -0.12,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                toDotDate(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WebTypography.text(
                  size: 13,
                  weight: 800,
                  color: active ? WebColors.brandDeep : WebColors.gray,
                  letterSpacing: -0.13,
                ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ─────────────────────────── 연차 정보 카드 ─────────────────────────── */

class _LeaveInfoCard extends StatelessWidget {
  final int basis;
  final int? fiscalYearBaseMonth;
  final String periodStart;
  final String periodEnd;
  final String nextAccrualDate;
  final double avgHours;

  const _LeaveInfoCard({
    required this.basis,
    required this.fiscalYearBaseMonth,
    required this.periodStart,
    required this.periodEnd,
    required this.nextAccrualDate,
    required this.avgHours,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: WebColors.brandSoft,
                  borderRadius: BorderRadius.circular(WebRadius.small),
                ),
                child: const Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: WebColors.brandDeep,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '연차 정보',
                style: WebTypography.text(
                  size: 14,
                  weight: 800,
                  color: WebColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoRow(
            label: '연차 산정 기준',
            value: basis == 2
                ? '회계연도 기준 (${fiscalYearBaseMonth ?? 1}월 시작)'
                : '입사일 기준',
          ),
          const SizedBox(height: 10),
          _InfoRow(
            label: '연차 사용 기간',
            value: periodStart.isNotEmpty && periodEnd.isNotEmpty
                ? '${toDotDate(periodStart)} ~ ${toDotDate(periodEnd)}'
                : '-',
          ),
          const SizedBox(height: 10),
          _InfoRow(
            label: '다음 연차 발생일',
            value: nextAccrualDate.isNotEmpty
                ? toDotDate(nextAccrualDate)
                : '예정 없음',
          ),
          const SizedBox(height: 10),
          _InfoRow(
            label: '하루 평균 근무시간',
            value: '${trimNumber(avgHours, 2)}시간',
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: WebColors.field,
              borderRadius: BorderRadius.circular(WebRadius.control),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: WebColors.brandSky,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '연차 일수는 하루 평균 근무시간을 기준으로 일·시간·분 단위로 정확하게 계산돼요. 만료가 가까운 연차부터 먼저 차감돼요.',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 500,
                      color: WebColors.muted,
                      height: 1.5,
                    ),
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

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: WebTypography.text(
              size: 13,
              weight: 600,
              color: WebColors.muted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: WebTypography.text(
              size: 13,
              weight: 800,
              color: WebColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

/* ─────────────────────────── 최근 연차 사용 내역 ─────────────────────────── */

class _RecentUsagesCard extends StatelessWidget {
  final List<RecentLeaveUsage> usages;
  final double avgHours;
  final bool wide;

  const _RecentUsagesCard({
    required this.usages,
    required this.avgHours,
    required this.wide,
  });

  @override
  Widget build(BuildContext context) {
    final list = Column(
      children: [
        for (var i = 0; i < usages.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _UsageRow(usage: usages[i], avgHours: avgHours, dotKey: ValueKey('usage-dot-$i')),
        ],
      ],
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '최근 연차 사용 내역',
                style: WebTypography.text(
                  size: 14,
                  weight: 800,
                  color: WebColors.ink,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: WebColors.chipBg,
                  borderRadius: BorderRadius.circular(WebRadius.pill),
                ),
                child: Text(
                  '${usages.length}건',
                  style: WebTypography.text(
                    size: 11,
                    weight: 800,
                    color: WebColors.gray,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (usages.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
              decoration: BoxDecoration(
                color: WebColors.cellOutOfMonth,
                borderRadius: BorderRadius.circular(WebRadius.control),
                border: Border.all(color: WebColors.line),
              ),
              child: Column(
                children: [
                  Text(
                    '아직 사용한 연차가 없어요',
                    style: WebTypography.text(
                      size: 12.5,
                      weight: 700,
                      color: WebColors.mutedLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '캘린더에서 연차 일정을 등록하면 여기에 보여요.',
                    style: WebTypography.text(
                      size: 11.5,
                      weight: 500,
                      color: const Color(0xFF99A3B0),
                    ),
                  ),
                ],
              ),
            )
          else if (wide)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: SingleChildScrollView(child: list),
            )
          else
            list,
        ],
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  final RecentLeaveUsage usage;
  final double avgHours;
  final Key? dotKey;

  const _UsageRow({required this.usage, required this.avgHours, this.dotKey});

  @override
  Widget build(BuildContext context) {
    final s = parseLocalDateTime(usage.startDatetime);
    final e = parseLocalDateTime(usage.endDatetime);
    final sameDay = toDotDate(usage.startDatetime) == toDotDate(usage.endDatetime);
    final spec = EventColors.resolve(color: usage.color, isLeaveEvent: true);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.control),
        border: Border.all(color: WebColors.line),
      ),
      child: Row(
        children: [
          Container(
            key: dotKey,
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: spec.dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sameDay
                      ? formatMonthDay(s)
                      : '${formatMonthDay(s)} ~ ${formatMonthDay(e)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 12.5,
                    weight: 800,
                    color: WebColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${toDotDate(usage.startDatetime)} ~ ${toDotDate(usage.endDatetime)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WebTypography.text(
                    size: 11,
                    weight: 600,
                    color: WebColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: WebColors.brandSoft,
              borderRadius: BorderRadius.circular(WebRadius.pill),
            ),
            child: Text(
              formatLeaveDuration(usage.usedLeaveMinutes, avgHours),
              style: WebTypography.text(
                size: 11.5,
                weight: 800,
                color: WebColors.brandDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

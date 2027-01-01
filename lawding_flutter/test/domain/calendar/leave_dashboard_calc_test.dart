import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/calendar/leave_dashboard_calc.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/presentation/screens/dashboard_home/monthly_expiry_queue.dart';

LeaveAccrualItem _accrual({
  required int id,
  required LeaveType type,
  required String start,
  required String end,
  String? effectiveEnd,
  String? fiscalYearEnd,
  int total = 4800,
  int used = 0,
  int remaining = 4800,
  int deducted = 0,
}) {
  return LeaveAccrualItem(
    accrualId: id,
    leaveType: type,
    grantType: LeaveGrantType.batch,
    sourceKey: 'k$id',
    startDate: start,
    endDate: end,
    effectiveEndDate: effectiveEnd,
    fiscalYearEndDate: fiscalYearEnd,
    totalLeaveMinutes: total,
    usedLeaveMinutes: used,
    remainingLeaveMinutes: remaining,
    deductedLeaveMinutes: deducted,
  );
}

/// 월차(법정 2026.12.31 / 회계연도 2027.12.31, 3일 남음) + 연차(2027.06.30 까지, 5일 남음)
LeaveDashboard _mixedDashboard({bool on = false}) {
  final monthlyAccrual = _accrual(
    id: 1,
    type: LeaveType.monthly,
    start: '2026-01-01',
    end: '2026-12-31',
    effectiveEnd: on ? '2027-12-31' : '2026-12-31',
    fiscalYearEnd: '2027-12-31',
    total: 6 * 480,
    used: 3 * 480,
    remaining: 3 * 480,
  );
  final annualAccrual = _accrual(
    id: 2,
    type: LeaveType.annual,
    start: '2027-01-01',
    end: '2027-06-30',
    total: 15 * 480,
    used: 10 * 480,
    remaining: 5 * 480,
  );
  return LeaveDashboard(
    remainingLeaveMinutes: 8 * 480,
    avgDailyWorkHours: 8,
    totalLeaveMinutes: 21 * 480,
    nextLeaveAccrualDate: '2028-01-01',
    expiringLeaveMinutes: on ? 3 * 480 : 3 * 480,
    leavePeriodStartDate: '2026-01-01',
    leavePeriodEndDate: '2026-12-31',
    recentLeaveUsages: const [],
    leaveAccrualBasis: 2,
    fiscalYearBaseMonth: 1,
    expiringLeaveDate: '2026-12-31',
    leaveGroups: [
      LeaveBalanceGroup(
        leaveType: LeaveType.monthly,
        periodStartDate: '2026-01-01',
        periodEndDate: on ? '2027-12-31' : '2026-12-31',
        totalLeaveMinutes: 6 * 480,
        usedLeaveMinutes: 3 * 480,
        remainingLeaveMinutes: 3 * 480,
        expiringLeaveMinutes: 3 * 480,
        expiringDate: on ? '2027-12-31' : '2026-12-31',
        accruals: [monthlyAccrual],
      ),
      LeaveBalanceGroup(
        leaveType: LeaveType.annual,
        periodStartDate: '2027-01-01',
        periodEndDate: '2027-06-30',
        totalLeaveMinutes: 15 * 480,
        usedLeaveMinutes: 10 * 480,
        remainingLeaveMinutes: 5 * 480,
        expiringLeaveMinutes: 5 * 480,
        expiringDate: '2027-06-30',
        accruals: [annualAccrual],
      ),
    ],
    useFiscalYearMonthlyExpiry: on,
  );
}

void main() {
  group('resolveLeavePeriod', () {
    test('모든 그룹·발생분 중 가장 이른 시작일 ~ 가장 늦은 적용 만료일', () {
      final data = _mixedDashboard(on: false);
      final period = resolveLeavePeriod(data)!;
      expect(period.start, '2026-01-01');
      // 연차 적용 만료일(2027-06-30)이 월차 법정 만료일(2026-12-31)보다 늦다
      expect(period.end, '2027-06-30');
    });

    test('월차 만료일 ON 이면 가장 늦은 적용 만료일이 회계연도 말일로 바뀐다', () {
      final data = withMonthlyExpiry(_mixedDashboard(on: false), true);
      final period = resolveLeavePeriod(data)!;
      expect(period.start, '2026-01-01');
      expect(period.end, '2027-12-31');
    });

    test('발생분이 없으면 서버 기간으로, 데이터가 없으면 null', () {
      const data = LeaveDashboard(
        remainingLeaveMinutes: 0,
        avgDailyWorkHours: 8,
        totalLeaveMinutes: 0,
        nextLeaveAccrualDate: '',
        expiringLeaveMinutes: 0,
        leavePeriodStartDate: '2027-01-01',
        leavePeriodEndDate: '2027-12-31',
        recentLeaveUsages: [],
      );
      final period = resolveLeavePeriod(data)!;
      expect(period.start, '2027-01-01');
      expect(period.end, '2027-12-31');
      expect(resolveLeavePeriod(null), isNull);
    });
  });

  group('withMonthlyExpiry', () {
    test('월차(M)만 적용 만료일을 바꾸고 연차(A)는 그대로 둔다', () {
      final before = _mixedDashboard(on: false);
      final after = withMonthlyExpiry(before, true);
      expect(after.useFiscalYearMonthlyExpiry, isTrue);
      final monthly = after.leaveGroups
          .firstWhere((g) => g.leaveType == LeaveType.monthly)
          .accruals
          .single;
      final annual = after.leaveGroups
          .firstWhere((g) => g.leaveType == LeaveType.annual)
          .accruals
          .single;
      expect(monthly.effectiveEndDate, '2027-12-31');
      expect(monthly.endDate, '2026-12-31'); // 법정 만료일은 보존
      expect(annual.effectiveEndDate, isNull);
    });

    test('그룹 기간·만료 예정과 전체 만료 예정을 다시 계산한다', () {
      final before = _mixedDashboard(on: false);
      final after = withMonthlyExpiry(before, true);
      final monthly = after.leaveGroups.firstWhere(
        (g) => g.leaveType == LeaveType.monthly,
      );
      expect(monthly.periodEndDate, '2027-12-31');
      expect(monthly.expiringDate, '2027-12-31');
      expect(monthly.expiringLeaveMinutes, 3 * 480);

      // 전체 만료 예정: 남은 양이 있는 발생분 중 가장 이른 적용 만료일
      // 처음에는 월차(2026-12-31), 켜면 연차(2027-06-30)
      expect(before.expiringLeaveDate, '2026-12-31');
      expect(before.expiringLeaveMinutes, 3 * 480);
      expect(after.expiringLeaveDate, '2027-06-30');
      expect(after.expiringLeaveMinutes, 5 * 480);
    });

    test('다시 OFF 로 되돌리면 법정 만료일(endDate)로 계산한다', () {
      final on = withMonthlyExpiry(_mixedDashboard(on: false), true);
      final off = withMonthlyExpiry(on, false);
      final monthly = off.leaveGroups
          .firstWhere((g) => g.leaveType == LeaveType.monthly)
          .accruals
          .single;
      expect(monthly.effectiveEndDate, '2026-12-31');
      expect(off.expiringLeaveDate, '2026-12-31');
      expect(off.useFiscalYearMonthlyExpiry, isFalse);
    });

    test('이미 같은 값이면 같은 인스턴스를 돌려준다(재계산 없음)', () {
      final data = _mixedDashboard(on: false);
      expect(identical(withMonthlyExpiry(data, false), data), isTrue);
    });

    test('남은 양이 0인 발생분은 만료 예정에서 빠진다', () {
      final base = _mixedDashboard(on: false);
      final groups = base.leaveGroups.map((g) {
        if (g.leaveType != LeaveType.monthly) return g;
        return g.copyWith(
          remainingLeaveMinutes: 0,
          expiringLeaveMinutes: 0,
          accruals: [
            g.accruals.single.copyWith(),
          ],
        );
      }).toList();
      // remaining 0 인 발생분은 만료 임박 계산에서 제외 — 여기선 연차(2027-06-30)만 남는다
      final zeroed = LeaveDashboard(
        remainingLeaveMinutes: 5 * 480,
        avgDailyWorkHours: 8,
        totalLeaveMinutes: 21 * 480,
        nextLeaveAccrualDate: '',
        expiringLeaveMinutes: 0,
        leavePeriodStartDate: base.leavePeriodStartDate,
        leavePeriodEndDate: base.leavePeriodEndDate,
        recentLeaveUsages: const [],
        leaveAccrualBasis: 2,
        leaveGroups: [
          groups.first.copyWith(
            accruals: [
              _accrual(
                id: 1,
                type: LeaveType.monthly,
                start: '2026-01-01',
                end: '2026-12-31',
                fiscalYearEnd: '2027-12-31',
                total: 6 * 480,
                used: 6 * 480,
                remaining: 0,
              ),
            ],
          ),
          groups.last,
        ],
      );
      final after = withMonthlyExpiry(zeroed, true);
      expect(after.expiringLeaveDate, '2027-06-30');
      expect(after.expiringLeaveMinutes, 5 * 480);
    });
  });

  group('MonthlyExpiryQueue — 0ms 낙관적 토글·롤백·큐 병합', () {
    test('토글 즉시 화면·캐시에 반영하고 저장은 뒤에서 보낸다', () async {
      var dashboard = _mixedDashboard(on: false);
      final calls = <bool>[];
      final completer = Completer<Result<void, NetworkError>>();
      final queue = MonthlyExpiryQueue(
        readDashboard: () => dashboard,
        applyDashboard: (next) => dashboard = next,
        save: (value) {
          calls.add(value);
          return completer.future;
        },
        onError: (_) => fail('오류가 없어야 한다'),
      )..syncFromData(dashboard);

      queue.toggle(true);
      // 서버 응답 전인데도 화면 데이터가 바로 바뀐다
      expect(dashboard.useFiscalYearMonthlyExpiry, isTrue);
      expect(calls, [true]);
      expect(queue.inFlight, isTrue);

      completer.complete(const Success(null));
      await Future<void>.delayed(Duration.zero);
      expect(queue.savedValue, isTrue);
      expect(queue.inFlight, isFalse);
    });

    test('실패하면 마지막으로 저장된 값으로 롤백하고 오류 문구를 알린다', () async {
      var dashboard = _mixedDashboard(on: false);
      final errors = <String>[];
      final completer = Completer<Result<void, NetworkError>>();
      final queue = MonthlyExpiryQueue(
        readDashboard: () => dashboard,
        applyDashboard: (next) => dashboard = next,
        save: (_) => completer.future,
        onError: errors.add,
      )..syncFromData(dashboard);

      queue.toggle(true);
      expect(dashboard.useFiscalYearMonthlyExpiry, isTrue);
      expect(resolveLeavePeriod(dashboard)!.end, '2027-12-31');

      completer.complete(
        const Failure(ServerError(message: '월차 만료일 설정 저장 실패')),
      );
      await Future<void>.delayed(Duration.zero);

      expect(dashboard.useFiscalYearMonthlyExpiry, isFalse);
      expect(resolveLeavePeriod(dashboard)!.end, '2027-06-30');
      expect(errors, ['월차 만료일 설정 저장 실패']);
      expect(queue.savedValue, isFalse);
    });

    test('저장 중 연타하면 마지막 값만 남기고 이어서 저장한다(큐 병합)', () async {
      var dashboard = _mixedDashboard(on: false);
      final calls = <bool>[];
      final completers = <Completer<Result<void, NetworkError>>>[];
      final queue = MonthlyExpiryQueue(
        readDashboard: () => dashboard,
        applyDashboard: (next) => dashboard = next,
        save: (value) {
          calls.add(value);
          final c = Completer<Result<void, NetworkError>>();
          completers.add(c);
          return c.future;
        },
        onError: (_) => fail('오류가 없어야 한다'),
      )..syncFromData(dashboard);

      queue.toggle(true); // PATCH(true) 시작
      queue.toggle(false); // 응답 전 다시 누름 → 원하는 값은 false
      expect(dashboard.useFiscalYearMonthlyExpiry, isFalse);
      expect(calls, [true]);

      completers[0].complete(const Success(null));
      await Future<void>.delayed(Duration.zero);
      // 첫 요청이 성공해 저장값이 true 가 됐지만 원하는 값은 false → 이어서 저장
      expect(calls, [true, false]);

      completers[1].complete(const Success(null));
      await Future<void>.delayed(Duration.zero);
      expect(queue.savedValue, isFalse);
      expect(dashboard.useFiscalYearMonthlyExpiry, isFalse);
      expect(queue.inFlight, isFalse);
    });

    test('이미 그 값이면 아무 요청도 보내지 않는다', () async {
      var dashboard = _mixedDashboard(on: false);
      var calls = 0;
      final queue = MonthlyExpiryQueue(
        readDashboard: () => dashboard,
        applyDashboard: (next) => dashboard = next,
        save: (_) async {
          calls++;
          return const Success(null);
        },
        onError: (_) => fail('오류가 없어야 한다'),
      )..syncFromData(dashboard);

      queue.toggle(false);
      expect(calls, 0);
    });

    test('저장 중에는 서버에서 새 데이터가 와도 되돌릴 기준값을 덮어쓰지 않는다', () async {
      var dashboard = _mixedDashboard(on: false);
      final completer = Completer<Result<void, NetworkError>>();
      final queue = MonthlyExpiryQueue(
        readDashboard: () => dashboard,
        applyDashboard: (next) => dashboard = next,
        save: (_) => completer.future,
        onError: (_) => fail('오류가 없어야 한다'),
      )..syncFromData(dashboard);
      queue.toggle(true);
      queue.syncFromData(_mixedDashboard(on: false));
      expect(queue.savedValue, isFalse);
      completer.complete(const Success(null));
      await Future<void>.delayed(Duration.zero);
      expect(queue.savedValue, isTrue);
    });
  });
}

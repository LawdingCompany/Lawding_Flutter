import 'dart:async';

import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/annual_leave.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
import 'package:lawding_flutter/domain/entities/holiday.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_balance_reset_request.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';
import 'package:lawding_flutter/domain/entities/leave_settlement.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';
import 'package:lawding_flutter/domain/entities/non_working_period.dart';
import 'package:lawding_flutter/domain/repositories/annual_leave_repository.dart';
import 'package:lawding_flutter/domain/repositories/auth_repository.dart';
import 'package:lawding_flutter/domain/repositories/auth_session_repository.dart';
import 'package:lawding_flutter/domain/repositories/calendar_event_repository.dart';
import 'package:lawding_flutter/domain/repositories/holiday_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_accrual_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_dashboard_repository.dart';
import 'package:lawding_flutter/domain/repositories/leave_settlement_repository.dart';

/// Phase 4 위젯 테스트 공용 가짜 저장소들

class FakeHolidayRepository implements HolidayRepository {
  List<Holiday> holidays = [];
  int calls = 0;

  @override
  Future<Result<List<Holiday>, NetworkError>> getHolidays({
    required int startYear,
    required int endYear,
  }) async {
    calls++;
    return Success(List.of(holidays));
  }
}

class FakeCalendarEventRepository implements CalendarEventRepository {
  List<CalendarEventEntity> events = [];
  int getEventsCalls = 0;

  @override
  Future<Result<List<CalendarEventEntity>, NetworkError>> getCalendarEvents({
    required int year,
    required int month,
  }) async {
    getEventsCalls++;
    return Success(List.of(events));
  }

  @override
  Future<Result<CalendarEventEntity, NetworkError>> getCalendarEvent({
    required int id,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<void, NetworkError>> createCalendarEvent({
    required CalendarEventRequest request,
  }) async => const Success(null);

  @override
  Future<Result<CalendarEventCreated, NetworkError>> createCalendarEventReturning({
    required CalendarEventRequest request,
  }) async => const Failure(ServerError(message: 'not used'));

  @override
  Future<Result<void, NetworkError>> updateCalendarEvent({
    required int id,
    required CalendarEventRequest request,
  }) async => const Success(null);

  @override
  Future<Result<void, NetworkError>> deleteCalendarEvent({
    required int id,
  }) async => const Success(null);
}

class FakeDashboardRepository implements LeaveDashboardRepository {
  LeaveDashboard dashboard;
  int calls = 0;
  bool excludePendingAnnual = true;
  Result<LeaveDashboard, NetworkError>? failure;

  FakeDashboardRepository(this.dashboard);

  @override
  Future<Result<LeaveDashboard, NetworkError>> get({
    bool excludePendingAnnual = true,
  }) async {
    calls++;
    this.excludePendingAnnual = excludePendingAnnual;
    final f = failure;
    if (f != null) return f;
    return Success(dashboard);
  }
}

LeaveYearlyBalance idleBalance({
  int total = 7200,
  int used = 1440,
  int remaining = 5760,
  double avgDailyWorkHours = 8,
}) {
  return LeaveYearlyBalance(
    usedLeaveMinutes: used,
    remainingLeaveMinutes: remaining,
    totalLeaveMinutes: total,
    avgDailyWorkHours: avgDailyWorkHours,
    startDate: '2027-01-01',
    endDate: '2027-12-31',
  );
}

class FakeAccrualRepository implements LeaveAccrualRepository {
  Result<LeaveAccrualList, NetworkError>? accrualsResult;
  Result<PendingAccrualList, NetworkError> pendingResult =
      const Success(PendingAccrualList(
        avgDailyWorkHours: 8,
        pendingCount: 0,
        pendingAccruals: [],
      ));

  Result<LeaveYearlyBalance, NetworkError> resetResult = Success(idleBalance());
  Result<LeaveYearlyBalance, NetworkError> confirmResult = Success(idleBalance());

  final List<LeaveAccrualList> accrualCalls = [];
  int pendingCalls = 0;
  final List<LeaveBalanceResetRequest> resetRequests = [];
  final List<({int accrualId, double actualDays})> confirmRequests = [];

  @override
  Future<Result<LeaveAccrualList, NetworkError>> fetchAccruals({
    bool excludePendingAnnual = true,
  }) async {
    final r = accrualsResult;
    if (r == null) return const Failure(ServerError(message: 'not set'));
    if (r is Success<LeaveAccrualList, NetworkError>) {
      accrualCalls.add(r.value);
    }
    return r;
  }

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> fetchLatestBalance({
    bool excludePendingAnnual = true,
  }) async => Success(idleBalance());

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> resetBalance(
    LeaveBalanceResetRequest request,
  ) async {
    resetRequests.add(request);
    return resetResult;
  }

  @override
  Future<Result<PendingAccrualList, NetworkError>> fetchPendingAccruals() async {
    pendingCalls++;
    return pendingResult;
  }

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> confirmPendingAccrual({
    required int accrualId,
    required double actualDays,
  }) async {
    confirmRequests.add((accrualId: accrualId, actualDays: actualDays));
    return confirmResult;
  }
}

class FakeLeaveSettlementRepository implements LeaveSettlementRepository {
  LeaveSettlement? settlement;
  Result<LeaveSettlement, NetworkError>? failure;
  final List<String> requestedDates = [];

  @override
  Future<Result<LeaveSettlement, NetworkError>> get({
    required String resignDate,
  }) async {
    requestedDates.add(resignDate);
    final f = failure;
    if (f != null) return f;
    final s = settlement;
    if (s == null) return const Failure(ServerError(message: 'not set'));
    return Success(s);
  }
}

class FakeAuthSessionRepository implements AuthSessionRepository {
  int logoutCalls = 0;
  Result<void, NetworkError> result = const Success(null);

  @override
  Future<Result<void, NetworkError>> logout() async {
    logoutCalls++;
    return result;
  }
}

class FakeAuthRepository implements AuthRepository {
  String? accessToken = 'access';
  String? refreshToken = 'refresh';
  bool cleared = false;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async => accessToken;

  @override
  Future<String?> getRefreshToken() async => refreshToken;

  @override
  Future<void> clearTokens() async {
    cleared = true;
    accessToken = null;
    refreshToken = null;
  }

  @override
  Future<bool> isLoggedIn() async =>
      accessToken != null && accessToken!.isNotEmpty;

  @override
  Stream<void> get onSessionExpired => const Stream<void>.empty();

  @override
  void notifySessionExpired() {}
}

/// 연차 계산 가짜 — 결과와 `skipLog` 여부를 기록한다
class FakeAnnualLeaveRepository implements AnnualLeaveRepository {
  final List<bool> skipLogCalls = [];
  AnnualLeave? nextResult;
  NetworkError? nextError;

  @override
  Future<Result<AnnualLeave, NetworkError>> calculateAnnualLeave({
    required CalculationType calculationType,
    required DateTime hireDate,
    required DateTime referenceDate,
    String? fiscalYear,
    required List<NonWorkingPeriod> nonWorkingPeriods,
    required List<DateTime> companyHolidays,
    bool skipLog = false,
  }) async {
    skipLogCalls.add(skipLog);
    final err = nextError;
    if (err != null) return Failure(err);
    final r = nextResult;
    if (r == null) return const Failure(ServerError(message: 'not set'));
    return Success(r);
  }
}

AnnualLeave makeAnnualLeave({
  String leaveType = 'ANNUAL',
  double totalDays = 15,
  double? monthlyDays,
  double? proratedDays,
}) {
  return AnnualLeave(
    calculationId: 'calc-1',
    calculationType: 'standard',
    hireDate: DateTime(2025, 3, 1),
    referenceDate: DateTime(2027, 1, 1),
    leaveType: leaveType,
    serviceYears: 1,
    totalDays: totalDays,
    explanations: const [],
    monthlyDetail: monthlyDays == null
        ? null
        : LeaveDetailEntity(
            accrualPeriod: const PeriodEntity(
              startDate: '2026-01-01',
              endDate: '2026-12-31',
            ),
            availablePeriod: const PeriodEntity(
              startDate: '2027-01-01',
              endDate: '2027-12-31',
            ),
            totalLeaveDays: monthlyDays,
          ),
    proratedDetail: proratedDays == null
        ? null
        : LeaveDetailEntity(
            accrualPeriod: const PeriodEntity(
              startDate: '2027-01-01',
              endDate: '2027-12-31',
            ),
            availablePeriod: const PeriodEntity(
              startDate: '2027-01-01',
              endDate: '2027-12-31',
            ),
            totalLeaveDays: proratedDays,
          ),
  );
}

/// `LeaveAccrualList` 편의 생성
LeaveAccrualList makeAccrualList({
  required List<LeaveAccrualItem> accruals,
  bool leaveSetupRequired = false,
  double avgDailyWorkHours = 8,
  int? totalMinutes,
  int? usedMinutes,
  int? remainingMinutes,
  int deductedMinutes = 0,
}) {
  final total = totalMinutes ??
      accruals.fold<int>(0, (sum, a) => sum + a.totalLeaveMinutes);
  final used =
      usedMinutes ?? accruals.fold<int>(0, (sum, a) => sum + a.usedLeaveMinutes);
  final remaining = remainingMinutes ??
      accruals.fold<int>(0, (sum, a) => sum + a.remainingLeaveMinutes);
  return LeaveAccrualList(
    totalLeaveMinutes: total,
    usedLeaveMinutes: used,
    remainingLeaveMinutes: remaining,
    deductedLeaveMinutes: deductedMinutes,
    avgDailyWorkHours: avgDailyWorkHours,
    periodStartDate: '2027-01-01',
    periodEndDate: '2027-12-31',
    accruals: accruals,
    leaveSetupRequired: leaveSetupRequired,
  );
}

LeaveAccrualItem makeAccrual({
  required int id,
  LeaveType type = LeaveType.annual,
  LeaveGrantType? grantType = LeaveGrantType.initial,
  String start = '2027-01-01',
  String end = '2027-12-31',
  String? effectiveEnd,
  String? fiscalYearEnd,
  int total = 15 * 480,
  int used = 0,
  int deducted = 0,
  int? remaining,
}) {
  return LeaveAccrualItem(
    accrualId: id,
    leaveType: type,
    grantType: grantType,
    sourceKey: 'k$id',
    startDate: start,
    endDate: end,
    effectiveEndDate: effectiveEnd,
    fiscalYearEndDate: fiscalYearEnd,
    totalLeaveMinutes: total,
    usedLeaveMinutes: used,
    deductedLeaveMinutes: deducted,
    remainingLeaveMinutes: remaining ?? (total - used),
  );
}

/// Future 가 끝나지 않는 저장소 테스트용 Completer 홀더
class PendingCompleter<T> {
  final Completer<T> completer = Completer<T>();
}

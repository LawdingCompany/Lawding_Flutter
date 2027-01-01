import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/network/network_error.dart';
import '../../domain/core/result.dart';
import '../../domain/entities/calendar_event.dart';
import '../../domain/entities/holiday.dart';
import '../../domain/entities/leave_accrual.dart';
import '../../domain/entities/leave_dashboard.dart';
import '../../domain/entities/leave_policy.dart';
import '../../domain/entities/user_me.dart';
import '../../domain/entities/user_profile.dart';
import 'providers.dart';

/// 월별 일정 캐시 키 — 웹 `eventsMonthKey(year, month)` 와 동일한 `"YYYY-M"` 형식
String eventsMonthKey(int year, int month) => '$year-$month';

/// 공휴일 범위 캐시 키 — 웹 `holidayRangeKey(startYear, endYear)` 와 동일
String holidayRangeKey(int startYear, int endYear) => '$startYear-$endYear';

/// 캘린더 홈(캘린더·대시보드·설정)이 공유하는 데이터 캐시 상태.
///
/// 웹 `CalendarDataContext` + `CalendarAuthContext` 의 `policy·balance·leaveSetupRequired` 를
/// Riverpod 하나로 옮긴 것이다.
///
/// · 탭을 오갈 때마다 같은 API(대시보드·월별 일정·공휴일·발생분)를 다시 부르지 않는다
/// · 실제 데이터가 바뀐 시점(일정 등록·수정·삭제, 연차 확정, 연차일수 재설정, 정책 변경)에만
///   해당 캐시를 무효화·로컬 패치하고 그때만 다시 불러온다
/// · 일반 일정 등록/수정/삭제는 월 캐시만 로컬 패치(재조회 0회), 연차 일정이 걸리면
///   대시보드만 조용히 1회 다시 받는다
class CalendarDataState {
  /// `GET /v1/users/me?excludePendingAnnual=true` — 정책·연차 잔여·미입력 플래그
  final UserMe? me;
  final bool meLoading;
  final String meError;

  /* ── 대시보드 (연차현황) ── */
  final LeaveDashboard? dashboard;
  final String dashboardError;
  final bool dashboardLoading;

  /// 무효화할 때마다 올라간다 — 화면은 이 값이 바뀌면 다시 불러온다
  final int dashboardVersion;

  /* ── 월별 일정 ── */
  final Map<String, List<CalendarEventEntity>> eventsByMonth;
  final Map<String, String> eventsErrorByMonth;
  final Map<String, bool> eventsLoadingByMonth;
  final int eventsVersion;

  /* ── 공휴일 (연도 범위 단위) ── */
  final Map<String, List<Holiday>> holidaysByRange;

  /* ── 연차 발생분 (연차일수 재설정 모달) ── */
  final LeaveAccrualList? accruals;
  final String accrualsError;
  final bool accrualsLoading;

  const CalendarDataState({
    this.me,
    this.meLoading = false,
    this.meError = '',
    this.dashboard,
    this.dashboardError = '',
    this.dashboardLoading = false,
    this.dashboardVersion = 0,
    this.eventsByMonth = const {},
    this.eventsErrorByMonth = const {},
    this.eventsLoadingByMonth = const {},
    this.eventsVersion = 0,
    this.holidaysByRange = const {},
    this.accruals,
    this.accrualsError = '',
    this.accrualsLoading = false,
  });

  CalendarDataState copyWith({
    Object? me = _sentinel,
    bool? meLoading,
    String? meError,
    Object? dashboard = _sentinel,
    String? dashboardError,
    bool? dashboardLoading,
    int? dashboardVersion,
    Map<String, List<CalendarEventEntity>>? eventsByMonth,
    Map<String, String>? eventsErrorByMonth,
    Map<String, bool>? eventsLoadingByMonth,
    int? eventsVersion,
    Map<String, List<Holiday>>? holidaysByRange,
    Object? accruals = _sentinel,
    String? accrualsError,
    bool? accrualsLoading,
  }) {
    return CalendarDataState(
      me: identical(me, _sentinel) ? this.me : me as UserMe?,
      meLoading: meLoading ?? this.meLoading,
      meError: meError ?? this.meError,
      dashboard: identical(dashboard, _sentinel)
          ? this.dashboard
          : dashboard as LeaveDashboard?,
      dashboardError: dashboardError ?? this.dashboardError,
      dashboardLoading: dashboardLoading ?? this.dashboardLoading,
      dashboardVersion: dashboardVersion ?? this.dashboardVersion,
      eventsByMonth: eventsByMonth ?? this.eventsByMonth,
      eventsErrorByMonth: eventsErrorByMonth ?? this.eventsErrorByMonth,
      eventsLoadingByMonth: eventsLoadingByMonth ?? this.eventsLoadingByMonth,
      eventsVersion: eventsVersion ?? this.eventsVersion,
      holidaysByRange: holidaysByRange ?? this.holidaysByRange,
      accruals: identical(accruals, _sentinel)
          ? this.accruals
          : accruals as LeaveAccrualList?,
      accrualsError: accrualsError ?? this.accrualsError,
      accrualsLoading: accrualsLoading ?? this.accrualsLoading,
    );
  }
}

const Object _sentinel = Object();

class _InFlight<T> {
  late Future<T> future;
}

/// 웹 `CalendarDataContext` 의 캐시·무효화 규칙을 그대로 옮긴 컨트롤러.
class CalendarDataController extends Notifier<CalendarDataState> {
  bool _disposed = false;
  int? _activeUserId;

  // 대시보드
  int _dashboardVersion = 0;
  int _dashboardLoadedVersion = -1;
  Future<LeaveDashboard?>? _dashboardInFlight;

  // 월별 일정
  int _eventsVersion = 0;
  final Map<String, Future<void>> _eventsInFlight = {};

  // 공휴일
  final Map<String, Future<void>> _holidaysInFlight = {};

  // 연차 발생분
  int _accrualsVersion = 0;
  Future<LeaveAccrualList?>? _accrualsInFlight;

  // 내 정보
  Future<UserMe?>? _meInFlight;

  @override
  CalendarDataState build() {
    ref.onDispose(() => _disposed = true);
    return const CalendarDataState();
  }

  void _set(CalendarDataState next) {
    if (_disposed) return;
    state = next;
  }

  String _messageOf(Object? error, String fallback) {
    if (error is ServerError) return error.message;
    return fallback;
  }

  // ─────────────────────────── 내 정보(/users/me) ───────────────────────────

  /// `GET /v1/users/me` — 정책·잔여·연차일수 미입력 플래그를 캐시한다.
  /// 이미 있으면 [force] 가 아닌 한 다시 부르지 않는다.
  Future<UserMe?> loadMe({bool force = false}) {
    if (!force && state.me != null) {
      return Future.value(state.me);
    }
    final inFlight = _meInFlight;
    if (inFlight != null && !force) return inFlight;
    final holder = _InFlight<dynamic>();
    final future = () async {
      _set(state.copyWith(meLoading: true, meError: ''));
      try {
        final result = await ref.read(getUserMeUseCaseProvider).execute();
        if (_disposed) return null;
        switch (result) {
          case Success(:final value):
            _applyMeInternal(value);
            return value;
          case Failure(:final error):
            _set(
              state.copyWith(
                meLoading: false,
                meError: _messageOf(error, '내 정보를 불러오지 못했어요.'),
              ),
            );
            return null;
        }
      } finally {
        if (identical(_meInFlight, holder.future)) _meInFlight = null;
        if (!_disposed && state.meLoading) {
          _set(state.copyWith(meLoading: false));
        }
      }
    }();
    holder.future = future;
    _meInFlight = future;
    return future;
  }

  /// 이미 받아 둔 내 정보를 캐시에 바로 반영한다(게이트·스플래시가 받은 응답).
  void applyMe(UserMe me) => _applyMeInternal(me);

  /// 닉네임 PATCH 응답(UserResponse)으로 내 정보의 user 만 국소 교체 — `/users/me` 재호출 없음
  void applyUser(UserProfile user) {
    final me = state.me;
    if (me == null) return;
    _set(
      state.copyWith(
        me: UserMe(
          user: user,
          leavePolicy: me.leavePolicy,
          leaveBalance: me.leaveBalance,
          leaveSetupRequired: me.leaveSetupRequired,
        ),
      ),
    );
  }

  /// 연차 사용 단위만 바꾼 PUT 응답(정책)으로 정책만 국소 교체 — 전체 무효화·재조회 없음
  void applyPolicy(LeavePolicy policy) {
    final me = state.me;
    if (me == null) return;
    _set(
      state.copyWith(
        me: UserMe(
          user: me.user,
          leavePolicy: policy,
          leaveBalance: me.leaveBalance,
          leaveSetupRequired: me.leaveSetupRequired,
        ),
      ),
    );
  }

  void _applyMeInternal(UserMe me) {
    final nextId = me.user.id;
    if (_activeUserId != null && _activeUserId != nextId) {
      // 다른 계정으로 바뀌었다 — 이전 계정 데이터가 남지 않게 캐시를 비운다
      _clearUserScopedCaches();
    }
    _activeUserId = nextId;
    _set(state.copyWith(me: me, meLoading: false, meError: ''));
  }

  void _clearUserScopedCaches() {
    _dashboardVersion += 1;
    _dashboardLoadedVersion = -1;
    _dashboardInFlight = null;
    _eventsVersion += 1;
    _eventsInFlight.clear();
    _accrualsVersion += 1;
    _accrualsInFlight = null;
    _set(
      state.copyWith(
        dashboard: null,
        dashboardError: '',
        dashboardLoading: false,
        dashboardVersion: _dashboardVersion,
        eventsByMonth: const {},
        eventsErrorByMonth: const {},
        eventsLoadingByMonth: const {},
        eventsVersion: _eventsVersion,
        accruals: null,
        accrualsError: '',
        accrualsLoading: false,
      ),
    );
  }

  /// 연차 일정 저장 뒤 대시보드 응답으로 잔액(남은 연차)을 국소 반영 — `/users/me` 재호출 없음
  void patchBalance({
    required int totalLeaveMinutes,
    required int remainingLeaveMinutes,
    required int usedLeaveMinutes,
    required double avgDailyWorkHours,
    String? startDate,
    String? endDate,
  }) {
    final me = state.me;
    final balance = me?.leaveBalance;
    if (me == null || balance == null) return;
    final nextBalance = balance.copyWith(
      totalLeaveMinutes: totalLeaveMinutes,
      remainingLeaveMinutes: remainingLeaveMinutes,
      usedLeaveMinutes: usedLeaveMinutes,
      avgDailyWorkHours: avgDailyWorkHours,
      startDate: startDate,
      endDate: endDate,
    );
    final nextMe = UserMe(
      user: me.user,
      leavePolicy: me.leavePolicy,
      leaveBalance: nextBalance,
      leaveSetupRequired: me.leaveSetupRequired,
    );
    _set(state.copyWith(me: nextMe));
  }

  // ─────────────────────────── 대시보드 ───────────────────────────

  Future<LeaveDashboard?> loadDashboard({bool force = false}) {
    if (!force &&
        state.dashboard != null &&
        _dashboardLoadedVersion == _dashboardVersion) {
      return Future.value(state.dashboard);
    }
    final inFlight = _dashboardInFlight;
    if (inFlight != null) return inFlight;
    final version = _dashboardVersion;
    final holder = _InFlight<dynamic>();
    final future = () async {
      _set(state.copyWith(dashboardLoading: true, dashboardError: ''));
      try {
        // 아직 확인하지 않은 배치 자동 생성 연차는 합계·목록에서 뺀다(웹과 동일)
        final result = await ref.read(getLeaveDashboardUseCaseProvider).execute();
        if (_disposed) return null;
        if (_dashboardVersion != version) return null;
        switch (result) {
          case Success(:final value):
            _dashboardLoadedVersion = version;
            _set(state.copyWith(dashboard: value, dashboardError: ''));
            return value;
          case Failure(:final error):
            _set(
              state.copyWith(
                dashboardError: _messageOf(error, '대시보드 정보를 불러오지 못했어요.'),
              ),
            );
            return null;
        }
      } finally {
        if (identical(_dashboardInFlight, holder.future)) _dashboardInFlight = null;
        if (!_disposed) {
          _set(state.copyWith(dashboardLoading: false));
          // 불러오는 중에 무효화됐으면 최신 버전으로 한 번 더 부른다
          if (_dashboardVersion != version) {
            unawaited(loadDashboard());
          }
        }
      }
    }();
    holder.future = future;
    _dashboardInFlight = future;
    return future;
  }

  /// 낙관적 갱신 등 로컬에서 바꾼 대시보드를 캐시에 바로 반영
  void applyDashboard(LeaveDashboard next) {
    _dashboardLoadedVersion = _dashboardVersion;
    _set(state.copyWith(dashboard: next, dashboardError: ''));
  }

  void invalidateDashboard() {
    _dashboardVersion += 1;
    _dashboardLoadedVersion = -1;
    _set(state.copyWith(dashboardVersion: _dashboardVersion));
  }

  // ─────────────────────────── 월별 일정 ───────────────────────────

  Future<void> loadEvents(int year, int month) {
    final key = eventsMonthKey(year, month);
    if (state.eventsByMonth.containsKey(key)) return Future.value();
    final inFlight = _eventsInFlight[key];
    if (inFlight != null) return inFlight;
    final version = _eventsVersion;
    final nextErrors = Map<String, String>.from(state.eventsErrorByMonth)
      ..remove(key);
    _set(
      state.copyWith(
        eventsLoadingByMonth: {
          ...state.eventsLoadingByMonth,
          key: true,
        },
        eventsErrorByMonth: nextErrors,
      ),
    );
    final holder = _InFlight<dynamic>();
    final future = () async {
      try {
        final result = await ref
            .read(getCalendarEventsUseCaseProvider)
            .execute(year: year, month: month);
        if (_disposed || _eventsVersion != version) return;
        switch (result) {
          case Success(:final value):
            _set(
              state.copyWith(
                eventsByMonth: {
                  ...state.eventsByMonth,
                  key: value,
                },
              ),
            );
          case Failure(:final error):
            _set(
              state.copyWith(
                eventsErrorByMonth: {
                  ...state.eventsErrorByMonth,
                  key: _messageOf(error, '일정을 불러오지 못했어요.'),
                },
              ),
            );
        }
      } finally {
        if (identical(_eventsInFlight[key], holder.future)) {
          _eventsInFlight.remove(key);
        }
        if (!_disposed && _eventsVersion == version) {
          _set(
            state.copyWith(
              eventsLoadingByMonth: {
                ...state.eventsLoadingByMonth,
                key: false,
              },
            ),
          );
        }
      }
    }();
    holder.future = future;
    _eventsInFlight[key] = future;
    return future;
  }

  /// 한 달 캐시만 로컬로 패치한다(재조회 없음) — 일정 등록·수정·삭제 즉시 반영.
  /// 아직 불러오지 않은 달은 건드리지 않는다(다음에 서버 값으로 채워진다).
  void patchEventsMonth(
    int year,
    int month,
    List<CalendarEventEntity> Function(List<CalendarEventEntity> list) updater,
  ) {
    final key = eventsMonthKey(year, month);
    final current = state.eventsByMonth[key];
    if (current == null) return;
    final next = updater(current);
    _set(
      state.copyWith(
        eventsByMonth: {
          ...state.eventsByMonth,
          key: next,
        },
      ),
    );
  }

  void invalidateEvents() {
    _eventsVersion += 1;
    _eventsInFlight.clear();
    _set(
      state.copyWith(
        eventsByMonth: const {},
        eventsErrorByMonth: const {},
        eventsLoadingByMonth: const {},
        eventsVersion: _eventsVersion,
      ),
    );
  }

  // ─────────────────────────── 공휴일 ───────────────────────────

  Future<void> loadHolidays(int startYear, int endYear) {
    final key = holidayRangeKey(startYear, endYear);
    if (state.holidaysByRange.containsKey(key)) return Future.value();
    final inFlight = _holidaysInFlight[key];
    if (inFlight != null) return inFlight;
    final holder = _InFlight<dynamic>();
    final future = () async {
      try {
        final result = await ref
            .read(getHolidaysUseCaseProvider)
            .execute(startYear: startYear, endYear: endYear);
        if (_disposed) return;
        if (result is Success<List<Holiday>, NetworkError>) {
          _set(
            state.copyWith(
              holidaysByRange: {
                ...state.holidaysByRange,
                key: result.value,
              },
            ),
          );
        }
        // 공휴일을 못 불러와도 캘린더는 그대로 쓴다 — 캐시하지 않아 다음에 다시 시도한다
      } finally {
        if (identical(_holidaysInFlight[key], holder.future)) {
          _holidaysInFlight.remove(key);
        }
      }
    }();
    holder.future = future;
    _holidaysInFlight[key] = future;
    return future;
  }

  // ─────────────────────────── 연차 발생분 ───────────────────────────

  Future<LeaveAccrualList?> loadAccruals() {
    if (state.accruals != null) return Future.value(state.accruals);
    final inFlight = _accrualsInFlight;
    if (inFlight != null) return inFlight;
    final version = _accrualsVersion;
    final holder = _InFlight<dynamic>();
    final future = () async {
      _set(state.copyWith(accrualsLoading: true, accrualsError: ''));
      try {
        final result = await ref
            .read(getLeaveAccrualsUseCaseProvider)
            .execute();
        if (_disposed) return null;
        if (_accrualsVersion != version) return null;
        switch (result) {
          case Success(:final value):
            _set(state.copyWith(accruals: value));
            return value;
          case Failure(:final error):
            _set(
              state.copyWith(
                accrualsError: _messageOf(
                  error,
                  '연차 발생 내역을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.',
                ),
              ),
            );
            return null;
        }
      } finally {
        if (identical(_accrualsInFlight, holder.future)) _accrualsInFlight = null;
        if (!_disposed && _accrualsVersion == version) {
          _set(state.copyWith(accrualsLoading: false));
        }
      }
    }();
    holder.future = future;
    _accrualsInFlight = future;
    return future;
  }

  void invalidateAccruals() {
    _accrualsVersion += 1;
    _accrualsInFlight = null;
    _set(
      state.copyWith(
        accruals: null,
        accrualsError: '',
        accrualsLoading: false,
      ),
    );
  }

  /// 정책 변경처럼 연차 데이터 전체가 바뀌었을 때 한 번에 무효화
  void invalidateAll() {
    invalidateDashboard();
    invalidateEvents();
    invalidateAccruals();
  }
}

/// `CalendarDataController` 프로바이더 — 앱 전체에서 캐시 하나를 공유한다
final calendarDataProvider =
    NotifierProvider<CalendarDataController, CalendarDataState>(
      CalendarDataController.new,
    );

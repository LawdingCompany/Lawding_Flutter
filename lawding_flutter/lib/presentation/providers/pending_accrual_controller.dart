import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/core/result.dart';
import '../../domain/entities/leave_accrual.dart';
import 'providers.dart';

/// 연차 도래 확인·입력 팝업의 상태.
///
///  · `pendingAccruals` — 아직 확인하지 않은 배치 자동 생성 연차(A, BATCH)
///  · `dismissed` — 「나중에 입력하기」로 닫았는지. **메모리 state 로만** 닫는다(영구 저장 없음).
///    다시 열거나 새로고침(앱 재실행)하면 미확인 연차가 남아 있는 한 다시 뜬다.
class PendingAccrualState {
  final PendingAccrualList? data;
  final bool dismissed;
  final bool loading;

  const PendingAccrualState({
    this.data,
    this.dismissed = false,
    this.loading = false,
  });

  PendingAccrualState copyWith({
    Object? data = _sentinel,
    bool? dismissed,
    bool? loading,
  }) {
    return PendingAccrualState(
      data: identical(data, _sentinel) ? this.data : data as PendingAccrualList?,
      dismissed: dismissed ?? this.dismissed,
      loading: loading ?? this.loading,
    );
  }

  List<PendingAccrualItem> get items =>
      data?.pendingAccruals ?? const <PendingAccrualItem>[];

  int get count => items.length;

  bool get hasPending => items.isNotEmpty;

  /// 남은 연차 계산 기준 하루 평균 근무시간 — 항목 값 우선, 없으면 응답 값
  double? get avgDailyWorkHours => data?.avgDailyWorkHours;
}

const Object _sentinel = Object();

class PendingAccrualController extends Notifier<PendingAccrualState> {
  bool _disposed = false;
  int? _userId;
  int _generation = 0;
  Future<void>? _inFlight;

  @override
  PendingAccrualState build() {
    ref.onDispose(() => _disposed = true);
    return const PendingAccrualState();
  }

  void _set(PendingAccrualState next) {
    if (_disposed) return;
    state = next;
  }

  /// 다른 사용자로 바뀌었거나 로그아웃했을 때 — 이전 사용자의 미확인 목록을 비운다
  void reset([int? userId]) {
    _generation += 1;
    _inFlight = null;
    _userId = userId;
    _set(const PendingAccrualState());
  }

  /// `GET /v1/users/leave-yearly-balance/pending-accruals`
  ///
  /// 성공하면 목록을 갈아 끼우고 `dismissed` 를 푼다(웹과 동일 — 다시 불러온 뒤에는 팝업·배너가 다시 뜬다).
  /// 실패는 조용히 무시한다 — 캘린더 사용을 막지 않는다.
  Future<void> load({required int userId}) {
    final existing = _inFlight;
    if (existing != null && _userId == userId) return existing;
    if (_userId != null && _userId != userId) {
      _set(const PendingAccrualState());
    }
    _userId = userId;
    final generation = ++_generation;
    final holder = _InFlight<void>();
    final future = () async {
      _set(state.copyWith(loading: true));
      try {
        final result = await ref
            .read(getPendingAccrualsUseCaseProvider)
            .execute();
        if (_disposed || generation != _generation) return;
        switch (result) {
          case Success(:final value):
            _set(
              PendingAccrualState(
                data: value,
                dismissed: false,
                loading: false,
              ),
            );
          case Failure():
            // 조용히 넘긴다 — 기존 목록이 있으면 그대로 둔다
            _set(state.copyWith(loading: false));
        }
      } catch (_) {
        if (!_disposed && generation == _generation) {
          _set(state.copyWith(loading: false));
        }
      } finally {
        if (identical(_inFlight, holder.future)) _inFlight = null;
      }
    }();
    holder.future = future;
    _inFlight = future;
    return future;
  }

  /// 「나중에 입력하기」·닫기·바깥 클릭·Esc — 저장하지 않고 이 상태에서만 닫는다
  void dismiss() {
    if (!state.hasPending) return;
    _set(state.copyWith(dismissed: true));
  }

  /// 상단 배너의 「입력하기」 — 닫아 둔 팝업을 즉시 다시 연다
  void reopen() {
    if (!state.hasPending || !state.dismissed) return;
    _set(state.copyWith(dismissed: false));
  }

  /// 확정된 1건을 목록에서 제거한다(다음 건이 있으면 그 건이 같은 자리에 온다)
  void removeConfirmed(int accrualId) {
    final data = state.data;
    if (data == null) return;
    final next = data.pendingAccruals
        .where((item) => item.accrualId != accrualId)
        .toList();
    _set(
      state.copyWith(
        data: data.copyWith(
          pendingAccruals: next,
          pendingCount: next.length,
        ),
      ),
    );
  }
}

final pendingAccrualProvider =
    NotifierProvider<PendingAccrualController, PendingAccrualState>(
      PendingAccrualController.new,
    );

class _InFlight<T> {
  late Future<T> future;
}

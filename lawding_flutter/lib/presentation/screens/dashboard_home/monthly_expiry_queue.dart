import 'dart:async';

import '../../../data/network/network_error.dart';
import '../../../domain/calendar/leave_dashboard_calc.dart';
import '../../../domain/core/result.dart';
import '../../../domain/entities/leave_dashboard.dart';

/// 웹 `DashboardView.tsx` 의 월차 만료일 ON/OFF 저장 큐를 그대로 옮긴 것.
///
///  · 세그먼트를 누르면 서버 응답을 기다리지 않고 화면·공유 캐시를 먼저 바꾼다(0ms 낙관적, ON: 회계연도 말일 / OFF: 법정 만료일).
///  · 저장(PATCH monthly-expiry)은 뒤에서 보내고, 실패했을 때만 마지막으로 저장된 상태로 되돌리고 오류 문구를 알린다.
///  · 저장 중에 다시 누르면 마지막으로 고른 값 하나만 남기고 이어서 저장한다(연타해도 순서가 꼬이지 않는다).
class MonthlyExpiryQueue {
  /// 지금 화면·캐시의 대시보드
  final LeaveDashboard? Function() readDashboard;

  /// 낙관적 반영·롤백 — 공유 캐시(`applyDashboard`)에 바로 쓴다
  final void Function(LeaveDashboard next) applyDashboard;

  /// `PATCH /v1/users/leave-policy/monthly-expiry`
  final Future<Result<void, NetworkError>> Function(bool useFiscalYearExpiry)
  save;

  /// 실패 시 오류 토스트 문구 전달
  final void Function(String message) onError;

  bool _savedValue = false;
  bool _inFlight = false;
  bool? _desired;

  MonthlyExpiryQueue({
    required this.readDashboard,
    required this.applyDashboard,
    required this.save,
    required this.onError,
  });

  /// 마지막으로 저장된 값
  bool get savedValue => _savedValue;

  /// 저장 중인지
  bool get inFlight => _inFlight;

  /// 서버에서 새로 읽어 온 데이터로 되돌릴 기준값을 맞춘다(저장 중에는 건드리지 않는다)
  void syncFromData(LeaveDashboard? data) {
    if (data == null) return;
    // 저장 중이거나 아직 보내지 않은 요청(_desired)이 있으면 되돌릴 기준값을 덮어쓰지 않는다.
    // (applyDashboard 로 화면 상태를 바꾸는 순간 동기적으로 listener 가 불릴 수 있다)
    if (!_inFlight && _desired == null) {
      _savedValue = data.useFiscalYearMonthlyExpiry;
    }
  }

  /// 세그먼트 클릭 — 즉시 화면·캐시를 바꾸고 저장은 뒤에서 이어서 한다
  void toggle(bool next) {
    final current = readDashboard();
    if (current == null || current.useFiscalYearMonthlyExpiry == next) return;
    _desired = next;
    applyDashboard(withMonthlyExpiry(current, next));
    unawaited(_run());
  }

  Future<void> _run() async {
    if (_inFlight) return;
    _inFlight = true;
    try {
      while (_desired != null && _desired != _savedValue) {
        final target = _desired!;
        final result = await save(target);
        switch (result) {
          case Success():
            _savedValue = target;
            if (_desired == target) _desired = null;
          case Failure(:final error):
            _desired = null;
            final current = readDashboard();
            if (current != null) {
              applyDashboard(withMonthlyExpiry(current, _savedValue));
            }
            onError(
              error is ServerError
                  ? error.message
                  : '월차 만료일 설정을 바꾸지 못했어요.',
            );
            return;
        }
      }
    } catch (_) {
      _desired = null;
      final current = readDashboard();
      if (current != null) {
        applyDashboard(withMonthlyExpiry(current, _savedValue));
      }
      onError('월차 만료일 설정을 바꾸지 못했어요.');
    } finally {
      _inFlight = false;
    }
  }
}

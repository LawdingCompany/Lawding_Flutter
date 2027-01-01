import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/domain/entities/leave_policy.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/repositories/calendar_event_repository.dart';
import 'package:lawding_flutter/presentation/screens/calendar_home/event_modal.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

import '../../helpers/fake_leave_policy_repositories.dart';

class _FakeEventRepository implements CalendarEventRepository {
  final List<CalendarEventRequest> createdRequests = [];
  final List<CalendarEventRequest> updatedRequests = [];
  final List<int> deletedIds = [];
  final List<CalendarEventEntity> events = [];
  int nextId = 901;
  bool failCreate = false;

  @override
  Future<Result<List<CalendarEventEntity>, NetworkError>> getCalendarEvents({
    required int year,
    required int month,
  }) async => Success(List.of(events));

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
  }) async {
    createdRequests.add(request);
    if (failCreate) {
      return const Failure(ServerError(message: '일정 저장 실패'));
    }
    return Success(
      CalendarEventCreated(
        id: nextId++,
        title: request.title,
        color: request.color,
      ),
    );
  }

  @override
  Future<Result<void, NetworkError>> updateCalendarEvent({
    required int id,
    required CalendarEventRequest request,
  }) async {
    updatedRequests.add(request);
    return const Success(null);
  }

  @override
  Future<Result<void, NetworkError>> deleteCalendarEvent({
    required int id,
  }) async {
    deletedIds.add(id);
    return const Success(null);
  }
}

class _Harness {
  final _FakeEventRepository repo = _FakeEventRepository();
  final List<EventChange> changes = [];

  _Harness();
}

Future<_Harness> _pumpEventModal(
  WidgetTester tester, {
  EventModalMode mode = EventModalMode.create,
  CalendarEventEntity? event,
  LeavePolicy? policy,
  bool leaveSetupRequired = false,
  double screenWidth = 390,
  double avg = 8,
  int? remaining,
}) async {
  tester.view.physicalSize = Size(screenWidth, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final h = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () {
                showEventModal(
                  context,
                  mode: mode,
                  initialDate: DateTime(2027, 1, 4),
                  event: event,
                  policy: policy,
                  avgDailyWorkHours: avg,
                  remainingMinutes: remaining,
                  leaveSetupRequired: leaveSetupRequired,
                  repository: h.repo,
                  onSaved: h.changes.add,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return h;
}

Future<void> _clearToast(WidgetTester tester) async {
  WebToast.dismissAll();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(WebToast.dismissAll);

  group('EventModal — 파스텔 8색 스와치', () {
    testWidgets('8색 스와치가 모두 있고, 기본은 일반=VIOLET · 연차=BLUE 이며 직접 고른 색은 스위치 전환에도 유지된다', (
      tester,
    ) async {
      await _pumpEventModal(tester, policy: makePolicy());

      for (final code in EventColorCode.values) {
        expect(find.byKey(ValueKey('ev-color-${code.apiValue}')), findsOneWidget);
      }
      // 기본: 일반 일정 = VIOLET
      expect(find.byKey(const ValueKey('ev-color-check-VIOLET')), findsOneWidget);
      expect(find.text('바이올렛'), findsOneWidget);

      // 연차 스위치 ON → 직접 고르지 않았으면 BLUE 로 따라간다
      await _tapKey(tester, 'ev-leave-switch');
      expect(find.byKey(const ValueKey('ev-color-check-BLUE')), findsOneWidget);
      expect(find.text('블루'), findsOneWidget);

      // OFF → 다시 VIOLET
      await _tapKey(tester, 'ev-leave-switch');
      expect(find.byKey(const ValueKey('ev-color-check-VIOLET')), findsOneWidget);

      // 직접 고른 색(EMERALD)은 스위치를 켜도 그대로 유지
      await _tapKey(tester, 'ev-color-EMERALD');
      expect(find.byKey(const ValueKey('ev-color-check-EMERALD')), findsOneWidget);
      expect(find.text('에메랄드'), findsOneWidget);
      await _tapKey(tester, 'ev-leave-switch');
      expect(find.byKey(const ValueKey('ev-color-check-EMERALD')), findsOneWidget);
      expect(find.text('에메랄드'), findsOneWidget);
    });

    testWidgets('360px·390px 모바일에서도 8색 스와치가 한 줄에 들어가고 가로 넘침이 없다', (tester) async {
      for (final width in [360.0, 390.0]) {
        await _pumpEventModal(tester, policy: makePolicy(), screenWidth: width);
        final ys = <double>{};
        for (final code in EventColorCode.values) {
          final rect = tester.getRect(
            find.byKey(ValueKey('ev-color-${code.apiValue}')),
          );
          expect(rect.left, greaterThanOrEqualTo(0));
          expect(rect.right, lessThanOrEqualTo(width));
          ys.add(rect.top);
        }
        expect(ys.length, 1, reason: '$width px 에서 스와치 8개가 한 줄이어야 한다');
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('EventModal — 사용시간 입력', () {
    testWidgets('반차(HALF_DAY) 사용자는 「분」 칸 없이 「시간」 단일 칸만 보인다', (tester) async {
      await _pumpEventModal(
        tester,
        policy: makePolicy(leaveUsageType: LeaveUsageType.halfDay),
      );
      await _tapKey(tester, 'ev-leave-switch');

      expect(find.byKey(const ValueKey('ev-hour')), findsOneWidget);
      expect(find.byKey(const ValueKey('ev-minute')), findsNothing);
      expect(
        find.text('반차(0.5일) 단위 사용자는 분 입력 없이 시간으로만 입력해요.'),
        findsOneWidget,
      );
      // 반차 빠른 칩 → 4시간
      await _tapKey(tester, 'ev-quick-240');
      expect(find.text('4시간 사용'), findsOneWidget);
      expect(find.text('반차 (4시간)'), findsOneWidget);
    });

    testWidgets('시간 단위(HOURLY) 사용자는 시간·분 2칸이 보인다', (tester) async {
      await _pumpEventModal(
        tester,
        policy: makePolicy(leaveUsageType: LeaveUsageType.hourly),
      );
      await _tapKey(tester, 'ev-leave-switch');
      expect(find.byKey(const ValueKey('ev-hour')), findsOneWidget);
      expect(find.byKey(const ValueKey('ev-minute')), findsOneWidget);
    });

    testWidgets('예전에 분 값이 남은 일정(4시간 30분)은 반차 사용자여도 두 칸을 그대로 보여 주고 분을 보존한다', (
      tester,
    ) async {
      final event = CalendarEventEntity(
        id: 5,
        title: '예전 일정',
        description: '',
        startDatetime: DateTime(2027, 1, 4, 9),
        endDatetime: DateTime(2027, 1, 4, 13, 30),
        usedLeaveMinutes: 270,
        isAllDay: false,
        isLeaveEvent: true,
      );
      await _pumpEventModal(
        tester,
        mode: EventModalMode.edit,
        event: event,
        policy: makePolicy(leaveUsageType: LeaveUsageType.halfDay),
      );
      expect(find.byKey(const ValueKey('ev-hour')), findsOneWidget);
      expect(find.byKey(const ValueKey('ev-minute')), findsOneWidget);
      expect(
        find.textContaining('이 일정에는 예전에 입력한 30분이 저장되어 있어요'),
        findsOneWidget,
      );
      // 시간·분 값이 그대로 채워진다
      final hourField = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('ev-hour')),
          matching: find.byType(TextField),
        ),
      );
      final minuteField = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('ev-minute')),
          matching: find.byType(TextField),
        ),
      );
      expect(hourField.controller?.text, '4');
      expect(minuteField.controller?.text, '30');
      expect(find.text('4시간 30분 사용'), findsOneWidget);
    });
  });

  group('EventModal — 푸터 버튼 배치', () {
    testWidgets('등록 모드는 [취소][등록] 두 버튼만 — 삭제 없음', (tester) async {
      await _pumpEventModal(tester, policy: makePolicy());
      expect(find.text('일정 등록'), findsOneWidget);
      expect(find.byKey(const ValueKey('ev-btn-delete')), findsNothing);
      expect(find.text('취소'), findsOneWidget);
      expect(find.text('등록'), findsOneWidget);
    });

    testWidgets('수정 모드는 왼쪽 빨간 고스트 삭제 · 오른쪽 [취소][저장] 순서', (tester) async {
      final event = CalendarEventEntity(
        id: 7,
        title: '수정 대상',
        description: '',
        startDatetime: DateTime(2027, 1, 4, 9),
        endDatetime: DateTime(2027, 1, 4, 18),
        usedLeaveMinutes: 0,
        isAllDay: false,
        isLeaveEvent: false,
        color: EventColorCode.emerald,
      );
      await _pumpEventModal(
        tester,
        mode: EventModalMode.edit,
        event: event,
        policy: makePolicy(),
      );
      expect(find.text('일정 수정'), findsOneWidget);
      expect(find.text('저장'), findsOneWidget);
      expect(find.text('취소'), findsOneWidget);

      final deleteRect = tester.getRect(find.byKey(const ValueKey('ev-btn-delete')));
      final cancelRect = tester.getRect(find.byKey(const ValueKey('ev-btn-cancel')));
      final saveRect = tester.getRect(find.byKey(const ValueKey('ev-btn-save')));
      expect(deleteRect.left, lessThan(cancelRect.left));
      expect(cancelRect.left, lessThan(saveRect.left));
      expect(cancelRect.right, lessThanOrEqualTo(saveRect.left));
      // 저장된 색이 있으면 그 색이 선택돼 있다
      expect(find.byKey(const ValueKey('ev-color-check-EMERALD')), findsOneWidget);
    });
  });

  group('EventModal — 저장·검증·삭제', () {
    testWidgets('제목 없이 등록하면 오류 배너 「제목을 입력해 주세요.」', (tester) async {
      final h = await _pumpEventModal(tester, policy: makePolicy());
      await _tapKey(tester, 'ev-btn-save');
      expect(find.text('제목을 입력해 주세요.'), findsOneWidget);
      expect(h.repo.createdRequests, isEmpty);
    });

    testWidgets('일반 일정 등록 — 제목만 입력하고 등록하면 color null·isLeaveEvent false 로 저장된다', (tester) async {
      final h = await _pumpEventModal(tester, policy: makePolicy());
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '팀 회의');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-btn-save');

      expect(h.repo.createdRequests.length, 1);
      final req = h.repo.createdRequests.single;
      expect(req.title, '팀 회의');
      expect(req.isLeaveEvent, isFalse);
      expect(req.usedLeaveMinutes, 0);
      expect(req.color, isNull);
      expect(req.startDatetime, DateTime(2027, 1, 4, 9));
      expect(req.endDatetime, DateTime(2027, 1, 4, 18));

      expect(h.changes.single.kind, EventChangeKind.created);
      expect(h.changes.single.after?.id, 901);
      expect(find.text('일정 등록'), findsNothing, reason: '저장 후 모달이 닫힌다');
      expect(find.text('일정을 등록했어요.'), findsOneWidget);
      await _clearToast(tester);
    });

    testWidgets('연차 일정 등록 — 사용시간 없이 저장하면 「사용시간을 입력해 주세요.」, 1시간 입력 후 색을 고르면 그 색으로 저장', (
      tester,
    ) async {
      final h = await _pumpEventModal(
        tester,
        policy: makePolicy(leaveUsageType: LeaveUsageType.hourly),
      );
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '반차');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-leave-switch');
      // 기본값(하루 8시간 = 8시간)이 자동으로 채워지므로 사용시간 검증은 0 으로 만든 뒤 확인한다
      final hourField = find.descendant(
        of: find.byKey(const ValueKey('ev-hour')),
        matching: find.byType(TextField),
      );
      await tester.enterText(hourField, '0');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-btn-save');
      expect(find.text('사용시간을 입력해 주세요.'), findsOneWidget);
      expect(h.repo.createdRequests, isEmpty);

      await _tapKey(tester, 'ev-quick-60');
      await _tapKey(tester, 'ev-color-ROSE');
      await _tapKey(tester, 'ev-btn-save');

      final req = h.repo.createdRequests.single;
      expect(req.isLeaveEvent, isTrue);
      expect(req.usedLeaveMinutes, 60);
      expect(req.color, EventColorCode.rose);
      expect(h.changes.single.after?.usedLeaveMinutes, 60);
      expect(h.changes.single.after?.color, EventColorCode.rose);
      expect(find.text('연차 일정을 등록했어요.'), findsOneWidget);
      await _clearToast(tester);
    });

    testWidgets('남은 연차보다 많이 사용하면 저장을 막는다', (tester) async {
      final h = await _pumpEventModal(
        tester,
        policy: makePolicy(leaveUsageType: LeaveUsageType.hourly),
        remaining: 120,
      );
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '연차');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-leave-switch'); // 8시간 자동
      await _tapKey(tester, 'ev-btn-save');
      expect(find.text('남은 연차(2시간)보다 많이 사용할 수 없어요.'), findsOneWidget);
      expect(h.repo.createdRequests, isEmpty);
    });

    testWidgets('연차일수 미입력 상태 — 안내 배너·스위치 잠금, 연차 일정 등록 차단(일반 일정은 허용)', (
      tester,
    ) async {
      final h = await _pumpEventModal(
        tester,
        policy: makePolicy(leaveUsageType: LeaveUsageType.hourly),
        leaveSetupRequired: true,
      );
      expect(find.text('연차일수가 아직 입력되지 않았어요'), findsOneWidget);
      expect(
        find.text('연차일수를 먼저 입력해야 연차 일정을 등록할 수 있어요.'),
        findsOneWidget,
      );
      // 스위치를 눌러도 켜지지 않는다
      await _tapKey(tester, 'ev-leave-switch');
      expect(find.byKey(const ValueKey('ev-hour')), findsNothing);

      // 일반 일정은 그대로 등록된다
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '일반 일정');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-btn-save');
      expect(h.repo.createdRequests.length, 1);
      expect(h.repo.createdRequests.single.isLeaveEvent, isFalse);
      await _clearToast(tester);
    });

    testWidgets('수정 모드 — 삭제 → 확인 모달 「일정을 삭제할까요?」 → 삭제 완료 시 삭제 콜백·토스트·모달 닫힘', (
      tester,
    ) async {
      final event = CalendarEventEntity(
        id: 7,
        title: '수정 대상',
        description: '',
        startDatetime: DateTime(2027, 1, 4, 9),
        endDatetime: DateTime(2027, 1, 4, 18),
        usedLeaveMinutes: 0,
        isAllDay: false,
        isLeaveEvent: false,
      );
      final h = await _pumpEventModal(
        tester,
        mode: EventModalMode.edit,
        event: event,
        policy: makePolicy(),
      );
      await _tapKey(tester, 'ev-btn-delete');
      expect(find.text('일정을 삭제할까요?'), findsOneWidget);
      expect(find.text('삭제한 일정은 되돌릴 수 없어요.'), findsOneWidget);

      await tester.tap(find.text('삭제').last);
      await tester.pumpAndSettle();

      expect(h.repo.deletedIds, [7]);
      expect(h.changes.single.kind, EventChangeKind.deleted);
      expect(h.changes.single.before?.id, 7);
      expect(find.text('일정을 삭제했어요.'), findsOneWidget);
      expect(find.text('일정 수정'), findsNothing);
      await _clearToast(tester);
    });

    testWidgets('저장 실패는 서버 메시지를 오류 배너로 보여 주고 모달을 유지한다', (tester) async {
      final h = await _pumpEventModal(tester, policy: makePolicy());
      h.repo.failCreate = true;
      await tester.enterText(find.byKey(const ValueKey('ev-title')), '제목');
      await tester.pumpAndSettle();
      await _tapKey(tester, 'ev-btn-save');
      expect(find.text('일정 저장 실패'), findsOneWidget);
      expect(find.text('일정 등록'), findsOneWidget);
    });
  });
}

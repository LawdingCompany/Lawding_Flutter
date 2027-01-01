import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/calendar/calendar_formatters.dart';
import 'package:lawding_flutter/domain/calendar/policy_form.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/presentation/screens/onboarding/widgets/work_pattern_editor.dart';

/// 테스트 호스트 — WorkPatternEditor 의 onChange 로 폼을 들고 있다.
class _EditorHost extends StatefulWidget {
  final PolicyFormState initial;

  const _EditorHost({super.key, required this.initial});

  @override
  State<_EditorHost> createState() => _EditorHostState();
}

class _EditorHostState extends State<_EditorHost> {
  late PolicyFormState form = widget.initial;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: WorkPatternEditor(
            form: form,
            onChanged: (next) {
              setState(() => form = next);
            },
          ),
        ),
      ),
    );
  }
}

PolicyFormState _form({
  required Map<String, (int, int, int, int)> days,
  bool breakEnabled = true,
  TimeValue breakStart = const TimeValue(12, 0),
  TimeValue breakEnd = const TimeValue(13, 0),
  LeaveUsageType usageType = LeaveUsageType.hourly,
}) {
  final map = <String, DayForm>{};
  for (final key in dayKeys) {
    final d = days[key];
    map[key] = d == null
        ? const DayForm(
            enabled: false,
            start: TimeValue(9, 0),
            end: TimeValue(18, 0),
          )
        : DayForm(
            enabled: true,
            start: TimeValue(d.$1, d.$2),
            end: TimeValue(d.$3, d.$4),
          );
  }
  return PolicyFormState(
    hireDate: null,
    basis: 1,
    fiscalMonth: 1,
    days: map,
    breakEnabled: breakEnabled,
    breakStart: breakStart,
    breakEnd: breakEnd,
    companySize: null,
    usageType: usageType,
  );
}

Map<String, (int, int, int, int)> _weekdays(int sh, int sm, int eh, int em) => {
  for (final k in weekdayKeys) k: (sh, sm, eh, em),
};

/// WebTimeField 드롭다운에서 시/분을 고르고 바깥을 눌러 닫는다
Future<void> _pickTime(
  WidgetTester tester,
  String fieldKey, {
  int? hour,
  int? minute,
}) async {
  final field = find.byKey(ValueKey(fieldKey));
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.tap(field);
  await tester.pump();
  if (hour != null) {
    final opt = find.byKey(ValueKey('time-option-hour-$hour'));
    expect(opt, findsOneWidget, reason: 'hour option $hour');
    await tester.tap(opt);
    await tester.pump();
  }
  if (minute != null) {
    final opt = find.byKey(ValueKey('time-option-minute-$minute'));
    expect(opt, findsOneWidget, reason: 'minute option $minute');
    await tester.tap(opt);
    await tester.pump();
  }
  await tester.tapAt(const Offset(4, 4));
  await tester.pump();
}

void main() {
  group('WorkPatternEditor — 연차 사용 단위 제한', () {
    testWidgets('주 15시간 미만 — 4개 전부 비활성(누르면 opacity 0.55) + 안내', (tester) async {
      final hostKey = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _EditorHost(
          key: hostKey,
          initial: _form(
            days: {'MONDAY': (9, 0, 13, 0)},
            breakEnabled: false,
            usageType: LeaveUsageType.fullDay,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('주 소정근로시간이 15시간 이상이어야 연차가 발생해요.'),
        findsOneWidget,
      );
      expect(find.textContaining('지금 주 소정근로시간은 4시간이에요.'), findsOneWidget);

      final opacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(const ValueKey('usage-HOURLY')),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 0.55);

      await tester.ensureVisible(find.byKey(const ValueKey('usage-HOURLY')));
      await tester.tap(find.byKey(const ValueKey('usage-HOURLY')));
      await tester.pumpAndSettle();
      expect(hostKey.currentState!.form.usageType, LeaveUsageType.fullDay);
      expect(
        validateWorkSchedule(hostKey.currentState!.form),
        '주 소정근로시간이 15시간 이상이어야 연차가 발생해요. 근무 요일·시간을 다시 확인해 주세요.',
      );
    });

    testWidgets('주 15시간 정각 — 4개 모두 활성, 눌러서 사용 단위를 바꿀 수 있다', (tester) async {
      final hostKey = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _EditorHost(
          key: hostKey,
          initial: _form(
            days: _weekdays(9, 0, 12, 0),
            breakEnabled: false,
            usageType: LeaveUsageType.hourly,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('usage-notice')), findsNothing);
      expect(find.textContaining('주 5일 · 하루 3시간'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('usage-HALF_DAY')));
      await tester.tap(find.byKey(const ValueKey('usage-HALF_DAY')));
      await tester.pumpAndSettle();
      expect(hostKey.currentState!.form.usageType, LeaveUsageType.halfDay);

      final opacity = tester.widget<Opacity>(
        find.ancestor(
          of: find.byKey(const ValueKey('usage-FULL_DAY')),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 1.0);
    });

    testWidgets('하루 평균이 7시간 30분(n시간 m분) — 시간 단위만 활성 + 자동 전환·안내', (tester) async {
      final hostKey = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _EditorHost(
          key: hostKey,
          initial: _form(
            days: _weekdays(9, 0, 17, 30),
            usageType: LeaveUsageType.fullDay,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(hostKey.currentState!.form.usageType, LeaveUsageType.hourly);
      expect(
        find.textContaining('하루 평균 근로시간이 7시간 30분이라 시간 단위만 선택할 수 있어요.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('연차 사용 단위를 시간 단위로 자동으로 바꿨어요.'),
        findsOneWidget,
      );
      expect(find.textContaining('지금 하루 평균 근로시간은 7시간 30분이에요.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('usage-FULL_DAY')));
      await tester.tap(find.byKey(const ValueKey('usage-FULL_DAY')));
      await tester.pumpAndSettle();
      expect(hostKey.currentState!.form.usageType, LeaveUsageType.hourly);
    });

    testWidgets('요일별 근로시간이 다르면(평균은 정각 7시간) 시간 단위만 활성 + 자동 전환', (tester) async {
      final hostKey = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _EditorHost(
          key: hostKey,
          initial: _form(
            days: {
              'MONDAY': (9, 0, 18, 0),
              'TUESDAY': (9, 0, 18, 0),
              'WEDNESDAY': (9, 0, 18, 0),
              'THURSDAY': (9, 0, 14, 0),
            },
            usageType: LeaveUsageType.halfDay,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(hostKey.currentState!.form.usageType, LeaveUsageType.hourly);
      expect(
        find.textContaining('근무 요일마다 근로시간이 달라 시간 단위만 선택할 수 있어요.'),
        findsOneWidget,
      );
      expect(find.textContaining('주 4일 · 하루 7시간'), findsOneWidget);
    });
  });

  group('WorkPatternEditor — 하루 8시간·한 주 40시간 상한', () {
    testWidgets('종료 시간을 오후 7시로 바꾸면 8시간에 맞게 오후 6시로 보정 + 안내', (tester) async {
      final key = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_EditorHost(key: key, initial: defaultPolicyForm()));
      await tester.pumpAndSettle();

      await _pickTime(tester, 'work-end-MONDAY', hour: 19);

      expect(key.currentState!.form.days['MONDAY']!.end, const TimeValue(18, 0));
      expect(
        find.textContaining('하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 월요일 종료 시간을 오후 6:00으로 맞췄어요.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('work-notice')), findsOneWidget);
    });

    testWidgets('주 40시간이 찬 상태에서 토요일을 켜면 켜지지 않고 안내', (tester) async {
      final key = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_EditorHost(key: key, initial: defaultPolicyForm()));
      await tester.pumpAndSettle();

      final sat = find.byKey(const ValueKey('work-toggle-SATURDAY'));
      await tester.ensureVisible(sat);
      await tester.tap(sat);
      await tester.pumpAndSettle();

      expect(key.currentState!.form.days['SATURDAY']!.enabled, isFalse);
      expect(
        find.textContaining('한 주 소정근로시간은 최대 40시간까지 입력할 수 있어요. 다른 날 근무시간을 줄인 뒤 토요일을 다시 켜 주세요.'),
        findsOneWidget,
      );
    });

    testWidgets('월~금 일괄 적용 — 종료를 오후 7시로 두면 8시간에 맞게 보정하고 안내', (tester) async {
      final key = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_EditorHost(key: key, initial: defaultPolicyForm()));
      await tester.pumpAndSettle();

      await _pickTime(tester, 'bulk-end', hour: 19);
      final apply = find.byKey(const ValueKey('work-bulk-apply'));
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await tester.pump();

      expect(key.currentState!.form.days['MONDAY']!.end, const TimeValue(18, 0));
      expect(
        find.textContaining('하루 소정근로시간은 최대 8시간까지 입력할 수 있어요. 월~금 종료 시간을 오후 6:00으로 맞췄어요.'),
        findsOneWidget,
      );

      // 상한에 걸리지 않는 일괄 적용은 성공 안내를 보여 주고 4초 뒤 자동으로 지운다
      await _pickTime(tester, 'bulk-end', hour: 16);
      await tester.tap(apply);
      await tester.pump();
      expect(
        find.textContaining('월~금 근무 5일에 오전 9:00 ~ 오후 4:00을 적용했어요.'),
        findsOneWidget,
      );
      expect(key.currentState!.form.days['FRIDAY']!.end, const TimeValue(16, 0));
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const ValueKey('bulk-note')), findsNothing);
    });

    testWidgets('휴게시간을 끄면 하루 8시간·주 40시간 소정근로시간을 넘어 바꿀 수 없다', (tester) async {
      final key = GlobalKey<_EditorHostState>();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_EditorHost(key: key, initial: defaultPolicyForm()));
      await tester.pumpAndSettle();

      final breakSwitch = find.byKey(const ValueKey('break-enabled'));
      await tester.ensureVisible(breakSwitch);
      await tester.tap(breakSwitch);
      await tester.pumpAndSettle();

      expect(key.currentState!.form.breakEnabled, isTrue);
      expect(
        find.textContaining('휴게시간을 줄이면 하루 8시간·한 주 40시간 소정근로시간을 넘어서 바꿀 수 없어요. 근무시간을 먼저 줄여 주세요.'),
        findsOneWidget,
      );
    });
  });
}

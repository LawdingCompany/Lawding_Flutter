import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/presentation/providers/providers.dart';
import 'package:lawding_flutter/presentation/screens/shell/web_calendar_shell.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });

  late ProviderContainer container;
  var feedbackTaps = 0;
  var calculatorTaps = 0;
  var dictionaryTaps = 0;
  final tabChanges = <WebShellTab>[];

  setUp(() {
    feedbackTaps = 0;
    calculatorTaps = 0;
    dictionaryTaps = 0;
    tabChanges.clear();
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  Future<void> pumpShell(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    int initialTabIndex = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: WebCalendarShell(
            initialTabIndex: initialTabIndex,
            calendarTab: const Center(child: Text('CAL_TAB')),
            dashboardTab: const Center(child: Text('DASH_TAB')),
            settingsTab: const Center(child: Text('SET_TAB')),
            onOpenFeedback: () => feedbackTaps++,
            onOpenCalculator: () => calculatorTaps++,
            onOpenDictionary: () => dictionaryTaps++,
            onTabChanged: tabChanges.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('3탭 셸 — 좁은 화면(폰)', () {
    testWidgets('첫 화면은 캘린더 탭이고 하단 3탭 캘린더·대시보드·설정이 보인다', (tester) async {
      await pumpShell(tester);

      expect(find.text('CAL_TAB'), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsOneWidget);

      // 하단 탭 라벨 3개
      expect(find.text('캘린더'), findsOneWidget);
      expect(find.text('대시보드'), findsOneWidget);
      expect(find.text('설정'), findsOneWidget);
      // 폰에서는 헤더 가운데 pill 탭이 없다
      expect(find.byKey(const ValueKey('shell-nav-calendar')), findsNothing);
    });

    testWidgets('하단 탭을 누르면 화면·activeTabIndexProvider·콜백이 함께 바뀐다', (
      tester,
    ) async {
      await pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey('shell-tab-dashboard')));
      await tester.pumpAndSettle();
      expect(find.text('DASH_TAB'), findsOneWidget);
      expect(container.read(activeTabIndexProvider), 1);
      expect(tabChanges.last, WebShellTab.dashboard);

      await tester.tap(find.byKey(const ValueKey('shell-tab-settings')));
      await tester.pumpAndSettle();
      expect(find.text('SET_TAB'), findsOneWidget);
      expect(container.read(activeTabIndexProvider), 2);

      await tester.tap(find.byKey(const ValueKey('shell-tab-calendar')));
      await tester.pumpAndSettle();
      expect(find.text('CAL_TAB'), findsOneWidget);
      expect(container.read(activeTabIndexProvider), 0);
    });

    testWidgets('같은 탭을 다시 누르면 콜백이 중복 호출되지 않는다', (tester) async {
      await pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey('shell-tab-calendar')));
      await tester.pumpAndSettle();
      expect(tabChanges, isEmpty);
    });

    testWidgets('상단 피드백·사전·계산기 버튼과 아바타(설정) 동작', (tester) async {
      await pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey('shell-feedback')));
      expect(feedbackTaps, 1);

      await tester.tap(find.byKey(const ValueKey('shell-dictionary')));
      expect(dictionaryTaps, 1);

      await tester.tap(find.byKey(const ValueKey('shell-calculator')));
      expect(calculatorTaps, 1);

      await tester.tap(find.byKey(const ValueKey('shell-avatar')));
      await tester.pumpAndSettle();
      expect(find.text('SET_TAB'), findsOneWidget);
      expect(container.read(activeTabIndexProvider), 2);
    });

    testWidgets('바깥에서 activeTabIndexProvider 를 바꾸면 그 탭으로 이동한다 (딥링크·대시보드 링크)', (
      tester,
    ) async {
      await pumpShell(tester);

      container.read(activeTabIndexProvider.notifier).state = 1;
      await tester.pumpAndSettle();
      expect(find.text('DASH_TAB'), findsOneWidget);
      expect(tabChanges.last, WebShellTab.dashboard);

      container.read(activeTabIndexProvider.notifier).state = 0;
      await tester.pumpAndSettle();
      expect(find.text('CAL_TAB'), findsOneWidget);
    });

    testWidgets('initialTabIndex 로 대시보드 탭부터 열 수 있다', (tester) async {
      await pumpShell(tester, initialTabIndex: 1);
      expect(find.text('DASH_TAB'), findsOneWidget);
    });
  });

  group('3탭 셸 — 넓은 화면', () {
    testWidgets('헤더 가운데 3탭 pill 이 있고 하단 탭 바는 없다', (tester) async {
      await pumpShell(tester, size: const Size(1024, 800));

      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsNothing);
      expect(find.byKey(const ValueKey('shell-nav-calendar')), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-nav-dashboard')), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-nav-settings')), findsOneWidget);

      // 넓은 화면에서는 버튼 라벨이 함께 보인다
      expect(find.text('피드백'), findsOneWidget);
      expect(find.text('연차 계산기'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shell-nav-settings')));
      await tester.pumpAndSettle();
      expect(find.text('SET_TAB'), findsOneWidget);
      expect(container.read(activeTabIndexProvider), 2);
    });
  });
}

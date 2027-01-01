import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/presentation/screens/onboarding/widgets/hire_date_field.dart';

void main() {
  group('HireDateField', () {
    testWidgets('8자리 직접 입력 → 2023.03.02 자동 포맷 + 미리보기 + onChange', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      DateTime? picked;
      String? lastError;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(16),
                child: HireDateField(
                  value: picked,
                  maxDate: DateTime(2027, 1, 1),
                  onChange: (d) => setState(() => picked = d),
                  onErrorChange: (e) => lastError = e,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final field = find.byType(TextField);
      await tester.enterText(field, '20230302');
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(picked!.year, 2023);
      expect(picked!.month, 3);
      expect(picked!.day, 2);
      expect(
        tester.widget<TextField>(field).controller!.text,
        '2023.03.02',
      );
      expect(find.text('2023년 3월 2일 (목)'), findsOneWidget);
      expect(lastError, '');
    });

    testWidgets('미래 입사일·1950년 이전·실존하지 않는 날짜는 오류', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      DateTime? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(16),
                child: HireDateField(
                  value: picked,
                  maxDate: DateTime(2027, 1, 1),
                  onChange: (d) => setState(() => picked = d),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final field = find.byType(TextField);

      await tester.enterText(field, '20270102');
      await tester.pumpAndSettle();
      expect(find.text('입사일은 오늘 이후로 정할 수 없어요.'), findsOneWidget);
      expect(picked, isNull);

      await tester.enterText(field, '19491231');
      await tester.pumpAndSettle();
      expect(find.text('입사일은 1950년 이후 날짜로 입력해 주세요.'), findsOneWidget);
      expect(picked, isNull);

      await tester.enterText(field, '20230230');
      await tester.pumpAndSettle();
      expect(find.text('존재하지 않는 날짜예요. 다시 확인해 주세요.'), findsOneWidget);
      expect(picked, isNull);
    });

    testWidgets('달력 아이콘 → 미니 달력에서 날짜 선택, maxDate 밖은 비활성', (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      DateTime? picked = DateTime(2026, 12, 15);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(16),
                child: HireDateField(
                  value: picked,
                  maxDate: DateTime(2027, 1, 1),
                  onChange: (d) => setState(() => picked = d),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 달력 열기 → 선택된 달(2026년 12월) 표시
      await tester.tap(find.byKey(const ValueKey('hire-date-calendar-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('2026년 12월'), findsOneWidget);

      // 12월 20일 선택 → 값 갱신 + 달력 닫힘
      await tester.tap(find.byKey(const ValueKey('mini-cal-2026-12-20')));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2026, 12, 20));
      expect(find.text('2026년 12월'), findsNothing);
      expect(find.text('2026년 12월 20일 (일)'), findsOneWidget);

      // 다시 열어 다음 달로 이동 → 2027-01-02 는 오늘 이후라 비활성
      await tester.tap(find.byKey(const ValueKey('hire-date-calendar-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('다음 달'));
      await tester.pumpAndSettle();
      expect(find.text('2027년 1월'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('mini-cal-2027-01-02')));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2026, 12, 20));
    });
  });
}

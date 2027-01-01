import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/shared/widgets/web_confirm_dialog.dart';
import 'package:lawding_flutter/shared/widgets/web_modal.dart';
import 'package:lawding_flutter/shared/widgets/web_switch.dart';
import 'package:lawding_flutter/shared/widgets/web_toast.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.reset());
  await tester.pumpWidget(MaterialApp(home: child));
}

void main() {
  tearDown(WebToast.dismissAll);

  group('WebSwitch', () {
    testWidgets('트랙은 46×26, 누르면 다음 값(true)을 알려준다', (tester) async {
      bool? changed;
      await _pump(
        tester,
        Scaffold(
          body: Center(
            child: WebSwitch(
              value: false,
              semanticLabel: '종일',
              onChanged: (v) => changed = v,
            ),
          ),
        ),
      );

      final size = tester.getSize(
        find.descendant(
          of: find.byType(WebSwitch),
          matching: find.byType(AnimatedContainer),
        ),
      );
      expect(size, const Size(46, 26));

      await tester.tap(find.byType(WebSwitch));
      expect(changed, isTrue);
    });

    testWidgets('켜져 있으면 누를 때 false 를 알려준다', (tester) async {
      bool? changed;
      await _pump(
        tester,
        Scaffold(
          body: Center(
            child: WebSwitch(value: true, onChanged: (v) => changed = v),
          ),
        ),
      );

      await tester.tap(find.byType(WebSwitch));
      expect(changed, isFalse);
    });

    testWidgets('비활성(onChanged null)이면 눌러도 바뀌지 않는다', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: Center(child: WebSwitch(value: false, onChanged: null)),
        ),
      );

      await tester.tap(find.byType(WebSwitch));
      await tester.pump();
      expect(find.byType(WebSwitch), findsOneWidget);
    });
  });

  group('WebConfirmDialog', () {
    testWidgets('제목·본문과 [아니오][네] 순서(왼쪽 아니오 · 오른쪽 네)', (tester) async {
      var cancelled = 0;
      var confirmed = 0;
      await _pump(
        tester,
        Scaffold(
          body: Center(
            child: WebConfirmDialog(
              title: '연차일수를 다시 설정할까요?',
              message: '지금 잔액과 기존 입력이 새 값으로 바뀌어요.',
              onCancel: () => cancelled++,
              onConfirm: () => confirmed++,
            ),
          ),
        ),
      );

      expect(find.text('연차일수를 다시 설정할까요?'), findsOneWidget);
      expect(find.text('지금 잔액과 기존 입력이 새 값으로 바뀌어요.'), findsOneWidget);
      final no = tester.getCenter(find.text('아니오')).dx;
      final yes = tester.getCenter(find.text('네')).dx;
      expect(no, lessThan(yes));

      await tester.tap(find.text('아니오'));
      expect(cancelled, 1);
      expect(confirmed, 0);

      await tester.tap(find.text('네'));
      expect(confirmed, 1);
    });

    testWidgets('처리 중(busy)에는 「처리 중…」으로 바뀌고 버튼이 잠긴다', (tester) async {
      var cancelled = 0;
      var confirmed = 0;
      await _pump(
        tester,
        Scaffold(
          body: Center(
            child: WebConfirmDialog(
              title: '삭제할까요?',
              message: '되돌릴 수 없어요.',
              confirmLabel: '삭제',
              tone: WebConfirmTone.danger,
              busy: true,
              onCancel: () => cancelled++,
              onConfirm: () => confirmed++,
            ),
          ),
        ),
      );

      expect(find.text('처리 중…'), findsOneWidget);
      expect(find.text('삭제'), findsNothing);
      await tester.tap(find.text('처리 중…'));
      await tester.tap(find.text('아니오'));
      expect(cancelled, 0);
      expect(confirmed, 0);
    });

    testWidgets('문구를 바꾸면 그 라벨로 그려진다 (취소/삭제)', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: Center(
            child: WebConfirmDialog(
              title: '일정을 삭제할까요?',
              message: '삭제한 일정은 되돌릴 수 없어요.',
              cancelLabel: '취소',
              confirmLabel: '삭제',
              tone: WebConfirmTone.danger,
              onCancel: () {},
              onConfirm: () {},
            ),
          ),
        ),
      );

      expect(find.text('취소'), findsOneWidget);
      expect(find.text('삭제'), findsOneWidget);
    });
  });

  group('showWebConfirmDialog', () {
    Future<void> openDialog(
      WidgetTester tester,
      void Function(bool?) onResult, {
      String message = '메시지',
    }) async {
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  final result = await showWebConfirmDialog(
                    context: context,
                    title: '로그아웃할까요?',
                    message: message,
                  );
                  onResult(result);
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    testWidgets('「네」를 누르면 true', (tester) async {
      bool? result;
      await openDialog(tester, (r) => result = r);
      expect(find.text('로그아웃할까요?'), findsOneWidget);

      await tester.tap(find.text('네'));
      await tester.pumpAndSettle();

      expect(result, isTrue);
      expect(find.text('로그아웃할까요?'), findsNothing);
    });

    testWidgets('「아니오」를 누르면 false', (tester) async {
      bool? result;
      await openDialog(tester, (r) => result = r);

      await tester.tap(find.text('아니오'));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });

    testWidgets('바깥(딤)을 누르면 취소(false)로 닫힌다', (tester) async {
      bool? result = true;
      await openDialog(tester, (r) => result = r);

      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      expect(result, isFalse);
      expect(find.text('로그아웃할까요?'), findsNothing);
    });

    testWidgets('Esc 를 누르면 false 로 닫힌다 (확인 모달은 헤더 X 가 없다)', (tester) async {
      bool? result;
      await openDialog(tester, (r) => result = r);
      // 웹 ConfirmDialog 는 제목만 가운데 표시하고 헤더 X 버튼은 없다
      expect(find.byIcon(Icons.close_rounded), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(result, isFalse);
      expect(find.text('로그아웃할까요?'), findsNothing);
    });
  });

  group('showWebModal', () {
    testWidgets('헤더 제목·본문·푸터를 그리고 X·바깥 클릭으로 닫힌다', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showWebModal<void>(
                    context: context,
                    title: '일정 등록',
                    builder: (_) => const Text('본문 내용'),
                    footerBuilder: (_) => const SizedBox(
                      height: 48,
                      child: Center(child: Text('푸터')),
                    ),
                  );
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      expect(find.text('일정 등록'), findsOneWidget);
      expect(find.text('본문 내용'), findsOneWidget);
      expect(find.text('푸터'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('일정 등록'), findsNothing);

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('일정 등록'), findsNothing);
    });

    testWidgets('dismissible=false(저장 중)면 X·바깥 클릭으로 닫히지 않는다', (tester) async {
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  showWebModal<void>(
                    context: context,
                    title: '저장 중 모달',
                    dismissible: false,
                    builder: (_) => const Text('저장하고 있어요'),
                  );
                },
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('저장 중 모달'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('저장 중 모달'), findsOneWidget);
    });

    testWidgets('scrollResetKey 가 바뀌면 본문 스크롤을 맨 위로 되돌린다', (tester) async {
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.reset());

      var resetKey = 0;
      late StateSetter setState;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setStateFn) {
                setState = setStateFn;
                return Center(
                  child: WebModal(
                    title: '긴 본문',
                    scrollResetKey: resetKey,
                    child: Column(
                      children: [
                        for (var i = 0; i < 40; i++)
                          SizedBox(height: 40, child: Text('줄 $i')),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

      final scrollable = find.descendant(
        of: find.byType(WebModal),
        matching: find.byType(Scrollable),
      );
      await tester.drag(scrollable, const Offset(0, -400));
      await tester.pumpAndSettle();
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.pixels, greaterThan(0));

      setState(() => resetKey = 1);
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
    });
  });

  group('WebToast', () {
    Future<BuildContext> pumpToastHost(WidgetTester tester) async {
      late BuildContext hostContext;
      await _pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox();
            },
          ),
        ),
      );
      return hostContext;
    }

    testWidgets('메시지를 띄우고 3.2초 뒤 사라진다', (tester) async {
      final context = await pumpToastHost(tester);

      WebToast.show(context, '저장했어요.');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('저장했어요.'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3300));
      await tester.pumpAndSettle();
      expect(find.text('저장했어요.'), findsNothing);
      WebToast.dismissAll();
    });

    testWidgets('톤별 아이콘 — 성공·오류·정보', (tester) async {
      final context = await pumpToastHost(tester);

      WebToast.show(context, '성공', tone: WebToastTone.success);
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      WebToast.show(context, '실패', tone: WebToastTone.error);
      await tester.pump();
      expect(find.byIcon(Icons.error_rounded), findsOneWidget);

      WebToast.show(context, '안내', tone: WebToastTone.info);
      await tester.pump();
      expect(find.byIcon(Icons.info_rounded), findsOneWidget);
      WebToast.dismissAll();
    });

    testWidgets('최대 3개만 보이고 오래된 것부터 내려간다', (tester) async {
      final context = await pumpToastHost(tester);

      WebToast.show(context, '첫 번째');
      WebToast.show(context, '두 번째');
      WebToast.show(context, '세 번째');
      await tester.pump();
      expect(find.text('첫 번째'), findsOneWidget);

      WebToast.show(context, '네 번째');
      await tester.pump();

      expect(find.text('첫 번째'), findsNothing);
      expect(find.text('두 번째'), findsOneWidget);
      expect(find.text('세 번째'), findsOneWidget);
      expect(find.text('네 번째'), findsOneWidget);
      WebToast.dismissAll();
    });
  });
}

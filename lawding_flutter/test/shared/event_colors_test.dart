import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/shared/theme/event_colors.dart';

/// 2027-01-01 확정 파스텔 8색 팔레트 (brief 확정 hex)
const _expectedHex = <EventColorCode, (String bg, String text, String dot)>{
  EventColorCode.blue: ('DBEAFE', '1D4ED8', '3B82F6'),
  EventColorCode.violet: ('EFEAFF', '5A3FC9', '7C5CFA'),
  EventColorCode.emerald: ('D1FAE5', '047857', '10B981'),
  EventColorCode.amber: ('FEF3C7', 'B45309', 'F59E0B'),
  EventColorCode.rose: ('FFE4E6', 'BE123C', 'F43F5E'),
  EventColorCode.teal: ('CCFBF1', '0F766E', '14B8A6'),
  EventColorCode.orange: ('FFEDD5', 'C2410C', 'F97316'),
  EventColorCode.charcoal: ('E5E7EB', '1F2937', '374151'),
};

String _hex(Color color) => (color.toARGB32() & 0xFFFFFF)
    .toRadixString(16)
    .padLeft(6, '0')
    .toUpperCase();

void main() {
  group('EventColorCode.fromApi', () {
    test('8색 코드를 대소문자·공백과 무관하게 정규화한다', () {
      expect(EventColorCode.fromApi('BLUE'), EventColorCode.blue);
      expect(EventColorCode.fromApi(' teal '), EventColorCode.teal);
      expect(EventColorCode.fromApi('OrAnGe'), EventColorCode.orange);
      expect(EventColorCode.fromApi('CHARCOAL'), EventColorCode.charcoal);
    });

    test('null·누락·빈 문자열·모르는 값은 null(미지정)', () {
      expect(EventColorCode.fromApi(null), isNull);
      expect(EventColorCode.fromApi(''), isNull);
      expect(EventColorCode.fromApi('   '), isNull);
      expect(EventColorCode.fromApi('PINK'), isNull);
      expect(EventColorCode.fromApi(123), isNull);
    });

    test('종류별 기본색 — 연차 BLUE, 일반 VIOLET', () {
      expect(
        EventColorCode.defaultFor(isLeaveEvent: true),
        EventColorCode.blue,
      );
      expect(
        EventColorCode.defaultFor(isLeaveEvent: false),
        EventColorCode.violet,
      );
      expect(
        EventColorCode.resolve(color: null, isLeaveEvent: true),
        EventColorCode.blue,
      );
      expect(
        EventColorCode.resolve(color: null, isLeaveEvent: false),
        EventColorCode.violet,
      );
      expect(
        EventColorCode.resolve(color: EventColorCode.rose, isLeaveEvent: true),
        EventColorCode.rose,
      );
    });
  });

  group('EventColors 팔레트', () {
    test('확정 hex 8색이 그대로 들어 있다', () {
      for (final entry in _expectedHex.entries) {
        final spec = EventColors.of(entry.key);
        final (bg, text, dot) = entry.value;
        expect(_hex(spec.bg), bg, reason: '${entry.key.apiValue} bg');
        expect(_hex(spec.text), text, reason: '${entry.key.apiValue} text');
        expect(_hex(spec.dot), dot, reason: '${entry.key.apiValue} dot');
        expect(spec.code, entry.key);
        expect(spec.label, isNotEmpty);
      }
    });

    test('표시 순서는 BLUE·VIOLET·EMERALD·AMBER·ROSE·TEAL·ORANGE·CHARCOAL', () {
      expect(EventColors.order, [
        EventColorCode.blue,
        EventColorCode.violet,
        EventColorCode.emerald,
        EventColorCode.amber,
        EventColorCode.rose,
        EventColorCode.teal,
        EventColorCode.orange,
        EventColorCode.charcoal,
      ]);
      expect(EventColors.palette.length, 8);
    });

    test('resolve — 저장 색이 없으면 종류별 기본색 사양', () {
      expect(
        EventColors.resolve(color: null, isLeaveEvent: true).code,
        EventColorCode.blue,
      );
      expect(
        EventColors.resolve(color: null, isLeaveEvent: false).code,
        EventColorCode.violet,
      );
      expect(
        EventColors.resolve(
          color: EventColorCode.amber,
          isLeaveEvent: false,
        ).code,
        EventColorCode.amber,
      );
    });
  });
}

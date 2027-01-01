import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/calendar_event/calendar_event_mapper.dart';
import 'package:lawding_flutter/data/calendar_event/calendar_event_response.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';

Map<String, dynamic> _itemJson({Object? color = 'TEAL'}) => {
  'id': 11,
  'title': '여름 휴가',
  'description': '',
  'startDatetime': '2027-01-23T00:00:00',
  'endDatetime': '2027-01-24T23:59:59',
  'usedLeaveMinutes': 480,
  'isAllDay': true,
  'isLeaveEvent': true,
  if (color != null) 'color': color,
};

void main() {
  group('CalendarEventItemResponse.color', () {
    test('8색 코드를 파싱한다', () {
      expect(
        CalendarEventItemResponse.fromJson(_itemJson(color: 'TEAL')).color,
        EventColorCode.teal,
      );
      expect(
        CalendarEventItemResponse.fromJson(_itemJson(color: ' rose ')).color,
        EventColorCode.rose,
      );
    });

    test('color 가 없거나 null 이면 미지정(null)', () {
      expect(
        CalendarEventItemResponse.fromJson(_itemJson(color: null)).color,
        isNull,
      );
      final withoutKey = _itemJson()..remove('color');
      expect(CalendarEventItemResponse.fromJson(withoutKey).color, isNull);
    });

    test('허용하지 않은 값은 미지정(null)으로 정리한다', () {
      expect(
        CalendarEventItemResponse.fromJson(_itemJson(color: 'PINK')).color,
        isNull,
      );
    });

    test('도메인 변환 시 color 를 보존하고, 없으면 종류별 기본색으로 보인다', () {
      final teal = CalendarEventItemResponse.fromJson(
        _itemJson(color: 'TEAL'),
      ).toDomain();
      expect(teal.color, EventColorCode.teal);
      expect(teal.resolvedColor, EventColorCode.teal);

      final noColor = CalendarEventItemResponse.fromJson(
        _itemJson(color: null),
      ).toDomain();
      expect(noColor.color, isNull);
      expect(noColor.resolvedColor, EventColorCode.blue); // 연차 기본색

      final general = CalendarEventItemResponse.fromJson({
        ..._itemJson(color: null),
        'isLeaveEvent': false,
      }).toDomain();
      expect(general.resolvedColor, EventColorCode.violet); // 일반 기본색
    });
  });

  group('CalendarEventRequest.toJson — color', () {
    test('고른 색은 apiValue 로 실린다', () {
      final request = CalendarEventRequest(
        title: '점심 약속',
        startDatetime: DateTime(2027, 1, 5, 12, 0),
        endDatetime: DateTime(2027, 1, 5, 13, 0),
        isAllDay: false,
        isLeaveEvent: false,
        color: EventColorCode.emerald,
      );

      final json = request.toJson();
      expect(json['color'], 'EMERALD');
      expect(json['startDatetime'], '2027-01-05T12:00:00');
    });

    test('고르지 않았으면 color 는 null 로 실린다(서버 기본색)', () {
      final request = CalendarEventRequest(
        title: '일정',
        startDatetime: DateTime(2027, 1, 5, 9, 0),
        endDatetime: DateTime(2027, 1, 5, 10, 0),
        isAllDay: false,
        isLeaveEvent: false,
      );

      expect(request.toJson().containsKey('color'), isTrue);
      expect(request.toJson()['color'], isNull);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/calendar_event/calendar_event_repository_impl.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/calendar_event.dart';
import 'package:lawding_flutter/domain/entities/calendar_event_request.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';

import '../../helpers/mock_dio_helper.dart';

const _path = '/v1/calendar-events';

CalendarEventRequest _makeRequest({EventColorCode? color}) {
  return CalendarEventRequest(
    title: '회의',
    description: '',
    startDatetime: DateTime(2027, 1, 4, 9),
    endDatetime: DateTime(2027, 1, 4, 10),
    isAllDay: false,
    isLeaveEvent: false,
    color: color,
  );
}

void main() {
  group('CalendarEventRepository - createCalendarEventReturning', () {
    late MockDioHelper mockDioHelper;
    late CalendarEventRepositoryImpl repository;

    setUp(() {
      mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      final dioClient = DioClient(
        baseUrl: 'https://api.test.com',
        dio: mockDioHelper.dio,
      );
      repository = CalendarEventRepositoryImpl(dioClient);
    });

    test('POST 응답의 id·title·color 를 그대로 돌려준다', () async {
      mockDioHelper.mockPost(
        path: _path,
        statusCode: 201,
        responseData: {
          'status': 'success',
          'message': 'ok',
          'data': {'id': 55, 'title': '회의', 'color': 'TEAL'},
          'timestamp': '',
        },
      );

      final result = await repository.createCalendarEventReturning(
        request: _makeRequest(color: EventColorCode.teal),
      );

      expect(result, isA<Success<CalendarEventCreated, NetworkError>>());
      final created = (result as Success<CalendarEventCreated, NetworkError>).value;
      expect(created.id, 55);
      expect(created.title, '회의');
      expect(created.color, EventColorCode.teal);
    });

    test('color 가 null 이면 null — 미지정(종류별 기본색)으로 둔다', () async {
      mockDioHelper.mockPost(
        path: _path,
        statusCode: 201,
        responseData: {
          'status': 'success',
          'message': 'ok',
          'data': {'id': 56, 'title': '일정', 'color': null},
          'timestamp': '',
        },
      );

      final result = await repository.createCalendarEventReturning(
        request: _makeRequest(),
      );
      final created = (result as Success<CalendarEventCreated, NetworkError>).value;
      expect(created.id, 56);
      expect(created.color, isNull);
    });

    test('허용하지 않은 색 문자열은 null 로 정리한다', () async {
      mockDioHelper.mockPost(
        path: _path,
        statusCode: 201,
        responseData: {
          'status': 'success',
          'message': 'ok',
          'data': {'id': 57, 'title': '일정', 'color': 'PINK'},
          'timestamp': '',
        },
      );
      final result = await repository.createCalendarEventReturning(
        request: _makeRequest(),
      );
      final created = (result as Success<CalendarEventCreated, NetworkError>).value;
      expect(created.color, isNull);
    });

    test('data 가 비어 있으면(구버전 응답) 실패로 돌려 로컬 패치에 쓸 id 를 지어내지 않는다', () async {
      mockDioHelper.mockPost(
        path: _path,
        statusCode: 201,
        responseData: {'status': 'success', 'message': 'ok', 'data': null},
      );
      final result = await repository.createCalendarEventReturning(
        request: _makeRequest(),
      );
      expect(result, isA<Failure<CalendarEventCreated, NetworkError>>());
    });

    test('서버 오류는 message 를 보존한 ServerError 로 돌려준다', () async {
      mockDioHelper.mockPost(
        path: _path,
        statusCode: 409,
        responseData: {
          'status': 'error',
          'message': '연차일수를 먼저 입력해 주세요.',
          'code': 2108,
        },
      );
      final result = await repository.createCalendarEventReturning(
        request: _makeRequest(),
      );
      expect(result, isA<Failure<CalendarEventCreated, NetworkError>>());
      final error =
          (result as Failure<CalendarEventCreated, NetworkError>).error;
      expect(error, isA<ServerError>());
      expect((error as ServerError).message, contains('연차일수'));
    });
  });
}

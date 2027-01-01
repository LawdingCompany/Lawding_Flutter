import 'package:flutter/foundation.dart';

import '../../domain/core/result.dart';
import '../../domain/entities/calendar_event.dart';
import '../../domain/entities/event_color_code.dart';
import '../../domain/repositories/calendar_event_repository.dart';
import '../network/dio_client.dart';
import '../network/network_error.dart';
import '../../domain/entities/calendar_event_request.dart';
import 'calendar_event_api.dart';
import 'calendar_event_mapper.dart';
import 'calendar_event_response.dart';

class CalendarEventRepositoryImpl implements CalendarEventRepository {
  final DioClient _client;

  CalendarEventRepositoryImpl(this._client);

  @override
  Future<Result<List<CalendarEventEntity>, NetworkError>> getCalendarEvents({
    required int year,
    required int month,
  }) async {
    try {
      final response = await _client.request(
        CalendarEventApi.getCalendarEvents(year: year, month: month),
      );
      final apiResponse = CalendarEventListApiResponse.fromJson(
        response.data as Map<String, dynamic>,
      );
      return Success(apiResponse.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<CalendarEventEntity, NetworkError>> getCalendarEvent({
    required int id,
  }) async {
    try {
      final response = await _client.request(
        CalendarEventApi.getCalendarEvent(id: id),
      );
      final apiResponse = CalendarEventSingleApiResponse.fromJson(
        response.data as Map<String, dynamic>,
      );
      if (apiResponse.data == null) {
        return const Failure(ServerError(message: '잘못된 응답 형식입니다.'));
      }
      return Success(apiResponse.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> createCalendarEvent({
    required CalendarEventRequest request,
  }) async {
    try {
      await _client.request(
        CalendarEventApi.createCalendarEvent(request: request),
      );
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<CalendarEventCreated, NetworkError>>
  createCalendarEventReturning({
    required CalendarEventRequest request,
  }) async {
    try {
      final response = await _client.request(
        CalendarEventApi.createCalendarEvent(request: request),
      );
      final body = response.data;
      final data = body is Map<String, dynamic> ? body['data'] : null;
      if (data is! Map<String, dynamic>) {
        return const Failure(
          ServerError(message: '일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
      }
      final id = int.tryParse(data['id']?.toString() ?? '');
      if (id == null) {
        // 구버전처럼 data 없이 성공만 오는 응답은 로컬 패치에 쓸 id 를 알 수 없다
        return const Failure(
          ServerError(message: '일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
      }
      return Success(
        CalendarEventCreated(
          id: id,
          title: (data['title'] ?? request.title) as String? ?? request.title,
          color: EventColorCode.fromApi(data['color']),
        ),
      );
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      if (kDebugMode) debugPrint('[CalendarEvent] create returning parse error: $e');
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> updateCalendarEvent({
    required int id,
    required CalendarEventRequest request,
  }) async {
    try {
      await _client.request(
        CalendarEventApi.updateCalendarEvent(id: id, request: request),
      );
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> deleteCalendarEvent({
    required int id,
  }) async {
    try {
      await _client.request(CalendarEventApi.deleteCalendarEvent(id: id));
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }
}

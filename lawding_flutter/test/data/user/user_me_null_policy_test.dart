import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/network/api_request.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/http_methods.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/data/user/user_me_response.dart';
import 'package:lawding_flutter/data/user/user_repository_impl.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';
import 'package:lawding_flutter/domain/entities/user_me.dart';

import '../../helpers/mock_dio_helper.dart';

Map<String, dynamic> _envelope(Map<String, dynamic> data) => {
  'status': 'success',
  'message': 'success',
  'data': data,
  'timestamp': '2027-01-01T12:00:00+09:00',
};

Map<String, dynamic> _user({bool onboardingCompleted = false}) => {
  'id': 7,
  'username': '신규유저',
  'email': 'new@test.com',
  'provider': 'kakao',
  'nickname': '신규',
  'onboardingCompleted': onboardingCompleted,
  'deleted': false,
};

Map<String, dynamic> _policy() => {
  'userId': 7,
  'acceptedAt': '2026-07-05T15:35:56',
  'leaveAccrualBasis': 2,
  'hireDate': '2024-05-08',
  'fiscalYearBaseMonth': 1,
  'companySize': 30,
  'workPattern': {
    'MONDAY': {'start': '09:00:00', 'end': '18:00:00'},
  },
  'breakTimePattern': {
    'MONDAY': {'start': '12:00:00', 'end': '13:00:00'},
  },
  'leaveUsageType': 'HALF_DAY',
  'useFiscalYearMonthlyExpiry': true,
};

void main() {
  group('UserMeResponse — leavePolicy/leaveBalance null 허용', () {
    test('신규 가입(정책 없음) 응답이 예외 없이 파싱되고 needsOnboarding=true', () {
      final dto = UserMeResponse.fromJson(
        _envelope({
              'user': _user(onboardingCompleted: false),
              'leavePolicy': null,
              'leaveBalance': null,
              'leaveSetupRequired': false,
            })['data']
            as Map<String, dynamic>,
      );

      final me = dto.toDomain();
      expect(me.user.id, 7);
      expect(me.leavePolicy, isNull);
      expect(me.leaveBalance, isNull);
      expect(me.leaveSetupRequired, isFalse);
      expect(me.needsOnboarding, isTrue);
    });

    test('onboardingCompleted=true 여도 정책이 없으면 온보딩이 필요하다', () {
      final me = UserMeResponse.fromJson({
        'user': _user(onboardingCompleted: true),
        'leavePolicy': null,
        'leaveBalance': null,
      }).toDomain();

      expect(me.needsOnboarding, isTrue);
    });

    test('정책이 있어도 온보딩 미완료면 온보딩이 필요하다', () {
      final me = UserMeResponse.fromJson({
        'user': _user(onboardingCompleted: false),
        'leavePolicy': _policy(),
        'leaveBalance': null,
      }).toDomain();

      expect(me.leavePolicy, isNotNull);
      expect(me.needsOnboarding, isTrue);
    });

    test('온보딩 완료 + 정책 있음 → 캘린더 홈(needsOnboarding=false)', () {
      final me = UserMeResponse.fromJson({
        'user': _user(onboardingCompleted: true),
        'leavePolicy': _policy(),
        'leaveBalance': {
          'usedLeaveMinutes': 480,
          'remainingLeaveMinutes': 6240,
          'totalLeaveMinutes': 6720,
          'avgDailyWorkHours': 8.0,
        },
      }).toDomain();

      expect(me.needsOnboarding, isFalse);
      expect(me.leavePolicy!.leaveUsageType, LeaveUsageType.halfDay);
      expect(me.leavePolicy!.useFiscalYearMonthlyExpiry, isTrue);
      expect(me.leaveBalance!.remainingLeaveMinutes, 6240);
    });

    test('leaveSetupRequired=true 가 도메인까지 전달된다', () {
      final me = UserMeResponse.fromJson({
        'user': _user(onboardingCompleted: true),
        'leavePolicy': _policy(),
        'leaveBalance': {
          'usedLeaveMinutes': 0,
          'remainingLeaveMinutes': 0,
          'totalLeaveMinutes': 0,
          'avgDailyWorkHours': 8.0,
          'leaveSetupRequired': true,
        },
        'leaveSetupRequired': true,
      }).toDomain();

      expect(me.leaveSetupRequired, isTrue);
      expect(me.leaveBalance!.leaveSetupRequired, isTrue);
      expect(me.needsOnboarding, isFalse);
    });

    test('user 필드가 없으면 기존처럼 FormatException', () {
      expect(
        () => UserMeResponse.fromJson({'user': null}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('UserRepository.getMe — 쿼리·헤더', () {
    late MockDioHelper mockDioHelper;
    late DioClient dioClient;
    late UserRepositoryImpl repository;
    late List<RequestOptions> captured;

    setUp(() {
      mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      captured = [];
      mockDioHelper.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured.add(options);
            handler.next(options);
          },
        ),
      );
      dioClient = DioClient(
        baseUrl: 'https://api.test.com',
        dio: mockDioHelper.dio,
      );
      repository = UserRepositoryImpl(dioClient);
    });

    test('신규 가입 응답(leavePolicy:null)도 Success 로 돌려준다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/me',
        responseData: _envelope({
          'user': _user(),
          'leavePolicy': null,
          'leaveBalance': null,
        }),
      );

      final result = await repository.getMe();

      expect(result, isA<Success<UserMe, NetworkError>>());
      result.fold(
        onSuccess: (me) {
          expect(me.leavePolicy, isNull);
          expect(me.leaveBalance, isNull);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });

    test('기본 조회는 excludePendingAnnual=true 를 붙이고 X-Test 헤더를 보내지 않는다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/me',
        responseData: _envelope({
          'user': _user(),
          'leavePolicy': null,
          'leaveBalance': null,
        }),
      );

      await repository.getMe();

      expect(
        captured.single.queryParameters,
        containsPair('excludePendingAnnual', 'true'),
      );
      expect(captured.single.headers.containsKey('X-Test'), isFalse);
      expect(captured.single.headers.containsKey('X-Test-Key'), isFalse);
      expect(captured.single.headers['X-Platform'], isNotNull);
    });

    test('excludePendingAnnual=false 면 쿼리를 붙이지 않는다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/me',
        responseData: _envelope({
          'user': _user(),
          'leavePolicy': null,
          'leaveBalance': null,
        }),
      );

      await repository.getMe(excludePendingAnnual: false);

      expect(captured.single.queryParameters, isEmpty);
    });
  });

  group('ServerError — 서버 code·traceId 보존', () {
    test('403 응답의 code(2005)·traceId 가 ServerError 에 담긴다', () async {
      final mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      mockDioHelper.dioAdapter.onGet(
        '/v1/test',
        (server) => server.reply(403, {
          'status': 'error',
          'message': '소셜 재인증이 필요해요.',
          'code': 2005,
          'traceId': 'abc12345',
        }),
      );
      final dioClient = DioClient(
        baseUrl: 'https://api.test.com',
        dio: mockDioHelper.dio,
      );

      try {
        await dioClient.request(
          const ApiRequest(method: HttpMethod.get, path: '/v1/test'),
        );
        fail('ServerError 가 던져져야 한다');
      } on ServerError catch (e) {
        expect(e.statusCode, 403);
        expect(e.code, 2005);
        expect(e.traceId, 'abc12345');
        expect(e.message, '소셜 재인증이 필요해요.');
      }
    });
  });
}

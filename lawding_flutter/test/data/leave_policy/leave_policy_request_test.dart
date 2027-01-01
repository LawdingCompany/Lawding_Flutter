import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/leave_policy/leave_policy_repository_impl.dart';
import 'package:lawding_flutter/data/network/api_headers.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_usage_type.dart';

import '../../helpers/mock_dio_helper.dart';

LeavePolicyRequest _baseRequest({
  double? totalLeave = 15,
  double? usedLeave = 2,
  String? acceptedAt,
  List<InitialAccrualRequest>? initialAccruals,
}) {
  return LeavePolicyRequest(
    nickname: '재윤',
    acceptedTerms: true,
    leaveAccrualBasis: 2,
    fiscalYearBaseMonth: 1,
    hireDate: '2024-05-08',
    workPattern: const {
      'MONDAY': WorkTimeSlot(start: '09:00:00', end: '18:00:00'),
    },
    breakTimePattern: const {
      'MONDAY': WorkTimeSlot(start: '12:00:00', end: '13:00:00'),
    },
    companySize: 30,
    totalLeave: totalLeave,
    usedLeave: usedLeave,
    leaveUsageType: LeaveUsageType.halfDay,
    acceptedAt: acceptedAt,
    initialAccruals: initialAccruals,
  );
}

void main() {
  group('LeavePolicyRequest.toJson', () {
    test('기존 1칸 저장은 그대로 — acceptedAt·initialAccruals 키가 없다', () {
      final json = _baseRequest().toJson();
      expect(json['totalLeave'], 15);
      expect(json['usedLeave'], 2);
      expect(json['fiscalYearBaseMonth'], 1);
      expect(json.containsKey('acceptedAt'), isFalse);
      expect(json.containsKey('initialAccruals'), isFalse);
    });

    test(
      '온보딩 2칸 저장 — totalLeave·usedLeave 는 null, initialAccruals(월차·연차)가 실린다',
      () {
        final json = _baseRequest(
          totalLeave: null,
          usedLeave: null,
          acceptedAt: '2027-01-01T11:30:00',
          initialAccruals: const [
            InitialAccrualRequest(
              leaveType: LeaveType.monthly,
              totalLeave: 6,
              usedLeave: 2,
            ),
            InitialAccrualRequest(
              leaveType: LeaveType.annual,
              totalLeave: 7.78,
              usedLeave: 0,
            ),
          ],
        ).toJson();

        expect(json['totalLeave'], isNull);
        expect(json['usedLeave'], isNull);
        expect(json['acceptedAt'], '2027-01-01T11:30:00');
        expect(json['initialAccruals'], [
          {'leaveType': 'MONTHLY', 'totalLeave': 6.0, 'usedLeave': 2.0},
          {'leaveType': 'ANNUAL', 'totalLeave': 7.78, 'usedLeave': 0.0},
        ]);
      },
    );
  });

  group('LeavePolicyRepositoryImpl — 헤더', () {
    late MockDioHelper mockDioHelper;
    late LeavePolicyRepositoryImpl repository;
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
      repository = LeavePolicyRepositoryImpl(
        DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
      );
    });

    const policyResponse = {
      'status': 'success',
      'message': 'success',
      'data': {
        'userId': 1,
        'acceptedAt': '2026-01-01T00:00:00',
        'leaveAccrualBasis': 1,
        'hireDate': '2024-05-08',
        'companySize': 30,
        'workPattern': <String, dynamic>{},
        'breakTimePattern': <String, dynamic>{},
      },
      'timestamp': '2027-01-01T00:00:00',
    };

    test(
      'PUT 정책 수정 — X-Policy-Reset-Flow: true 옵트인 헤더와 X-Reauth-Token 을 싣는다',
      () async {
        mockDioHelper.mockPut(
          path: '/v1/users/leave-policy',
          responseData: policyResponse,
        );

        final result = await repository.update(
          _baseRequest(),
          reauthToken: 'reauth.jwt.token',
        );

        expect(result, isA<Success<void, NetworkError>>());
        final headers = captured.single.headers;
        expect(ApiHeaders.policyResetFlowOptIn, isTrue);
        expect(headers[ApiHeaders.policyResetFlow], 'true');
        expect(headers[ApiHeaders.reauthToken], 'reauth.jwt.token');
      },
    );

    test('PUT — 재인증 토큰이 없으면 X-Reauth-Token 을 보내지 않는다', () async {
      mockDioHelper.mockPut(
        path: '/v1/users/leave-policy',
        responseData: policyResponse,
      );

      await repository.update(_baseRequest());

      expect(
        captured.single.headers.containsKey(ApiHeaders.reauthToken),
        isFalse,
      );
      expect(captured.single.headers[ApiHeaders.policyResetFlow], 'true');
    });

    test('POST 온보딩 저장에는 X-Policy-Reset-Flow 를 붙이지 않는다', () async {
      mockDioHelper.mockPost(
        path: '/v1/users/leave-policy',
        responseData: policyResponse,
      );

      await repository.submit(_baseRequest());

      expect(
        captured.single.headers.containsKey(ApiHeaders.policyResetFlow),
        isFalse,
      );
    });

    test('PATCH monthly-expiry — 본문 useFiscalYearExpiry 와 경로', () async {
      mockDioHelper.mockPatch(
        path: '/v1/users/leave-policy/monthly-expiry',
        responseData: policyResponse,
        requestData: {'useFiscalYearExpiry': true},
      );

      final result = await repository.updateMonthlyExpiry(
        useFiscalYearExpiry: true,
      );

      expect(result, isA<Success<void, NetworkError>>());
      expect(captured.single.method, 'PATCH');
      expect(captured.single.path, '/v1/users/leave-policy/monthly-expiry');
      expect(captured.single.data, {'useFiscalYearExpiry': true});
    });

    test('PATCH monthly-expiry false 도 그대로 보낸다', () async {
      mockDioHelper.mockPatch(
        path: '/v1/users/leave-policy/monthly-expiry',
        responseData: policyResponse,
        requestData: {'useFiscalYearExpiry': false},
      );

      await repository.updateMonthlyExpiry(useFiscalYearExpiry: false);

      expect(captured.single.data, {'useFiscalYearExpiry': false});
    });
  });
}

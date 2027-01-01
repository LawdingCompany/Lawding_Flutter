import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/calendar/leave_accrual_repository_impl.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_balance_reset_request.dart';
import 'package:lawding_flutter/domain/entities/leave_policy_request.dart';
import 'package:lawding_flutter/domain/entities/leave_yearly_balance.dart';

import '../../helpers/mock_dio_helper.dart';

Map<String, dynamic> _envelope(Object data) => {
  'status': 'success',
  'message': 'success',
  'data': data,
  'timestamp': '2027-01-01T12:00:00+09:00',
};

Map<String, dynamic> _accrualItemJson({
  int accrualId = 100,
  String leaveType = 'MONTHLY',
  String grantType = 'INITIAL',
}) {
  return {
    'accrualId': accrualId,
    'leaveType': leaveType,
    'grantType': grantType,
    'sourceKey': 'INIT-100',
    'startDate': '2026-05-08',
    'endDate': '2027-05-07',
    'effectiveEndDate': '2027-05-07',
    'fiscalYearEndDate': null,
    'serviceYears': 1,
    'totalLeaveMinutes': 2880,
    'usedLeaveMinutes': 480,
    'deductedLeaveMinutes': 240,
    'remainingLeaveMinutes': 2160,
  };
}

Map<String, dynamic> _balanceJson({
  int? id = 5,
  bool leaveSetupRequired = false,
}) => {
  'id': id,
  'userId': 1,
  'startDate': '2027-01-01',
  'endDate': '2027-12-31',
  'weeklyWorkingDays': 5,
  'avgDailyWorkHours': 8.0,
  'totalLeaveMinutes': 7200,
  'usedLeaveMinutes': 480,
  'remainingLeaveMinutes': 6720,
  'isFinalized': false,
  'leaveSetupRequired': leaveSetupRequired,
};

void main() {
  late MockDioHelper mockDioHelper;
  late LeaveAccrualRepositoryImpl repository;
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
    repository = LeaveAccrualRepositoryImpl(
      DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
    );
  });

  group('GET /v1/users/leave-yearly-balance/accruals', () {
    test('excludePendingAnnual=true 로 조회하고 발생분 목록을 파싱한다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/leave-yearly-balance/accruals',
        responseData: _envelope({
          'totalLeaveMinutes': 5760,
          'usedLeaveMinutes': 480,
          'remainingLeaveMinutes': 5280,
          'deductedLeaveMinutes': 240,
          'avgDailyWorkHours': 8.0,
          'periodStartDate': '2026-05-08',
          'periodEndDate': '2027-05-07',
          'accruals': [
            _accrualItemJson(),
            _accrualItemJson(
              accrualId: 101,
              leaveType: 'ANNUAL',
              grantType: 'BATCH',
            ),
          ],
          'useFiscalYearMonthlyExpiry': true,
          'leaveSetupRequired': false,
        }),
      );

      final result = await repository.fetchAccruals();

      expect(result, isA<Success<LeaveAccrualList, NetworkError>>());
      expect(
        captured.single.queryParameters,
        containsPair('excludePendingAnnual', 'true'),
      );
      result.fold(
        onSuccess: (list) {
          expect(list.accruals.length, 2);
          final first = list.accruals.first;
          expect(first.accrualId, 100);
          expect(first.leaveType, LeaveType.monthly);
          expect(first.grantType, LeaveGrantType.initial);
          expect(first.deductedLeaveMinutes, 240);
          expect(first.appliedEndDate, '2027-05-07');
          expect(list.accruals[1].leaveType, LeaveType.annual);
          expect(list.accruals[1].grantType, LeaveGrantType.batch);
          expect(list.useFiscalYearMonthlyExpiry, isTrue);
          expect(list.leaveSetupRequired, isFalse);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });

    test('연차일수 미입력 상태(발생분 0건, leaveSetupRequired=true)를 파싱한다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/leave-yearly-balance/accruals',
        responseData: _envelope({
          'totalLeaveMinutes': 0,
          'usedLeaveMinutes': 0,
          'remainingLeaveMinutes': 0,
          'deductedLeaveMinutes': 0,
          'avgDailyWorkHours': 8.0,
          'periodStartDate': '2027-01-01',
          'periodEndDate': '2027-12-31',
          'accruals': <dynamic>[],
          'leaveSetupRequired': true,
        }),
      );

      final result = await repository.fetchAccruals();

      result.fold(
        onSuccess: (list) {
          expect(list.accruals, isEmpty);
          expect(list.leaveSetupRequired, isTrue);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });
  });

  group('GET /v1/users/leave-yearly-balance/latest', () {
    test('id 가 null 이고 leaveSetupRequired 인 응답을 파싱한다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/leave-yearly-balance/latest',
        responseData: _envelope(
          _balanceJson(id: null, leaveSetupRequired: true),
        ),
      );

      final result = await repository.fetchLatestBalance();

      expect(
        captured.single.queryParameters,
        containsPair('excludePendingAnnual', 'true'),
      );
      result.fold(
        onSuccess: (balance) {
          expect(balance.leaveSetupRequired, isTrue);
          expect(balance.remainingLeaveMinutes, 6720);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });
  });

  group('GET /v1/users/leave-yearly-balance/pending-accruals', () {
    test('미확인 배치 연차 목록을 파싱한다', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/leave-yearly-balance/pending-accruals',
        responseData: _envelope({
          'avgDailyWorkHours': 8.0,
          'pendingCount': 1,
          'pendingAccruals': [
            {
              'accrualId': 300,
              'startDate': '2027-01-01',
              'endDate': '2027-12-31',
              'serviceYears': 2,
              'calculatedDays': 15.0,
              'calculatedMinutes': 7200,
              'deductedLeaveMinutes': 480,
              'avgDailyWorkHours': 8.0,
            },
          ],
        }),
      );

      final result = await repository.fetchPendingAccruals();

      expect(result, isA<Success<PendingAccrualList, NetworkError>>());
      result.fold(
        onSuccess: (list) {
          expect(list.pendingCount, 1);
          expect(list.avgDailyWorkHours, 8.0);
          expect(list.pendingAccruals.single.accrualId, 300);
          expect(list.pendingAccruals.single.calculatedDays, 15.0);
          expect(list.pendingAccruals.single.deductedLeaveMinutes, 480);
          expect(list.pendingAccruals.single.serviceYears, 2);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });

    test('미확인 연차가 없으면 빈 목록', () async {
      mockDioHelper.mockGet(
        path: '/v1/users/leave-yearly-balance/pending-accruals',
        responseData: _envelope({
          'avgDailyWorkHours': null,
          'pendingCount': 0,
          'pendingAccruals': <dynamic>[],
        }),
      );

      final result = await repository.fetchPendingAccruals();

      result.fold(
        onSuccess: (list) {
          expect(list.isEmpty, isTrue);
          expect(list.pendingCount, 0);
          expect(list.avgDailyWorkHours, isNull);
        },
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });
  });

  group('PUT …/accruals/{id}/confirm', () {
    test('실제 받은 일수(actualDays)를 보내고 갱신된 잔여를 돌려준다', () async {
      mockDioHelper.mockPut(
        path: '/v1/users/leave-yearly-balance/accruals/300/confirm',
        responseData: _envelope(_balanceJson()),
        requestData: {'actualDays': 15.0},
      );

      final result = await repository.confirmPendingAccrual(
        accrualId: 300,
        actualDays: 15.0,
      );

      expect(result, isA<Success<LeaveYearlyBalance, NetworkError>>());
      expect(captured.single.method, 'PUT');
      expect(captured.single.data, {'actualDays': 15.0});
      result.fold(
        onSuccess: (balance) => expect(balance.remainingLeaveMinutes, 6720),
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });
  });

  group('PUT /v1/users/leave-yearly-balance/reset — 3가지 저장 body', () {
    test('발생분별: accruals 배열', () async {
      mockDioHelper.mockPut(
        path: '/v1/users/leave-yearly-balance/reset',
        responseData: _envelope(_balanceJson()),
        requestData: {
          'accruals': [
            {'accrualId': 100, 'totalLeave': 6.0, 'usedLeave': 2.0},
          ],
        },
      );

      await repository.resetBalance(
        const LeaveBalanceResetRequest.byAccruals([
          AccrualResetItem(accrualId: 100, totalLeave: 6, usedLeave: 2),
        ]),
      );

      expect(captured.single.data, {
        'accruals': [
          {'accrualId': 100, 'totalLeave': 6.0, 'usedLeave': 2.0},
        ],
      });
    });

    test('미입력 1칸: totalLeave·usedLeave', () async {
      mockDioHelper.mockPut(
        path: '/v1/users/leave-yearly-balance/reset',
        responseData: _envelope(_balanceJson()),
        requestData: {'totalLeave': 15.0, 'usedLeave': 2.0},
      );

      await repository.resetBalance(
        const LeaveBalanceResetRequest.total(totalLeave: 15, usedLeave: 2),
      );

      expect(captured.single.data, {'totalLeave': 15.0, 'usedLeave': 2.0});
    });

    test('미입력 2칸(월차·연차): initialAccruals 배열', () async {
      mockDioHelper.mockPut(
        path: '/v1/users/leave-yearly-balance/reset',
        responseData: _envelope(_balanceJson()),
        requestData: {
          'initialAccruals': [
            {'leaveType': 'MONTHLY', 'totalLeave': 6.0, 'usedLeave': 2.0},
            {'leaveType': 'ANNUAL', 'totalLeave': 7.78, 'usedLeave': 0.0},
          ],
        },
      );

      await repository.resetBalance(
        LeaveBalanceResetRequest.splitInitial(
          monthlyTotal: 6,
          monthlyUsed: 2,
          annualTotal: 7.78,
          annualUsed: 0,
        ),
      );

      expect(captured.single.data, {
        'initialAccruals': [
          {'leaveType': 'MONTHLY', 'totalLeave': 6.0, 'usedLeave': 2.0},
          {'leaveType': 'ANNUAL', 'totalLeave': 7.78, 'usedLeave': 0.0},
        ],
      });
    });

    test('LeaveBalanceResetRequest.toJson — 채우지 않은 키는 넣지 않는다', () {
      expect(const LeaveBalanceResetRequest.total(totalLeave: 1).toJson(), {
        'totalLeave': 1.0,
      });
    });

    test('InitialAccrualRequest 는 LeaveType enum 을 MONTHLY/ANNUAL 코드로 바꾼다', () {
      const item = InitialAccrualRequest(
        leaveType: LeaveType.monthly,
        totalLeave: 6,
        usedLeave: 1,
      );
      expect(item.toJson(), {
        'leaveType': 'MONTHLY',
        'totalLeave': 6.0,
        'usedLeave': 1.0,
      });
    });
  });
}

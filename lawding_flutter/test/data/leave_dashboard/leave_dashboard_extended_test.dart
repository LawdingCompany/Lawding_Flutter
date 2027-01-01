import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/leave_dashboard/leave_dashboard_repository_impl.dart';
import 'package:lawding_flutter/data/leave_dashboard/leave_dashboard_response.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';
import 'package:lawding_flutter/data/network/network_error.dart';
import 'package:lawding_flutter/domain/core/result.dart';
import 'package:lawding_flutter/domain/entities/event_color_code.dart';
import 'package:lawding_flutter/domain/entities/leave_accrual.dart';
import 'package:lawding_flutter/domain/entities/leave_dashboard.dart';

import '../../helpers/mock_dio_helper.dart';

Map<String, dynamic> _envelope(Object data) => {
  'status': 'success',
  'message': 'success',
  'data': data,
  'timestamp': '2027-01-01T12:00:00+09:00',
};

void main() {
  group('LeaveDashboardResponse — 확장 필드', () {
    test('leaveGroups·accruals·color·만료일·플래그를 모두 파싱한다', () {
      final dto = LeaveDashboardResponse.fromJson({
        'remainingLeaveMinutes': 5760,
        'avgDailyWorkHours': 8.0,
        'totalLeaveMinutes': 7200,
        'leaveAccrualBasis': 2,
        'fiscalYearBaseMonth': 1,
        'nextLeaveAccrualDate': '2028-01-01',
        'expiringLeaveMinutes': 1440,
        'expiringLeaveDate': '2027-05-07',
        'leavePeriodStartDate': '2027-01-01',
        'leavePeriodEndDate': '2027-12-31',
        'useFiscalYearMonthlyExpiry': true,
        'leaveSetupRequired': false,
        'recentLeaveUsages': [
          {
            'startDatetime': '2026-12-30T09:00:00',
            'endDatetime': '2026-12-30T18:00:00',
            'usedLeaveMinutes': 480,
            'color': 'ROSE',
          },
          {
            'startDatetime': '2026-12-24T09:00:00',
            'endDatetime': '2026-12-24T18:00:00',
            'usedLeaveMinutes': 240,
            'color': null,
          },
        ],
        'leaveGroups': [
          {
            'leaveType': 'MONTHLY',
            'periodStartDate': '2026-05-08',
            'periodEndDate': '2027-05-07',
            'totalLeaveMinutes': 2880,
            'usedLeaveMinutes': 480,
            'remainingLeaveMinutes': 2400,
            'expiringLeaveMinutes': 0,
            'expiringDate': '2027-05-07',
            'nextAccrualDate': null,
            'accruals': [
              {
                'accrualId': 100,
                'leaveType': 'MONTHLY',
                'grantType': 'INITIAL',
                'sourceKey': 'INIT-100',
                'startDate': '2026-05-08',
                'endDate': '2027-05-07',
                'effectiveEndDate': '2027-05-07',
                'fiscalYearEndDate': '2027-12-31',
                'serviceYears': 1,
                'totalLeaveMinutes': 2880,
                'usedLeaveMinutes': 480,
                'deductedLeaveMinutes': 480,
                'remainingLeaveMinutes': 2400,
              },
            ],
          },
          {
            'leaveType': 'ANNUAL',
            'periodStartDate': '2027-01-01',
            'periodEndDate': '2027-12-31',
            'totalLeaveMinutes': 4320,
            'usedLeaveMinutes': 0,
            'remainingLeaveMinutes': 4320,
            'expiringLeaveMinutes': 1440,
            'expiringDate': '2027-12-31',
            'nextAccrualDate': '2028-01-01',
            'accruals': <dynamic>[],
          },
        ],
      }).toDomain();

      expect(dto.leaveAccrualBasis, 2);
      expect(dto.fiscalYearBaseMonth, 1);
      expect(dto.expiringLeaveDate, '2027-05-07');
      expect(dto.useFiscalYearMonthlyExpiry, isTrue);
      expect(dto.leaveSetupRequired, isFalse);

      expect(dto.recentLeaveUsages.length, 2);
      expect(dto.recentLeaveUsages.first.color, EventColorCode.rose);
      expect(dto.recentLeaveUsages.last.color, isNull);

      expect(dto.leaveGroups.length, 2);
      final monthly = dto.leaveGroups.first;
      expect(monthly.leaveType, LeaveType.monthly);
      expect(monthly.hasAccruals, isTrue);
      expect(monthly.expiringDate, '2027-05-07');
      expect(monthly.nextAccrualDate, isNull);
      final accrual = monthly.accruals.single;
      expect(accrual.accrualId, 100);
      expect(accrual.grantType, LeaveGrantType.initial);
      expect(accrual.deductedLeaveMinutes, 480);
      expect(accrual.fiscalYearEndDate, '2027-12-31');

      final annual = dto.leaveGroups.last;
      expect(annual.leaveType, LeaveType.annual);
      expect(annual.hasAccruals, isFalse);
      expect(annual.nextAccrualDate, '2028-01-01');
    });

    test('예전 서버 응답(확장 필드 없음)도 기본값으로 파싱된다', () {
      final dto = LeaveDashboardResponse.fromJson({
        'remainingLeaveMinutes': 4800,
        'avgDailyWorkHours': 8.0,
        'totalLeaveMinutes': 7200,
        'nextLeaveAccrualDate': '2028-01-01',
        'expiringLeaveMinutes': 0,
        'leavePeriodStartDate': '2027-01-01',
        'leavePeriodEndDate': '2027-12-31',
        'recentLeaveUsages': [
          {
            'startDatetime': '2026-12-30T09:00:00',
            'endDatetime': '2026-12-30T18:00:00',
            'usedLeaveMinutes': 480,
          },
        ],
      }).toDomain();

      expect(dto.leaveAccrualBasis, 1);
      expect(dto.fiscalYearBaseMonth, isNull);
      expect(dto.expiringLeaveDate, isNull);
      expect(dto.leaveGroups, isEmpty);
      expect(dto.useFiscalYearMonthlyExpiry, isFalse);
      expect(dto.leaveSetupRequired, isFalse);
      expect(dto.recentLeaveUsages.single.color, isNull);
    });

    test('연차일수 미입력 상태 — 합계 0, leaveSetupRequired=true', () {
      final dto = LeaveDashboardResponse.fromJson({
        'remainingLeaveMinutes': 0,
        'avgDailyWorkHours': 8.0,
        'totalLeaveMinutes': 0,
        'nextLeaveAccrualDate': null,
        'expiringLeaveMinutes': 0,
        'leavePeriodStartDate': '2027-01-01',
        'leavePeriodEndDate': '2027-12-31',
        'recentLeaveUsages': <dynamic>[],
        'leaveGroups': <dynamic>[],
        'leaveSetupRequired': true,
      }).toDomain();

      expect(dto.leaveSetupRequired, isTrue);
      expect(dto.nextLeaveAccrualDate, '');
      expect(dto.totalLeaveMinutes, 0);
    });
  });

  group('LeaveDashboardRepositoryImpl — 제외 파라미터·확장 응답', () {
    test('excludePendingAnnual=true 로 조회하고 확장 응답을 돌려준다', () async {
      final mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      final captured = <RequestOptions>[];
      mockDioHelper.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured.add(options);
            handler.next(options);
          },
        ),
      );
      final repository = LeaveDashboardRepositoryImpl(
        DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
      );
      mockDioHelper.mockGet(
        path: '/v1/dashboard/leave',
        responseData: _envelope({
          'remainingLeaveMinutes': 0,
          'avgDailyWorkHours': 8.0,
          'totalLeaveMinutes': 0,
          'nextLeaveAccrualDate': '',
          'expiringLeaveMinutes': 0,
          'leavePeriodStartDate': '2027-01-01',
          'leavePeriodEndDate': '2027-12-31',
          'recentLeaveUsages': <dynamic>[],
          'leaveSetupRequired': true,
        }),
      );

      final result = await repository.get();

      expect(result, isA<Success<LeaveDashboard, NetworkError>>());
      expect(
        captured.single.queryParameters,
        containsPair('excludePendingAnnual', 'true'),
      );
      result.fold(
        onSuccess: (d) => expect(d.leaveSetupRequired, isTrue),
        onFailure: (e) => fail('실패하면 안 됨: $e'),
      );
    });

    test('excludePendingAnnual=false 면 쿼리를 붙이지 않는다', () async {
      final mockDioHelper = MockDioHelper(baseUrl: 'https://api.test.com');
      final captured = <RequestOptions>[];
      mockDioHelper.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured.add(options);
            handler.next(options);
          },
        ),
      );
      final repository = LeaveDashboardRepositoryImpl(
        DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
      );
      mockDioHelper.mockGet(
        path: '/v1/dashboard/leave',
        responseData: _envelope({
          'remainingLeaveMinutes': 0,
          'avgDailyWorkHours': 8.0,
          'totalLeaveMinutes': 0,
          'nextLeaveAccrualDate': '',
          'expiringLeaveMinutes': 0,
          'leavePeriodStartDate': '2027-01-01',
          'leavePeriodEndDate': '2027-12-31',
          'recentLeaveUsages': <dynamic>[],
        }),
      );

      await repository.get(excludePendingAnnual: false);

      expect(captured.single.queryParameters, isEmpty);
    });
  });
}

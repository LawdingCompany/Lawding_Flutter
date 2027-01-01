import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/data/annual_leave_calculator/calculator_params.dart';
import 'package:lawding_flutter/data/annual_leave_calculator/calculator_repository.dart';
import 'package:lawding_flutter/data/network/api_headers.dart';
import 'package:lawding_flutter/data/network/dio_client.dart';

import '../../helpers/mock_dio_helper.dart';

Map<String, dynamic> _calculationResponse() => {
  'calculationId': 'calc-1',
  'calculationType': 'STANDARD',
  'fiscalYear': null,
  'hireDate': '2024-01-01',
  'referenceDate': '2027-01-01',
  'leaveType': 'ANNUAL',
  'calculationDetail': {
    'accrualPeriod': {'startDate': '2026-01-01', 'endDate': '2026-12-31'},
    'availablePeriod': {'startDate': '2027-01-01', 'endDate': '2027-12-31'},
    'attendanceRate': {'numerator': 365, 'denominator': 365, 'rate': 1.0},
    'prescribedWorkingRatio': null,
    'serviceYears': 3,
    'totalLeaveDays': 16.0,
    'baseAnnualLeave': 15,
    'additionalLeave': 1,
    'records': null,
    'monthlyDetail': null,
    'proratedDetail': null,
  },
  'explanations': <String>[],
};

void main() {
  late MockDioHelper mockDioHelper;
  late CalculatorRepository repository;
  late List<RequestOptions> captured;

  const params = CalculatorCalculateParams(
    calculationType: 1,
    hireDate: '2024-01-01',
    referenceDate: '2027-01-01',
    nonWorkingPeriods: <NonWorkingPeriodDto>[],
    companyHolidays: <String>[],
  );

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
    repository = CalculatorRepository(
      DioClient(baseUrl: 'https://api.test.com', dio: mockDioHelper.dio),
    );
    mockDioHelper.mockPost(
      path: '/annual-leaves/calculate',
      responseData: _calculationResponse(),
    );
  });

  test('기본 계산(수동 버튼)은 X-Skip-Calculation-Log 를 보내지 않는다', () async {
    await repository.calculate(params);

    expect(
      captured.single.headers.containsKey(ApiHeaders.skipCalculationLog),
      isFalse,
    );
    expect(captured.single.headers.containsKey('X-Test'), isFalse);
  });

  test('skipLog=true(자동 조회)는 X-Skip-Calculation-Log: true 를 보낸다', () async {
    await repository.calculate(params, skipLog: true);

    expect(captured.single.headers[ApiHeaders.skipCalculationLog], 'true');
    // 조용한 호출에도 계산 요청 경로·본문 계약은 그대로다
    expect(captured.single.path, '/annual-leaves/calculate');
    expect(captured.single.data['calculationType'], 1);
  });
}

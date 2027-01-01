import '../../domain/entities/leave_accrual.dart';

/// 연차일수 재설정 화면의 발생분 1건 응답 DTO
class LeaveAccrualItemResponse {
  final int accrualId;
  final LeaveType leaveType;
  final LeaveGrantType? grantType;
  final String sourceKey;
  final String startDate;
  final String endDate;
  final String? effectiveEndDate;
  final String? fiscalYearEndDate;
  final int? serviceYears;
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int deductedLeaveMinutes;
  final int remainingLeaveMinutes;

  const LeaveAccrualItemResponse({
    required this.accrualId,
    required this.leaveType,
    this.grantType,
    this.sourceKey = '',
    required this.startDate,
    required this.endDate,
    this.effectiveEndDate,
    this.fiscalYearEndDate,
    this.serviceYears,
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    this.deductedLeaveMinutes = 0,
    required this.remainingLeaveMinutes,
  });

  factory LeaveAccrualItemResponse.fromJson(Map<String, dynamic> json) {
    return LeaveAccrualItemResponse(
      accrualId: (json['accrualId'] as num?)?.toInt() ?? 0,
      leaveType:
          LeaveType.fromApi(json['leaveType'] as String?) ?? LeaveType.annual,
      grantType: LeaveGrantType.fromApi(json['grantType'] as String?),
      sourceKey: json['sourceKey'] as String? ?? '',
      startDate: json['startDate'] as String? ?? '',
      endDate: json['endDate'] as String? ?? '',
      effectiveEndDate: json['effectiveEndDate'] as String?,
      fiscalYearEndDate: json['fiscalYearEndDate'] as String?,
      serviceYears: (json['serviceYears'] as num?)?.toInt(),
      totalLeaveMinutes: (json['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
      usedLeaveMinutes: (json['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
      deductedLeaveMinutes:
          (json['deductedLeaveMinutes'] as num?)?.toInt() ?? 0,
      remainingLeaveMinutes:
          (json['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
    );
  }

  LeaveAccrualItem toDomain() => LeaveAccrualItem(
    accrualId: accrualId,
    leaveType: leaveType,
    grantType: grantType,
    sourceKey: sourceKey,
    startDate: startDate,
    endDate: endDate,
    effectiveEndDate: effectiveEndDate,
    fiscalYearEndDate: fiscalYearEndDate,
    serviceYears: serviceYears,
    totalLeaveMinutes: totalLeaveMinutes,
    usedLeaveMinutes: usedLeaveMinutes,
    deductedLeaveMinutes: deductedLeaveMinutes,
    remainingLeaveMinutes: remainingLeaveMinutes,
  );
}

/// `GET /v1/users/leave-yearly-balance/accruals` 응답 DTO
class LeaveAccrualListResponse {
  final int totalLeaveMinutes;
  final int usedLeaveMinutes;
  final int remainingLeaveMinutes;
  final int deductedLeaveMinutes;
  final double avgDailyWorkHours;
  final String periodStartDate;
  final String periodEndDate;
  final List<LeaveAccrualItemResponse> accruals;
  final bool useFiscalYearMonthlyExpiry;
  final bool leaveSetupRequired;

  const LeaveAccrualListResponse({
    required this.totalLeaveMinutes,
    required this.usedLeaveMinutes,
    required this.remainingLeaveMinutes,
    this.deductedLeaveMinutes = 0,
    required this.avgDailyWorkHours,
    required this.periodStartDate,
    required this.periodEndDate,
    required this.accruals,
    this.useFiscalYearMonthlyExpiry = false,
    this.leaveSetupRequired = false,
  });

  factory LeaveAccrualListResponse.fromJson(Map<String, dynamic> json) {
    final rawAccruals = json['accruals'];
    return LeaveAccrualListResponse(
      totalLeaveMinutes: (json['totalLeaveMinutes'] as num?)?.toInt() ?? 0,
      usedLeaveMinutes: (json['usedLeaveMinutes'] as num?)?.toInt() ?? 0,
      remainingLeaveMinutes:
          (json['remainingLeaveMinutes'] as num?)?.toInt() ?? 0,
      deductedLeaveMinutes:
          (json['deductedLeaveMinutes'] as num?)?.toInt() ?? 0,
      avgDailyWorkHours: (json['avgDailyWorkHours'] as num?)?.toDouble() ?? 8.0,
      periodStartDate: json['periodStartDate'] as String? ?? '',
      periodEndDate: json['periodEndDate'] as String? ?? '',
      accruals: rawAccruals is List
          ? rawAccruals
                .whereType<Map<String, dynamic>>()
                .map(LeaveAccrualItemResponse.fromJson)
                .toList()
          : const [],
      useFiscalYearMonthlyExpiry:
          json['useFiscalYearMonthlyExpiry'] as bool? ?? false,
      leaveSetupRequired: json['leaveSetupRequired'] as bool? ?? false,
    );
  }

  LeaveAccrualList toDomain() => LeaveAccrualList(
    totalLeaveMinutes: totalLeaveMinutes,
    usedLeaveMinutes: usedLeaveMinutes,
    remainingLeaveMinutes: remainingLeaveMinutes,
    deductedLeaveMinutes: deductedLeaveMinutes,
    avgDailyWorkHours: avgDailyWorkHours,
    periodStartDate: periodStartDate,
    periodEndDate: periodEndDate,
    accruals: accruals.map((e) => e.toDomain()).toList(),
    useFiscalYearMonthlyExpiry: useFiscalYearMonthlyExpiry,
    leaveSetupRequired: leaveSetupRequired,
  );
}

/// 도래 확인·입력 팝업의 미확인 배치 자동 생성 연차 1건 응답 DTO
class PendingAccrualItemResponse {
  final int accrualId;
  final String startDate;
  final String endDate;
  final int? serviceYears;
  final double calculatedDays;
  final int calculatedMinutes;
  final int deductedLeaveMinutes;
  final double? avgDailyWorkHours;

  const PendingAccrualItemResponse({
    required this.accrualId,
    required this.startDate,
    required this.endDate,
    this.serviceYears,
    required this.calculatedDays,
    required this.calculatedMinutes,
    this.deductedLeaveMinutes = 0,
    this.avgDailyWorkHours,
  });

  factory PendingAccrualItemResponse.fromJson(Map<String, dynamic> json) {
    return PendingAccrualItemResponse(
      accrualId: (json['accrualId'] as num?)?.toInt() ?? 0,
      startDate: json['startDate'] as String? ?? '',
      endDate: json['endDate'] as String? ?? '',
      serviceYears: (json['serviceYears'] as num?)?.toInt(),
      calculatedDays: (json['calculatedDays'] as num?)?.toDouble() ?? 0,
      calculatedMinutes: (json['calculatedMinutes'] as num?)?.toInt() ?? 0,
      deductedLeaveMinutes:
          (json['deductedLeaveMinutes'] as num?)?.toInt() ?? 0,
      avgDailyWorkHours: (json['avgDailyWorkHours'] as num?)?.toDouble(),
    );
  }

  PendingAccrualItem toDomain() => PendingAccrualItem(
    accrualId: accrualId,
    startDate: startDate,
    endDate: endDate,
    serviceYears: serviceYears,
    calculatedDays: calculatedDays,
    calculatedMinutes: calculatedMinutes,
    deductedLeaveMinutes: deductedLeaveMinutes,
    avgDailyWorkHours: avgDailyWorkHours,
  );
}

/// `GET /v1/users/leave-yearly-balance/pending-accruals` 응답 DTO
class PendingAccrualListResponse {
  final double? avgDailyWorkHours;
  final int pendingCount;
  final List<PendingAccrualItemResponse> pendingAccruals;

  const PendingAccrualListResponse({
    this.avgDailyWorkHours,
    required this.pendingCount,
    required this.pendingAccruals,
  });

  factory PendingAccrualListResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['pendingAccruals'];
    return PendingAccrualListResponse(
      avgDailyWorkHours: (json['avgDailyWorkHours'] as num?)?.toDouble(),
      pendingCount: (json['pendingCount'] as num?)?.toInt() ?? 0,
      pendingAccruals: raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(PendingAccrualItemResponse.fromJson)
                .toList()
          : const [],
    );
  }

  PendingAccrualList toDomain() => PendingAccrualList(
    avgDailyWorkHours: avgDailyWorkHours,
    pendingCount: pendingCount,
    pendingAccruals: pendingAccruals.map((e) => e.toDomain()).toList(),
  );
}

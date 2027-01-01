import '../../domain/entities/leave_settlement.dart';

/// `GET /v1/users/leave-settlement?resignDate=` 응답 DTO
class LeaveSettlementResponse {
  final String hireDate;
  final String resignDate;
  final int fiscalYearStartMonth;
  final String? policyBasis;
  final double hireDateTotalDays;
  final double fiscalYearTotalDays;
  final double gapDays;
  final String recommendedBasis;
  final List<LeaveSettlementItem> hireDateBreakdown;
  final List<LeaveSettlementItem> fiscalYearBreakdown;
  final String notice;

  const LeaveSettlementResponse({
    required this.hireDate,
    required this.resignDate,
    required this.fiscalYearStartMonth,
    this.policyBasis,
    required this.hireDateTotalDays,
    required this.fiscalYearTotalDays,
    required this.gapDays,
    required this.recommendedBasis,
    this.hireDateBreakdown = const [],
    this.fiscalYearBreakdown = const [],
    this.notice = '',
  });

  static List<LeaveSettlementItem> _items(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().map((json) {
      return LeaveSettlementItem(
        kind: json['kind'] as String? ?? '',
        label: json['label'] as String? ?? '',
        serviceYears: (json['serviceYears'] as num?)?.toInt() ?? 0,
        startDate: json['startDate'] as String? ?? '',
        endDate: json['endDate'] as String? ?? '',
        days: (json['days'] as num?)?.toDouble() ?? 0,
      );
    }).toList();
  }

  factory LeaveSettlementResponse.fromJson(Map<String, dynamic> json) {
    return LeaveSettlementResponse(
      hireDate: json['hireDate'] as String? ?? '',
      resignDate: json['resignDate'] as String? ?? '',
      fiscalYearStartMonth:
          (json['fiscalYearStartMonth'] as num?)?.toInt() ?? 1,
      policyBasis: json['policyBasis'] as String?,
      hireDateTotalDays: (json['hireDateTotalDays'] as num?)?.toDouble() ?? 0,
      fiscalYearTotalDays:
          (json['fiscalYearTotalDays'] as num?)?.toDouble() ?? 0,
      gapDays: (json['gapDays'] as num?)?.toDouble() ?? 0,
      recommendedBasis: json['recommendedBasis'] as String? ?? 'SAME',
      hireDateBreakdown: _items(json['hireDateBreakdown']),
      fiscalYearBreakdown: _items(json['fiscalYearBreakdown']),
      notice: json['notice'] as String? ?? '',
    );
  }

  LeaveSettlement toDomain() => LeaveSettlement(
    hireDate: hireDate,
    resignDate: resignDate,
    fiscalYearStartMonth: fiscalYearStartMonth,
    policyBasis: policyBasis,
    hireDateTotalDays: hireDateTotalDays,
    fiscalYearTotalDays: fiscalYearTotalDays,
    gapDays: gapDays,
    recommendedBasis: recommendedBasis,
    hireDateBreakdown: hireDateBreakdown,
    fiscalYearBreakdown: fiscalYearBreakdown,
    notice: notice,
  );
}

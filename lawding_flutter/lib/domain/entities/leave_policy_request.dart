import 'leave_accrual.dart';
import 'leave_usage_type.dart';

class WorkTimeSlot {
  final String start; // "HH:mm"
  final String end; // "HH:mm"

  const WorkTimeSlot({required this.start, required this.end});
}

/// 최초 입력 발생분 분리 저장 1건(일 단위) — 월차(MONTHLY)·연차(ANNUAL)
///
/// 온보딩·연차일수 재설정에서 계산기가 `MONTHLY_AND_PRORATED` 를 주면
/// `totalLeave`/`usedLeave` 대신 `initialAccruals` 로 나눠 저장한다.
class InitialAccrualRequest {
  final LeaveType leaveType;
  final double totalLeave;
  final double usedLeave;

  const InitialAccrualRequest({
    required this.leaveType,
    required this.totalLeave,
    required this.usedLeave,
  });

  Map<String, dynamic> toJson() => {
    'leaveType': leaveType.apiValue,
    'totalLeave': totalLeave,
    'usedLeave': usedLeave,
  };
}

class LeavePolicyRequest {
  final String? nickname;
  final bool acceptedTerms;
  final int leaveAccrualBasis; // 1: 입사일기준, 2: 회계연도기준
  final int? fiscalYearBaseMonth; // 1-12, 회계연도기준일 때만 사용
  final String hireDate; // "YYYY-MM-DD"
  final Map<String, WorkTimeSlot> workPattern; // "MONDAY" → {start, end}
  /// 켜진 요일별 휴게시간 — 휴게시간을 쓰지 않으면 null(웹과 같은 `breakTimePattern: null`)
  final Map<String, WorkTimeSlot>? breakTimePattern; // "MONDAY" → {start, end}
  final int? companySize;

  /// 일 단위 총 연차 — `initialAccruals` 로 나눠 저장할 때는 null
  final double? totalLeave;

  /// 일 단위 사용한 연차 — `initialAccruals` 로 나눠 저장할 때는 null
  final double? usedLeave;
  final LeaveUsageType leaveUsageType; // 최소 연차 사용 단위

  /// 약관 동의를 마친 시각("YYYY-MM-DDTHH:mm:ss") — 온보딩에서만 보낸다
  final String? acceptedAt;

  /// 있으면 서버가 totalLeave·usedLeave 보다 이 값을 우선한다
  final List<InitialAccrualRequest>? initialAccruals;

  const LeavePolicyRequest({
    required this.nickname,
    required this.acceptedTerms,
    required this.leaveAccrualBasis,
    this.fiscalYearBaseMonth,
    required this.hireDate,
    required this.workPattern,
    this.breakTimePattern,
    required this.companySize,
    required this.totalLeave,
    required this.usedLeave,
    required this.leaveUsageType,
    this.acceptedAt,
    this.initialAccruals,
  });

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'nickname': nickname,
      'acceptedTerms': acceptedTerms,
      'leaveAccrualBasis': leaveAccrualBasis,
      'hireDate': hireDate,
      'workPattern': {
        for (final e in workPattern.entries)
          e.key: {'start': e.value.start, 'end': e.value.end},
      },
      'breakTimePattern': breakTimePattern == null
          ? null
          : {
              for (final e in breakTimePattern!.entries)
                e.key: {'start': e.value.start, 'end': e.value.end},
            },
      'companySize': companySize,
      'totalLeave': totalLeave,
      'usedLeave': usedLeave,
      'leaveUsageType': leaveUsageType.apiValue,
    };
    if (fiscalYearBaseMonth != null) {
      json['fiscalYearBaseMonth'] = fiscalYearBaseMonth;
    }
    if (acceptedAt != null) {
      json['acceptedAt'] = acceptedAt;
    }
    if (initialAccruals != null && initialAccruals!.isNotEmpty) {
      json['initialAccruals'] = initialAccruals!.map((e) => e.toJson()).toList();
    }
    return json;
  }
}

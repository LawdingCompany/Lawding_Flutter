import 'package:flutter/material.dart';

/// 웹 `OnboardingWizard.tsx` 의 `STEP_ORDER`·`STEP_META` 1:1 이식 — 단계 순서·제목·부제·도움말 문구.

enum OnboardingStepKey { terms, profile, basis, work, company, total, used }

const List<OnboardingStepKey> onboardingStepOrder = [
  OnboardingStepKey.terms,
  OnboardingStepKey.profile,
  OnboardingStepKey.basis,
  OnboardingStepKey.work,
  OnboardingStepKey.company,
  OnboardingStepKey.total,
  OnboardingStepKey.used,
];

const int onboardingTotalSteps = 7;

class StepHelpContent {
  /// 한 줄 요약
  final String summary;

  /// 자세한 도움말 항목
  final List<String> bullets;

  const StepHelpContent({required this.summary, required this.bullets});
}

class StepMeta {
  /// 좁은 화면 단계 목록에 쓰는 짧은 이름
  final String short;
  final String title;
  final String subtitle;
  final IconData icon;
  final String helpTitle;
  final StepHelpContent help;

  const StepMeta({
    required this.short,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.helpTitle,
    required this.help,
  });
}

const Map<OnboardingStepKey, StepMeta> onboardingStepMeta = {
  OnboardingStepKey.terms: StepMeta(
    short: '약관 동의',
    title: '약관에 동의해 주십시오',
    subtitle:
        'LawDing을 이용하려면 아래 세 약관에 모두 동의해 주셔야 합니다. 각 항목 오른쪽 「내용」을 누르면 자세한 내용이 펼쳐집니다.',
    icon: Icons.fact_check_rounded,
    helpTitle: '약관 동의 도움말',
    help: StepHelpContent(
      summary:
          '서비스 이용에 필요한 최소한의 약관만 받고 있습니다. 서비스 이용약관, 개인정보 수집·이용, 통계 활용 세 항목 모두 필수이므로 셋 다 동의하셔야 다음으로 넘어갈 수 있습니다.',
      bullets: [
        '「전체 동의」를 누르면 세 항목을 한 번에 체크할 수 있습니다. 셋 다 체크하셔야 「다음」이 활성화됩니다.',
        '통계 활용 동의도 필수 항목이므로, 하나라도 체크하지 않으시면 서비스를 이용할 수 없습니다.',
        '각 항목 오른쪽의 「내용」을 누르면 어떤 정보를 왜 모으는지 그 줄 아래로 펼쳐집니다. 다시 누르면 접힙니다.',
        '동의한 시각은 이 계정에 처음 저장되는 시점에 함께 기록됩니다.',
      ],
    ),
  ),
  OnboardingStepKey.profile: StepMeta(
    short: '닉네임·입사일',
    title: '닉네임과 입사일을 알려주세요',
    subtitle: '캘린더에서 사용할 닉네임과 회사에 입사한 날을 입력해 주세요.',
    icon: Icons.calendar_month_rounded,
    helpTitle: '닉네임·입사일 도움말',
    help: StepHelpContent(
      summary: '닉네임은 캘린더 인사말과 설정 화면에 보여요. 입사일은 연차가 언제 생기는지 계산하는 기준이 돼요.',
      bullets: [
        '닉네임을 비워 두면 로그인한 계정의 이름을 사용해요. 나중에 설정에서 바꿀 수 있어요.',
        '입사일은 2023.03.02처럼 직접 입력하거나, 입력칸 오른쪽 달력 아이콘을 눌러 고를 수 있어요.',
        '입사 계약서, 급여명세서, 4대보험 자격득실확인서(국민건강보험공단·정부24)에서 입사일을 확인할 수 있어요.',
        '입사일은 오늘보다 뒤 날짜로 정할 수 없어요.',
      ],
    ),
  ),
  OnboardingStepKey.basis: StepMeta(
    short: '산정 기준',
    title: '연차 산정 기준을 골라 주세요',
    subtitle: '회사가 연차를 어떤 기준으로 주는지 알려주세요. 취업규칙이나 인사팀 안내에서 확인할 수 있어요.',
    icon: Icons.auto_awesome_rounded,
    helpTitle: '연차 산정 기준 도움말',
    help: StepHelpContent(
      summary:
          '입사일 기준과 회계연도 기준은 연차가 새로 생기는 날이 달라요. 회사 규정에 맞는 쪽을 고르고, 모르면 기본인 입사일 기준으로 두었다가 나중에 설정에서 바꿀 수 있어요.',
      bullets: [
        '입사일 기준: 입사한 날을 기준으로 1년마다 같은 날에 연차가 새로 생겨요. 예) 2024년 3월 15일 입사 → 매년 3월 15일.',
        '회계연도 기준: 회사가 정한 시작일(고른 달의 1일)에 매년 연차가 새로 생겨요. 예) 1월 시작 → 매년 1월 1일, 3월 시작 → 매년 3월 1일.',
        '회계연도 기준이어도 입사 1년이 안 됐다면 입사일 기준처럼 매월 개근한 달마다 1일(최대 11일)이 생기고, 다음 회계연도가 시작될 때 입사한 기간에 비례한 연차가 생겨요.',
        '회사가 연차를 어떤 기준으로 주는지는 취업규칙·인사 규정이나 인사팀 안내에서 확인할 수 있어요.',
      ],
    ),
  ),
  OnboardingStepKey.work: StepMeta(
    short: '근무일·단위',
    title: '근무일과 연차 사용 단위를 알려주세요',
    subtitle: '실제로 일하는 요일과 시간, 휴게시간, 회사가 연차를 쪼개 쓸 수 있게 하는 단위를 알려주세요.',
    icon: Icons.schedule_rounded,
    helpTitle: '근무일·사용 단위 도움말',
    help: StepHelpContent(
      summary: '여기서 입력한 근무 요일·시간과 휴게시간으로 하루 평균 근로시간을 계산하고, 그 값을 연차 1일의 기준으로 써요.',
      bullets: [
        '예) 월~금 09:00~18:00, 휴게 12:00~13:00 → 하루 평균 8시간 근무 → 연차 1일 = 8시간.',
        '월~금이 같은 시간이면 「월~금 같은 시간 일괄 적용」에서 시작·종료 시간을 고르고 「일괄 적용」을 누르면 평일 근무일 전부에 한 번에 넣을 수 있어요. 요일별로 따로 바꾸면 그 요일만 달라져요.',
        '토요일·일요일 근무는 평일과 따로 「주말」 칸에서 켜고 끌 수 있어요.',
        '예) 월~금 09:00~18:00, 휴게 1시간 30분 → 하루 평균 7시간 30분 근무 → 연차 1일 = 7시간 30분.',
        '휴게시간은 모든 근무일에 같은 시간대로 계산돼요.',
        '연차 사용 단위는 회사가 연차를 얼마나 잘게 쓸 수 있는지예요. 시간 단위면 몇 시간이든, 반차면 0.5일, 반반차면 0.25일 단위로 써요.',
        '회사 규정은 취업규칙이나 인사팀 안내에서 확인할 수 있어요. 모르면 시간 단위로 두고 나중에 설정에서 바꿀 수 있어요.',
      ],
    ),
  ),
  OnboardingStepKey.company: StepMeta(
    short: '상시 근로자 수',
    title: '상시 근로자 수를 알려주세요',
    subtitle: '회사에서 상시로 일하는 직원이 몇 명인지 입력해 주세요.',
    icon: Icons.group_rounded,
    helpTitle: '상시 근로자 수 도움말',
    help: StepHelpContent(
      summary: '상시 근로자 5명 이상인 사업장에는 근로기준법의 연차 규정이 적용돼요. 지금은 입력한 수로 연차 일수가 달라지지는 않아요.',
      bullets: [
        '빠른 선택 버튼은 100명까지 있어요. 100명이 넘거나 목록에 없는 수는 입력칸에 직접 입력해 주세요.',
        '인원이 정확하지 않으면 대략적인 수로 입력해도 괜찮아요. 나중에 설정에서 바꿀 수 있어요.',
      ],
    ),
  ),
  OnboardingStepKey.total: StepMeta(
    short: '총 연차',
    title: '총 연차를 확인해 주세요',
    subtitle: '입사일과 산정 기준으로 이번 연차발생 시기에 쓸 수 있는 총 연차를 계산했어요.',
    icon: Icons.percent_rounded,
    helpTitle: '총 연차 도움말',
    help: StepHelpContent(
      summary:
          '입사일과 산정 기준으로 이번 연차발생 시기에 쓸 수 있는 총 연차를 자동으로 계산했어요. 회사가 안내한 일수와 다르면 직접 입력할 수 있어요.',
      bullets: [
        '인사팀에서 안내받은 연차 일수가 있다면 「수동으로 입력하기」로 그 값을 넣는 게 가장 정확해요.',
        '입사 1년 미만이면서 회사가 회계연도 기준이면 월차와 연차(비례연차)를 나눠 입력해요.',
        '계산 결과가 실제와 다를 수 있으니, 필요하면 나중에 설정의 「연차일수 재설정」에서 다시 맞출 수 있어요.',
      ],
    ),
  ),
  OnboardingStepKey.used: StepMeta(
    short: '사용한 연차',
    title: '사용한 연차를 입력해 주세요',
    subtitle: '이번 연차발생 시기 동안 지금까지 사용한 연차를 일수로 입력해 주세요. 하루 평균 근무시간 기준 시간 환산을 함께 보여 드려요.',
    icon: Icons.check_rounded,
    helpTitle: '사용한 연차 도움말',
    help: StepHelpContent(
      summary: '지금 연차발생 시기 동안 지금까지 사용한 연차만 입력해요. 일수로 입력하면 하루 평균 근로시간 기준 시간 환산을 함께 보여 드려요.',
      bullets: [
        '일수로 입력하는 게 기본이에요. 하루 8시간 기준 0.375일 = 3시간, 1.25일 = 10시간처럼 시간 환산을 크게 보여 드려요.',
        '연차(1일) 단위는 1일, 2일처럼 1일 단위로 입력해요.',
        '반차(0.5일) 단위는 0.5, 1, 1.5처럼 0.5일 단위로 입력해요.',
        '반반차(0.25일) 단위는 0.25, 0.5, 0.75처럼 0.25일 단위로 입력해요.',
        '시간 단위는 - 또는 +버튼으로 조절하거나 0.375일처럼 직접 입력할 수 있어요. 「시간으로 직접 입력」으로 바꿔 시간·분으로 입력해도 일수와 값이 서로 맞춰져요.',
        '아직 사용한 연차가 없으면 비워 두거나 0을 입력하면 돼요.',
        '캘린더에 연차 일정으로 등록하면 그 사용시간만큼 남은 연차에서 차감돼요.',
      ],
    ),
  ),
};

/// 계산 결과 유형별 총 연차 원형 표시 캡션 (웹 `TOTAL_LEAVE_CAPTION`)
const Map<String, String> totalLeaveCaption = {
  'ANNUAL': '이번 연차발생 시기에 사용할 수 있는 총 연차',
  'MONTHLY': '입사 1년 미만 · 매월 발생하는 월차를 합친 일수',
  'PRORATED': '입사한 만큼 비례해서 발생한 연차',
  'MONTHLY_AND_PRORATED': '월차와 비례연차를 합친 일수',
};

// 웹 `pages/CalendarPage/termsContent.ts` 전문 이식 — 온보딩 「약관 동의」 단계 문서.
//
// 과장된 법률 문구 대신, 서비스가 실제로 하는 일과 저장하는 정보를 알기 쉬운 한국어로 적는다.
// 2026-12-31 — 약관·안내 문구를 정중한 격식체(~합니다)로 정리한 최신본 그대로.

enum TermsKey { service, privacy, analytics }

class TermsSection {
  final String heading;
  final List<String> body;

  const TermsSection({required this.heading, required this.body});
}

class TermsDoc {
  final TermsKey key;
  final String title;
  final String summary;
  final String effectiveDate;
  final List<TermsSection> sections;

  const TermsDoc({
    required this.key,
    required this.title,
    required this.summary,
    required this.effectiveDate,
    required this.sections,
  });
}

const List<TermsDoc> termsDocs = [
  TermsDoc(
    key: TermsKey.service,
    title: '서비스 이용약관 동의',
    summary: 'LawDing 연차 계산·캘린더 서비스를 이용하기 위한 기본 약속입니다.',
    effectiveDate: '2026.12.30',
    sections: [
      TermsSection(
        heading: '1. 서비스 소개',
        body: [
          'LawDing은 사용자가 입력한 입사일, 근무 요일과 시간, 연차 산정 기준 등의 정보를 바탕으로 연차 발생 일수를 계산하고 연차 캘린더를 제공하는 무료 서비스입니다.',
          '계산 결과는 참고용이며, 실제 연차 일수는 회사의 취업규칙, 근로계약, 인사팀 안내가 우선합니다.',
        ],
      ),
      TermsSection(
        heading: '2. 계정',
        body: [
          '카카오·구글·애플 소셜 계정으로 로그인할 수 있습니다.',
          '본인 계정의 정보를 정확하게 입력해 주셔야 정확한 연차가 계산됩니다.',
        ],
      ),
      TermsSection(
        heading: '3. 이용자의 약속',
        body: [
          '다른 사람의 계정을 사용하거나, 서비스 운영을 방해하는 행동을 하지 않습니다.',
          '서비스를 불법적인 목적으로 이용하지 않습니다.',
        ],
      ),
      TermsSection(
        heading: '4. 서비스 변경·중단',
        body: [
          '서비스 기능은 더 나은 서비스를 위해 바뀔 수 있습니다.',
          '서비스를 운영할 수 없는 사정이 생기면 미리 안내한 뒤 중단할 수 있습니다.',
        ],
      ),
      TermsSection(
        heading: '5. 탈퇴와 삭제',
        body: [
          '로그아웃은 언제든 설정 화면에서 할 수 있습니다.',
          '계정 삭제(탈퇴)는 앱 설정 또는 서비스 내 피드백으로 요청할 수 있고, 탈퇴 후 14일이 지나면 저장된 정보가 영구 삭제됩니다.',
        ],
      ),
      TermsSection(
        heading: '6. 문의',
        body: ['서비스에 관한 의견이나 문의는 서비스 내 피드백 기능으로 보내 주십시오.'],
      ),
    ],
  ),
  TermsDoc(
    key: TermsKey.privacy,
    title: '개인정보 수집·이용 동의',
    summary: '연차 계산과 캘린더를 제공하는 데 꼭 필요한 정보만 수집합니다.',
    effectiveDate: '2026.12.30',
    sections: [
      TermsSection(
        heading: '1. 수집하는 정보',
        body: [
          '소셜 로그인 계정 정보: 계정 식별자, 이메일 주소, 이름(닉네임)',
          '사용자가 직접 입력한 정보: 입사일, 연차 산정 기준(회계연도 시작월), 근무 요일과 시간, 휴게시간, 상시 근로자 수, 연차 사용 단위, 총 연차와 사용한 연차',
          '캘린더에 등록한 일정(제목, 날짜·시간, 메모, 연차 사용 시간)',
        ],
      ),
      TermsSection(
        heading: '2. 이용 목적',
        body: ['연차 발생 일수와 남은 연차 계산, 연차 캘린더 제공, 계정 관리와 문의 응대'],
      ),
      TermsSection(
        heading: '3. 보관 기간',
        body: [
          '회원 탈퇴할 때까지 보관합니다.',
          '탈퇴한 뒤에는 14일 동안 실수로 삭제한 계정을 되살릴 수 있게 보관하고, 그 뒤에는 영구 삭제합니다.',
        ],
      ),
      TermsSection(
        heading: '4. 다른 곳에 제공합니까?',
        body: ['수집한 정보를 판매하거나 다른 회사·기관에 제공하지 않습니다.'],
      ),
      TermsSection(
        heading: '5. 동의를 거부할 권리',
        body: [
          '개인정보 수집·이용 동의를 거부할 수 있습니다.',
          '다만 이 항목은 연차 계산과 캘린더 제공에 꼭 필요해서, 동의하지 않으시면 서비스를 이용할 수 없습니다.',
        ],
      ),
    ],
  ),
  TermsDoc(
    key: TermsKey.analytics,
    title: '통계 활용 동의',
    summary: '어떤 기능이 얼마나 쓰이는지 살펴 서비스를 더 좋게 만드는 데 활용합니다.',
    effectiveDate: '2026.12.30',
    sections: [
      TermsSection(
        heading: '1. 수집하는 정보',
        body: [
          '서비스 이용 기록: 연차 계산 기능 이용 횟수, 캘린더 방문 기록, 접속한 기기 종류(웹·iOS·안드로이드)와 계산 유형 같은 이용 통계',
        ],
      ),
      TermsSection(
        heading: '2. 이용 목적',
        body: ['어떤 기능이 자주 쓰이는지, 어디에서 불편함이 생기는지 살펴 서비스 기능과 화면을 개선하는 데에만 사용합니다.'],
      ),
      TermsSection(
        heading: '3. 활용 방식',
        body: [
          '이용 통계는 서비스 개선과 품질 점검 목적으로만 이용합니다.',
          '광고를 보여 주거나 다른 곳에 제공하는 데 쓰지 않습니다.',
        ],
      ),
      TermsSection(
        heading: '4. 동의를 거부할 권리',
        body: [
          '이 항목에도 동의를 거부할 수 있습니다.',
          '다만 서비스 이용에 함께 필요한 필수 항목이라, 동의하지 않으시면 서비스를 이용할 수 없습니다.',
        ],
      ),
    ],
  ),
];

TermsDoc termsDocByKey(TermsKey key) {
  for (final doc in termsDocs) {
    if (doc.key == key) return doc;
  }
  return termsDocs.first;
}

/// 세 약관 동의 상태
class TermsAgreement {
  final bool service;
  final bool privacy;
  final bool analytics;

  const TermsAgreement({
    required this.service,
    required this.privacy,
    required this.analytics,
  });

  TermsAgreement copyWith({bool? service, bool? privacy, bool? analytics}) =>
      TermsAgreement(
        service: service ?? this.service,
        privacy: privacy ?? this.privacy,
        analytics: analytics ?? this.analytics,
      );

  bool get allAgreed => service && privacy && analytics;
  bool get anyAgreed => service || privacy || analytics;

  /// 세 약관(서비스 이용약관·개인정보 수집·이용·통계 활용) 모두 필수라 셋 다 체크돼야 통과
  bool get requiredAgreed => allAgreed;
}

TermsAgreement initialTermsAgreement() =>
    const TermsAgreement(service: false, privacy: false, analytics: false);

# 웹 캘린더 1:1 이식 — Phase 2 (온보딩 7단계 · WorkPatternEditor · 월차/연차 2칸 저장)

기준: `oci/docs/flutter-migration-plan-2027-01-01.md` §3.3·§3.3.1 · 브랜치 `feat/web-calendar-parity`
(`main` 미수정 · 스토어 배포 없음 · BE 수정 없음)

## 1. 순수 로직 (웹 1:1 이식)

| 파일 | 웹 원본 | 내용 |
|---|---|---|
| `lib/domain/calendar/calendar_formatters.dart` | `calendarUtils.ts` | `toYmd`·`parseYmd`·`toLocalDateTimeString`·`formatMonthDay`·`formatFullDate`·`formatYearMonth`·`formatTimeKo`·`parseHHMM`·`toHHMMSS`·`DAY_KEYS`/`DAY_LABELS`·`dayMinutesOf`·`daysToMinutesCeil`·`trimNumber`·`LEAVE_USAGE_TYPE_LABEL`/`HINT`, `TimeValue` |
| `lib/domain/calendar/policy_form.dart` | `policyForm.ts` | `PolicyFormState`/`DayForm`, `defaultPolicyForm`, `formToWorkPattern`/`formToBreakPattern`, `breakMinutesOf`·`dayWorkMinutesOf`·`weeklyWorkMinutesOf`·`avgDailyWorkHoursOf`·`formatWorkMinutes`, `usageTypeRuleOf`(15h 미만 4개 비활성 / `n시간 m분`·요일별 상이 시 HOURLY 만 + 안내 문구), `applyDayTimeEdit`·`applyDayEnabledEdit`·`applyBulkWeekdayEdit`(1일 8h·주 40h 상한 보정/차단 + 안내), `applyBreakEdit`, `validateWorkSchedule`·`validatePolicyForm`, `buildPolicyRequest` |
| `lib/domain/calendar/used_leave.dart` | `usedLeave.ts` | `usageUnitTitle`/`usageUnitError`/`usageInputGuide`/`usageQuickOptions`, `parseUsedLeave`(일수 기본·HOURLY 시간·분 모드), `daysTextFromHoursMinutes`/`hoursMinutesTextFromDays`, `formatTotalHoursText`, `usedLeaveSummary` |
| `lib/domain/calendar/terms_content.dart` | `termsContent.ts` | 약관 3문서 전문(시행일 2026.12.30·`~합니다` 격식체) + `TermsAgreement` |
| `lib/domain/entities/leave_policy_request.dart` | — | `breakTimePattern` nullable — 휴게시간을 끄면 웹처럼 `null` 로 나간다(기존 1칸 요청은 그대로) |

## 2. 공용 위젯 (웹 components/pickers·ui·NumberField 1:1)

| 파일 | 내용 |
|---|---|
| `lib/shared/widgets/web_number_field.dart` | 웹 `NumberField.tsx` — 숫자 필터(소수 1점·3자리·8자, 정수 6자), 높이 52, 포커스 `--brand-deep` + 3px 링, 접미사(일·시간·분·명) |
| `lib/shared/widgets/web_mini_calendar.dart` | 웹 `MiniCalendar` — 년/월 이동, 일요일 시작, 선택일 원·오늘 링, min/max 밖 비활성 |
| `lib/shared/widgets/web_time_field.dart` | 웹 `TimeField` — 필드 아래(공간 없으면 위) 188×224 패널: 시 24개(오전/오후)·분 5분 간격, 선택 `--brand-soft`/`--brand-deep`, 바깥 탭 닫힘 |
| `lib/shared/widgets/web_error_banner.dart` | 웹 `ErrorBanner` — `#FFF5F5`/`#FFD5D8`/`#C02A30`, 선택적 「다시 시도」 |
| `lib/shared/widgets/web_spinner.dart` | 웹 `Spinner` — 2px 링 |

## 3. 온보딩 7단계 (`OnboardingWizard.tsx` 1:1)

- `lib/presentation/screens/onboarding/onboarding_wizard.dart`
  - 순서 `terms → profile → basis → work → company → total → used`, 헤더 `단계 n/7` + 폰 진행바(7칸)/넓은 화면 좌측 단계 목록(`≥1024`)·우측 도움말 패널(`≥1280`)
  - 각 단계 `STEP n` 배지·제목 21/900·부제·`?` 도움말(모달, `확인했어요`)·하단 `[이전][다음]`(폰은 헤더 뒤로가기), 마지막 `시작하기`(저장 중 스피너 + 「저장 중…」)
  - 1단계 `TermsStep` — 전체 동의 + 필수 3항목 + 인라인 아코디언(체크와 펼침 분리, 시행일·요약·섹션·문의 문구 원문), 셋 다 체크돼야 「다음」 활성, 체크 시각 `acceptedAt`
  - 2단계 닉네임(비우면 계정 이름)·`HireDateField`(8자리 직접 입력 `2023.03.02` 자동 포맷 + 미니 달력, 1950년 이후·실존 날짜·오늘 이후 불가)
  - 3단계 입사일/회계연도 기준 + 회계연도 시작월 1~12 + 안내 박스
  - 4단계 `WorkPatternEditor`
  - 5단계 상시 근로자 수 — 빠른 선택 칩 `5명 미만·10·30·50·100`, 1 이상 정수·1,000,000 초과 차단
  - 6단계 총 연차 — 진입 시 `POST /v1/annual-leaves/calculate`(`skipLog: true`) → 결과 원형 표시(캡션 `TOTAL_LEAVE_CAPTION`) / 「수동으로 입력하기」 1칸 / `MONTHLY_AND_PRORATED` 면 **월차·연차 2칸**(`monthlyDetail.totalLeaveDays`·`proratedDetail.totalLeaveDays` 자동 채움, placeholder `0`, 계산 오류 시 「다시 시도」)
  - 7단계 사용한 연차 — 일수 기본(스테퍼 + 직접 입력)·HOURLY 만 「시간으로 직접 입력」 토글(시간·분 ↔ 일수 동기화)·빠른 선택 칩·시간 환산 미리보기·오류/초과 안내·오른쪽 요약 카드(2칸이면 월차/연차 줄)
  - 저장: `POST /v1/users/leave-policy`
    - 2칸(`MONTHLY_AND_PRORATED`): `totalLeave: null`, `usedLeave: null`, `initialAccruals: [{MONTHLY, totalLeave, usedLeave}, {ANNUAL, totalLeave, usedLeave}]`
    - 1칸: `totalLeave`, `usedLeave`
    - 공통: `acceptedAt`(YYYY-MM-DDTHH:mm:ss), `workPattern`/`breakTimePattern`(HH:mm:00, 휴게 끄면 `null`), `fiscalYearBaseMonth`는 회계연도일 때만
  - 성공 → 토스트 「환영해요! 연차 캘린더가 준비됐어요.」 → `onCompleted` (게이트가 `GET /v1/users/me` 재조회 후 3탭 셸 캘린더로 복귀)
  - 실패 → 서버 메시지(없으면 「저장에 실패했어요. 잠시 후 다시 시도해 주세요.」) `ErrorBanner`
- `lib/presentation/screens/onboarding/onboarding_steps.dart` — `STEP_META`(제목·부제·도움말 summary/bullets) 원문 그대로
- `lib/presentation/screens/onboarding/widgets/` — `terms_step.dart`·`step_help.dart`·`hire_date_field.dart`·`work_pattern_editor.dart`

## 4. 스플래시/게이트 연동 (`splash_screen.dart`)

- `needsOnboarding == true`(스플래시 복원·캘린더 탭 게이트) → `OnboardingWizard(userMe: me)` 푸시
- 로그인 성공 뒤 분기를 웹과 동일하게: `GET /v1/users/me` → `needsOnboarding` 이면 온보딩, 아니면 캘린더(`dailyWorkMinutes` 반영·`checkLeaveUsageTypeMissing`·`calendarAuthStateProvider=true`)
- 온보딩 완료(`_onUserInfoCompleted`) → 푸시 화면 pop → `me` 재조회 → 캘린더 표시

## 5. 검증

- Flutter 3.41.9 / Dart 3.11.5
- `flutter analyze` — 기존 info 4건 외 **신규 0**
- `flutter test` — **348건 전부 통과** (기존 283 + 신규 65)
- 신규 테스트
  - `test/domain/calendar/calendar_formatters_test.dart`(6)
  - `test/domain/calendar/policy_form_test.dart`(28) — 15h 미만/정각, `n시간 m분`, 요일별 상이, 두 이유 동시, 1일 8h·주 40h 상한(보정·차단·일괄 적용·휴게), 검증 문구, `buildPolicyRequest` 1칸/2칸/휴게 null
  - `test/domain/calendar/used_leave_test.dart`(14) — 단위·안내 문구, 일수/시간 모드 파싱, 동기화, 환산
  - `test/presentation/onboarding/work_pattern_editor_test.dart`(8) — 15h 미만 4개 비활성(opacity 0.55)·15h 정각 활성·7시간 30분 HOURLY 자동 전환+안내·요일별 상이 자동 전환, 종료 19시→18시 보정 안내, 토요일 켜기 차단, 일괄 적용 보정+성공 안내 4초 자동 지움, 휴게 끄기 차단
  - `test/presentation/onboarding/onboarding_wizard_test.dart`(6) — 2칸 분리 전체 흐름(약관→입사일→회계연도→근무→상근→자동 계산 skipLog:true·`proRated`·`01-01`→월차 6/연차 7.78 자동 채움→사용 2/0.5→`initialAccruals` 페이로드·토스트·완료), 1칸 모드(ANNUAL 15일 원형→`totalLeave/usedLeave`), 수동 1칸 검증·초과 차단, HOURLY 시간·분 토글 동기화, 저장 실패 배너, 넓은 화면(1280) 레이아웃
  - `test/presentation/onboarding/hire_date_field_test.dart`(3) — 8자리 포맷, 미래/1950년 이전/존재하지 않는 날짜, 미니 달력 선택·maxDate 비활성

## 6. Phase 3 착수 메모

- Phase 3(캘린더 탭 그리드·막대·일정 모달·색상)은 Phase 1의 `EventColors`·`WebModal`·`WebToast` 와 Phase 2의 `WebTimeField`·`WebNumberField`·`WebMiniCalendar`·`WebErrorBanner`·`WebSpinner`, `calendar_formatters.dart` 를 그대로 재사용한다.
- `_CalendarTabScreen`(splash)의 `calendarTab` 이 `CalendarScreen`(기존) → Phase 3 `CalendarView` 로, `dashboardTab` 은 Phase 4 `DashboardView` 로 교체. 게이트(`showTutorialIfNeeded`·로그인·온보딩)는 그대로 둔다.
- 웹 `CalendarDataContext`(대시보드·월 일정·공휴일 캐시)를 Riverpod로 옮기는 작업이 Phase 3 선행 조건 — Phase 1에서 API/DTO는 준비돼 있다.
- 일정 등록·수정 모달(`EventModal`)의 날짜 선택은 `WebMiniCalendar`, 시간은 `WebTimeField`, 색 스와치는 `EventColors`, 사용 시간 계산은 `calendar_formatters` 의 `daysToMinutesCeil`·`formatLeaveDuration`(Phase 3에서 함께 이식)을 쓴다.

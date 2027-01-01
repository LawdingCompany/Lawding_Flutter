# 웹 캘린더 1:1 이식 — Phase 1 (기반: 토큰·공통 위젯·API·8색·3탭 셸)

기준: `oci/docs/flutter-migration-plan-2027-01-01.md` · 브랜치 `feat/web-calendar-parity`
(`main` 미수정 · 스토어 배포 없음 · BE 수정 없음)

## 1. 디자인 토큰 · 공통 위젯

| 파일 | 내용 |
|---|---|
| `lib/shared/theme/web_tokens.dart` | 웹 `index.css` CSS 변수·`.ld-card`·`.ld-gradient`·`.ld-cta`·`ui.tsx` 수치를 토큰화 — `WebColors`(브랜드 `#0057B8`/`#0081E5`/`#EBF5FF`/`#D7E9FF`, 강조 `#0064FF`, ink/muted/line/surface/page, 상태·달력·토스트 색), `WebTypography`, `WebRadius`(카드·모달 28, 컨트롤 16, 칩 6), `WebSpacing`, `WebShadows`, `WebGradients`, `WebDurations` |
| `lib/shared/theme/event_colors.dart` | 파스텔 8색 확정 팔레트(`EventColors.of/resolve`, `EventColorSpec` bg·hoverBg·text·dot·line·label). 웹 FE `eventColors.ts`(2a881cd)와 같은 값 |
| `lib/shared/widgets/web_modal.dart` | `WebModal` + `showWebModal` — 딤 `#0B1B33` 45% + blur 2, 가운데 정렬(좌우 16 여백·최대 92% 높이), 헤더(제목 16/800 + X) · 본문 스크롤(열 때·`scrollResetKey` 변경 시 맨 위) · 푸터(위 구분선), 바깥 클릭·X·Esc·뒤로가기 닫힘, `dismissible: false`면 저장 중 잠금. 공통 프레임 `showWebDialogFrame` |
| `lib/shared/widgets/web_confirm_dialog.dart` | `WebConfirmDialog` + `showWebConfirmDialog` — 제목 17/800 가운데, 본문 13.5, 2열 **왼쪽 `아니오` · 오른쪽 `네`**(라벨 변경 가능), `tone: danger` 빨강 `#E5484D` / `brand` 그라데이션 CTA, `busy`면 「처리 중…」·잠금. 바깥·Esc 닫힘은 `false`(취소) |
| `lib/shared/widgets/web_switch.dart` | `WebSwitch` — 46×26, thumb 20, 꺼짐 `#D5DAE1` / 켜짐 `--brand-deep`, 비활성 opacity .5 |
| `lib/shared/widgets/web_toast.dart` | `WebToast.show(context, msg, tone: …)` — 하단 가운데(폰 bottom 96, 넓은 화면 32 + 안전영역), `#191F28`·흰 글자 13/600·radius 16·최대 3개·3.2초, 톤 아이콘(성공 `#6EE7B7`/오류 `#FDA4AF`/정보 `#7DD3FC`) |

## 2. DTO · API 확장 (기존 앱 호환 유지)

- **일정 색 8색**: `EventColorCode` enum(`lib/domain/entities/event_color_code.dart`, `fromApi` trim+대문자, 8색 외 null) · `CalendarEventItemResponse/Entity/Request`에 nullable `color`(요청 JSON에 `color: null` 허용, 서버 기본색) · `CalendarEventEntity.resolvedColor`(연차 BLUE·일반 VIOLET 기본)
- **`UserMe` nullable 정책**: `leavePolicy`/`leaveBalance` nullable + `leaveSetupRequired`, `needsOnboarding`(`!onboardingCompleted || leavePolicy == null`) — 신규 가입 응답에서 예외를 던지지 않는다. `LeavePolicy.useFiscalYearMonthlyExpiry` 추가
- **미확인 연차 제외**: `GET /v1/users/me`·`/v1/dashboard/leave`·`/v1/users/leave-yearly-balance/latest`·`/accruals` 모두 `?excludePendingAnnual=true` 기본
- **조용한 계산**: `ApiHeaders.skipCalculationLog` (`X-Skip-Calculation-Log: true`) — `CalculatorApi/CalculatorRepository/AnnualLeaveRepository(/Impl)/CalculateAnnualLeaveUseCase`의 `skipLog` 옵션. 온보딩 6단계 자동 계산에 적용
- **도래 확인·재설정 API**: `lib/data/calendar/leave_accrual_api.dart`·`leave_accrual_response.dart`·`leave_accrual_repository_impl.dart` + 도메인 `leave_accrual.dart`·`leave_balance_reset_request.dart` + `LeaveAccrualRepository`/UseCase 4종
  - `GET …/pending-accruals`, `PUT …/accruals/{id}/confirm {actualDays}`, `GET …/accruals`, `PUT …/reset`(발생분별 `accruals` / 미입력 1칸 / 미입력 2칸 `initialAccruals`)
- **온보딩·정책 요청 확장**: `LeavePolicyRequest`에 `acceptedAt`, `initialAccruals`(월차·연차 2칸), nullable `totalLeave`/`usedLeave`/`nickname`/`companySize` — 기존 1칸 요청 JSON은 그대로
- **월차 만료일 토글**: `PATCH /v1/users/leave-policy/monthly-expiry {useFiscalYearExpiry}` (`LeavePolicyRepository.updateMonthlyExpiry`)
- **정책 변경 옵트인**: PUT 정책 수정에만 `X-Policy-Reset-Flow: true`(`ApiHeaders.policyResetFlowOptIn` 상수) · `X-Reauth-Token`(옵션). POST에는 붙이지 않음
- **정리**: `DioClient`의 구 `X-Test` 헤더 제거, `ServerError`에 서버 `code`(2005/2006/2203/2108)·`traceId` 보존
- **대시보드 응답 확장**: `leaveAccrualBasis`·`fiscalYearBaseMonth`·`expiringLeaveDate`·`leaveGroups[]`(accruals 포함)·`useFiscalYearMonthlyExpiry`·`leaveSetupRequired`·`recentLeaveUsages[].color` — 없는 필드는 기본값으로 파싱
- **기타**: `ApiEndpoints`에 logout·monthly-expiry·accruals·reset·pending-accruals·accrualConfirm·leave-settlement 추가, `AuthApi.logout` 요청 빌더

## 3. 네비게이션 셸 (D1 확정 — 웹과 동일한 3탭)

- `lib/presentation/screens/shell/web_calendar_shell.dart` — `WebCalendarShell`
  - 탭: **캘린더(0) · 대시보드(1) · 설정(2)** — `activeTabIndexProvider` 규칙도 0/1/2로 변경
  - 넓은 화면(≥768): 헤더 가운데 3탭 pill(`#F2F4F6` 트랙·활성 흰 pill) / 폰: 하단 3탭 바(높이 64, 활성 pill `--brand-soft`)
  - 헤더: LawDing 로고 + 「연차 캘린더」 배지 · 오른쪽 「피드백」「연차 사전」「연차 계산기」 버튼 · 아바타(→ 설정 탭)
  - 「연차 사전」은 앱 고유 기능이라 헤더 버튼으로 유지(좁은 화면 아이콘)
- `SplashScreen`이 `MainTabScreen`(4탭) 대신 셸을 띄우고, 탭 안에는 기존 화면(캘린더 게이트·`DashboardScreen`·`SettingScreen`)을 그대로 꽂았다 — Phase 2~4에서 웹 1:1 화면으로 교체한다
- 딥링크 `add-calendar` → 0(캘린더), 대시보드 「연차 계산하기」는 계산기 화면 push, 「캘린더 보기」는 0탭 전환
- 홈 위젯 6종·소셜 로그인·Analytics/Crashlytics 코드는 그대로 유지

## 4. 검증

- Flutter 3.41.9 / Dart 3.11.5 로 `flutter analyze`(기존 info 4건 외 0) · `flutter test` **283건 전부 통과**(기존 207 + 신규 76)
- 신규 테스트: `test/shared/*`, `test/data/calendar/leave_accrual_repository_test.dart`, `test/data/calendar_event/calendar_event_color_test.dart`, `test/data/leave_dashboard/leave_dashboard_extended_test.dart`, `test/data/leave_policy/leave_policy_request_test.dart`, `test/data/user/user_me_null_policy_test.dart`, `test/data/annual_leave_calculator/calculator_skip_log_test.dart`, `test/presentation/web_widgets_test.dart`, `test/presentation/web_calendar_shell_test.dart`
- 로컬 빌드용 `.env`(`BASE_URL=https://api.lawding.net`)는 gitignore 대상이라 커밋하지 않음. Firebase 서비스 파일·서명 파일도 그대로 저장소에 없다

## 5. Phase 2 착수 메모

- 온보딩 7단계는 셸의 `calendarTab`(게이트)과 `BasicInfoScreen` 자리를 `OnboardingWizard`로 교체
- 6단계 자동 계산은 이미 `skipLog: true` 준비됨 → 2칸 모드(`MONTHLY_AND_PRORATED`)는 `initialAccruals`로 저장
- 확인 모달은 `showWebConfirmDialog`(기본 `아니오`/`네`), 모달 프레임은 `showWebModal`

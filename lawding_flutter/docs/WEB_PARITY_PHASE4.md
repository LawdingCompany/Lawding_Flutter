# 웹 캘린더 1:1 이식 — Phase 4 (대시보드·퇴사 정산·도래 확인/입력·연차일수 재설정·설정/정책 변경)

기준: `oci/docs/flutter-migration-plan-2027-01-01.md` §3.6~§3.12 · 웹 FE `main 2a881cd` · 브랜치 `feat/web-calendar-parity`
(`main` 미수정 · 스토어 배포 없음 · BE 수정 없음)

## 1. 데이터·도메인

| 파일 | 내용 |
|---|---|
| `lib/domain/calendar/leave_dashboard_calc.dart` | 웹 `leaveDashboard.ts` 1:1 — `withMonthlyExpiry(dashboard, useFiscal)`: 그룹 `M`(월차)의 적용 만료일만 `fiscalYearEndDate`/`endDate` 로 바꾸고 그룹 기간·만료 예정·전체 만료 예정(`남은 양 > 0` 중 가장 이른 적용 만료일)을 다시 계산(같은 값이면 같은 인스턴스) · `resolveLeavePeriod(dashboard)`: 모든 그룹·발생분의 최소 시작일 ~ 최대 적용 만료일(없으면 서버 `leavePeriodStart/End`) |
| `lib/domain/calendar/policy_change_diff.dart` | 웹 `policyReauth.ts` 의 정책 변경 판정 이식 — `diffPolicyChanges(policy, form, companySize)`(계산 영향: 입사일·산정 기준·회계연도 시작월·상시 근로자 수·근무 요일/시간·휴게시간, 표시는 `전 → 후`; 연차 사용 단위 변경은 계산 영향 아님) · `serializePolicyForm`/`deserializePolicyForm`(초안 보관) |
| `lib/domain/entities/leave_settlement.dart` · `lib/data/user/leave_settlement_response.dart` · `lib/data/user/leave_settlement_repository_impl.dart` · `lib/domain/repositories/leave_settlement_repository.dart` | `GET /v1/users/leave-yearly-balance/settlement?resignDate=YYYY-MM-DD` — 입사일 기준/회계연도 기준 발생 연차·차이 일수·권장 기준·발생 내역 |
| `lib/data/reauth/reauth_token.dart` | 재인증 확인 토큰(JWT) 페이로드 해석 — `tokenType == 'REAUTH'`·`sub == userId`·`exp` 검증, 남은 분 올림 |
| `lib/data/auth/auth_session_repository_impl.dart` · `lib/domain/repositories/auth_session_repository.dart` | `POST /v1/auth/logout` |
| `lib/presentation/providers/calendar_data_controller.dart` | `applyUser(UserProfile)`·`applyPolicy(LeavePolicy)` 추가(닉네임 저장·사용 단위만 변경 시 국소 반영) |
| `lib/data/user/user_repository_impl.dart` | `PATCH /v1/users/me` 응답의 `UserResponse` 를 `UserProfile` 로 파싱해 돌려준다(닉네임 즉시 반영) |
| `lib/domain/calendar/policy_form.dart` | `policyToForm(LeavePolicy)` — 저장된 정책 → 편집 폼(웹 `policyToForm`) |
| `lib/presentation/providers/phase4_providers.dart` | `leaveSettlementRepositoryProvider`·`authSessionRepositoryProvider` (수동 프로바이더 — `providers.g.dart` 재생성 없음) |
| `lib/domain/entities/leave_accrual.dart`·`leave_dashboard.dart`·`leave_policy.dart`·`user_profile.dart` | `copyWith` 추가(낙관적 패치·국소 반영용) |

## 2. 대시보드 (`WebDashboardView`)

`lib/presentation/screens/dashboard_home/dashboard_view.dart`

- 헤더: `대시보드` pill · `내 연차, 한눈에 정리했어요` · 오른쪽 **「연차일수 재설정」**(→ `LeaveResetModal`, 단순 수정이라 소셜 재인증·일정 삭제 없음) · 새로고침 버튼(강제 재조회 `GET /v1/dashboard/leave?excludePendingAnnual=true`)
- **미입력(`leaveSetupRequired`)** — 「아직 연차일수가 입력되지 않았어요」 안내 카드 + 재설정 CTA, 히어로·KPI·퇴사 정산·연차별 현황 숨김(연차 정보·최근 사용·월차 만료일 카드 규칙은 웹과 동일)
- **히어로 카드**: 남은 연차(큰 숫자) + `총 x일 중 y일 사용` · 사용률 그라데이션 진행바(`넓은 화면 ≥1024` 에서만 링)
- **4 KPI 카드**: `총 발생 연차`(기간은 **실제 발생분 범위 기준 `resolveLeavePeriod`** — `YYYY.MM.DD ~ YYYY.MM.DD`) · `사용 연차`(`총 연차의 N%`) · `남은 연차`(지금 바로 사용할 수 있어요) · `만료 예정 연차`(`YYYY.MM.DD 만료` 또는 `만료 예정 없음`)
- **퇴사 연차수당 배너**(`leave_settlement_section.dart`): `퇴사할 때 내 연차수당 챙기기` + `(2017.5.30 이후 입사자)` → **`LeaveSettlementModal`**
- **「연차별 현황」**: `발생분 기준으로 계산했어요` · 그룹은 발생분이 있는 것만 — 월차 보유자면 `월차`/`연차` 2카드, 연차 전용이면 `연차` 1카드(**연차 전용에 `월차` 문구 0**) · 넓은 화면은 요약|발생분 2단, 좁으면 세로 · 지급 라벨은 대시보드 표에만(`최초 입력`/`자동 지급` 등)
- **월차 만료일 카드**: 회계연도 기준(`leaveAccrualBasis == 2`) **이면서 활성 월차 보유자 한정** — `법정 만료일` / `회계연도 말일` **2칸 세그먼트**(선택 칸 **테두리 0px** — 면 채움 + 그림자만) · **0ms 낙관적 즉시 토글**(`MonthlyExpiryQueue`, `monthly_expiry_queue.dart`) + 백그라운드 `PATCH /v1/users/leave-policy/monthly-expiry` · 저장 중 연타는 마지막 값으로 큐 병합, 실패 시 마지막 저장값으로 롤백 + 서버 메시지 토스트
- **연차 정보 카드**(연차 산정 기준·연차 기간·다음 연차 발생일·하루 평균 근무시간) · **최근 연차 사용 내역**(파스텔 8색 도트 `EventColors.resolve(color, isLeaveEvent: true)`, 날짜·사용시간 배지, 빈 상태 문구)
- 홈 위젯 동기화는 `HomeWidgetDashboardSync.sync(ref, dashboard)` 로 분리(실패 무시, `clear()` 도 제공)

### 퇴사 정산 모달 (`LeaveSettlementModal`)

`lib/presentation/screens/dashboard_home/leave_settlement_modal.dart` — 최대 폭 520(넓으면 비교 표, 좁으면 요약 카드 2장)
- 기준일 입력(오늘 기본, 숫자 입력 + 미니 달력 토글, 미래 날짜 불가, 존재하지 않는 날짜 오류 문구 `존재하지 않는 날짜예요. 다시 확인해 주세요.`) → `resignDate` 변경 시 재조회
- 요약 카드/표: 입사일 기준·회계연도 기준 총 발생 연차(내 설정 기준 배지) · 차이 스트립(`+N일`/`두 기준이 같아요`) · 권장 기준 안내 · 주황 느낌표 주의문구
- **「행정해석 포함 자세히 보기/접기」** 토글(기본 접힘) — 행정해석 본문·관련 근거 문구
- 발생 내역: `입사일 기준 발생 내역` / `회계연도 기준 발생 내역` 탭 전환 + **자체 세로 스크롤**

## 3. 연차 도래 확인·입력 (`PendingAccrualModal`) + 상단 배너

- `lib/presentation/providers/pending_accrual_controller.dart` — `pendingAccrualProvider`: `GET /v1/users/leave-yearly-balance/pending-accruals`, `dismissed` 는 **메모리 상태로만** 유지(영구 저장 없음 · 다시 불러오면 `dismissed=false` → 재실행/새로고침 시 재팝업), `reopen()`(배너 「입력하기」), `removeConfirmed(id)`, `reset([userId])`
- `lib/presentation/screens/dashboard_home/pending_accrual_modal.dart` — 최대 폭 480, 🎉 `이번 연도 연차가 발생했어요!`
  - 2건 이상이면 `확인할 연차 N건 중 먼저 도래한 1건이에요` pill
  - 기간 박스 `YYYY.MM.DD ~ YYYY.MM.DD` + `새 연차 기간` [+ `· 근속 N년 차`]
  - `연차 계산기 기준으로는` + 큰 `{계산 일수}일` + `하루 평균 x시간 기준 · {h시간 m분} 발생`
  - CTA `계산기 예상 N일로 확정`(저장 중 스피너) · 구분선 `또는 실제 받은 일수를 직접 입력` · 일수 입력 + `저장`(빈 값 비활성) + 안내(`반차·반반차는 0.25 · 0.5처럼 소수로 입력해 주세요.`)
  - 직접 입력 미리보기 `0.5일 = 4시간 (하루 평균 8시간 기준)` · 캘린더 차감 안내/오류(`캘린더에 등록된 연차 일정이 이미 x일이라 그보다 적게는 못 해요.`) · 같은 값 안내(`계산기 예상치(N일)와 같은 값이에요. …`)
  - 푸터 단일 회색 `나중에 입력하기`(저장 없음) · X/바깥 클릭/Esc 도 저장 없이 닫힘 · 서버 오류는 모달 안 배너로
  - 확정 성공 토스트 `연차 N일로 확정했어요. 남은 연차 M일`
- `lib/presentation/screens/dashboard_home/widgets/pending_accrual_banner.dart` — 앰버 배너 `이번 연도에 발생한 연차를 입력하지 않았어요. 입력해 주세요.`(+ 2건 이상 `N건` 문구) · `입력하기` 로 재오픈 · 미입력/로그아웃/온보딩 미완료/0건이면 숨김 · 캘린더(`CalendarView`)·대시보드 상단에 표시(설정 탭엔 없음)

## 4. 연차일수 재설정 모달 (`LeaveResetModal`)

`lib/presentation/screens/dashboard_home/leave_reset_modal.dart` — 최대 폭 560, 제목 `연차일수 재설정`

- **요약 탭 없음 — `발생분별 조정` 단일 구조**. 정책 변경 직후(미입력 첫 입력)와 대시보드 재설정 두 경로가 **같은 카드(`_ResetAccrualCard`)·같은 라벨**을 쓴다
  - 카드: `월차`/`연차` 배지 + 기간(미입력은 `initialAccrualPeriod` — 서버 INITIAL 기간 규칙과 같은 계산: 월차=입사일~1주년 전날(2/29 → 3/1 보정), 연차 입사일 기준=마지막 기념일~다음 기념일 전날, 회계연도 기준=회계연도 시작일~말일) · 오른쪽 `캘린더 일정 x일 포함`(차감분 > 0) · `총 발생량`/`사용한 양` 입력(일, 소수, 48px) · `남은 양`(음수면 빨강)
  - **`최초 입력`/`직접 입력`/`자동 부여` 같은 지급 방식 라벨 없음**
- **미입력일 때만**: 상단 안내 배너(2칸이면 `월차·연차`, 1칸이면 `연차` 문구) + 「계산기로 자동 계산」 버튼
  - 모달을 열 때 계산기 결과를 **조용히(`skipLog: true`)** 받아 `leaveType == MONTHLY_AND_PRORATED` 면 `월차`/`연차` 2칸, `MONTHLY` 면 `월차` 1칸, 그 외 `연차` 1칸으로 분기 · 실패 문구 `계산기 결과를 불러오지 못했어요. 총 연차로 직접 입력해 주세요.`
  - 「계산기로 자동 계산」은 **로그 기록(`skipLog` 없음)** 호출 — 2칸이면 월차·연차 칸을, 1칸이면 총 발생 칸을 채운다
- 합계 미리보기(회색 박스): `총 발생 연차 합계`·`사용한 연차 합계`·`남은 연차 합계` + 하단 안내 문구
- 검증 문구는 웹 원문 그대로(발생분별 `발생분의 총 발생량과 사용한 양을 모두 입력해 주세요.`·차감 오류·`총 발생량은 사용한 양보다 적을 수 없어요.`, 2칸 `월차 총 발생 일수를 입력해 주세요.` 등, 1칸 `총 발생 연차를 입력해 주세요.`·`총 발생 연차는 0일보다 크게 입력해 주세요.`·`총 연차는 사용한 연차보다 적을 수 없어요.`)
- 확인 모달(`WebConfirmDialog`, 제목 `연차일수를 다시 설정할까요?`) — **왼쪽 `아니오` · 오른쪽 `네`**, 저장 경로별 문구 원문 유지(발생분별/2칸/1칸 · `총 발생 x일 · 사용 y일 → 남은 연차 z일`), 처리 중 스피너·잠금
- 저장 요청: 발생분별 `accruals[]` / 2칸 `initialAccruals`(월차·연차) / 1칸 `totalLeave`+`usedLeave` · 성공 토스트 `연차일수를 다시 설정했어요. 남은 연차 N일` → 닫힘 + `onSaved`(대시보드·발생분 무효화, `/users/me` 재조회, 미확인 연차 재조회) · 실패는 모달 안 배너
- 푸터 `[취소]` + `[저장]`(저장 중 스피너 `저장 중…`)

## 5. 설정 (`WebSettingsView`) + 정책 변경 단일 팝업 (`PolicyChangeModal`)

- `lib/presentation/screens/settings_home/settings_view.dart` — 최대 폭 720, 헤더 pill `설정` · `내 정보와 연차 정책`
  - **프로필**: 아바타·이름·이메일·`ProviderTag`(예: `카카오 계정`) · 닉네임(20자) 저장(`PATCH /users/me` → `applyUser` 로즉시 반영, 토스트 `닉네임을 저장했어요.`, 빈 값 `닉네임을 입력해 주세요.`)
  - **연차 정책**: 요약 6행(입사일 · 연차 산정 기준(`회계연도 기준 · M월 시작`/`입사일 기준`) · 근무 요일(`월·화·…`) · 하루 평균 근무시간 · 상시 근로자 수 · 연차 사용 단위) + `수정` 버튼 — **설정에는 중복 월차 만료일 토글·연차일수 재설정 섹션이 없다**
  - **계정**: 로그인 방식(`{provider} 계정으로 로그인되어 있어요`) · `로그아웃`(확인 모달 `로그아웃할까요?` / `언제든지 다시 소셜 계정으로 로그인할 수 있어요.` / 왼쪽 `아니오`·오른쪽 `로그아웃` → `POST /auth/logout` 시도 후 실패해도 토큰 삭제·캐시/미확인 초기화·`calendarAuthStateProvider=false`·탭 0·위젯 정리) · 앱 고유 **계정 탈퇴** 유지
- `lib/presentation/screens/settings_home/policy_change_modal.dart` — 최대 폭 720, **한 팝업에서 두 단계**(`edit` → `confirm`), `[수정]` 클릭 즉시 이 팝업 하나만 뜬다(이중 수정 X · 인라인 폼 없음)
  - 수정 화면: 제목 `연차 정책을 변경할까요?` · 빨간 경고 박스(`연차 정책을 바꾸면 기존 연차 내역이 모두 초기화되고, 되돌릴 수 없어요` + 4개 항목 — `· 일반 일정은 그대로 남아요.` 포함) · `PolicyEditFields`(입사일 `HireDateField`, 산정 기준 2버튼, 회계연도 시작월 12버튼, 상시 근로자 수 + [5·10·30·50·100명] 칩, `WorkPatternEditor`) · 푸터 `[취소][확인]`
  - `[확인]`: 폼 검증 → `diffPolicyChanges` — 계산 영향 항목이 있으면 `confirm` 단계, **연차 사용 단위만 바뀌면 재인증 없이 바로 `PUT`**(`totalLeave`/`usedLeave` null) 후 토스트 `연차 정책을 저장했어요.` + 정책 국소 반영, 바뀐 항목이 없으면 `바뀐 항목이 없어요. 연차일수만 바꾸려면 대시보드의 「연차일수 재설정」을 이용해 주세요.`
  - 확인 화면: `변경되는 항목`(전 취소선 회색 → 후 브랜드색) · 계정 카드(브랜드 재인증 버튼 → 인증 후 초록 `✓ 인증 완료` 배지 + `소셜 재인증을 마쳤어요. 변경하면 되돌릴 수 없습니다` + `이 확인은 약 N분 안에 마쳐야 해요.`) · 푸터 `[이전][변경]` — 인증 전 `[변경]`은 45% 투명 + 누르면 안내만(`먼저 위에서 {provider}로 인증을 완료해 주세요.`), `[이전]`은 입력값·토큰 유지
  - 재인증: `GET {BASE}/v1/oauth2/authorization/{provider}?client=web&reauth=1&uid={userId}` 를 **`ReauthWebViewSheet`**(`webview_flutter`)로 열고 `https://www.lawding.net/calendar/oauth` 이동 시 `#reauthToken=…`/`?reauth=mismatch` 를 가로채 닫는다 · 결과별 안내(만료·불일치·오류·미완료) · `2005`/`2006` 서버 코드 처리(토큰 폐기) · `isReauthTokenValidFor` 로 `sub`·`type`·`exp` 확인
  - 저장: `leavePolicyRepository.update(request, reauthToken: token)` — Phase 1 리포지토리가 **`X-Policy-Reset-Flow: true`** 와 `X-Reauth-Token` 을 싣는다(기존 테스트 `leave_policy_request_test` 로 검증) → 토스트 `연차 정책을 변경했어요. 대시보드에서 연차일수를 다시 입력해 주세요.` → `invalidateAll` + `loadMe(force:true)` → 부모 `onLeaveSetupNeeded`
- `lib/presentation/screens/settings_home/policy_edit_fields.dart` · `reauth_webview_sheet.dart`
- `lib/shared/widgets/provider_badge.dart` — `normalizeProvider`/`providerNames`/`ProviderBadge`/`ProviderTag`/`ProviderBrandButton`(초록 인증 완료 배지와 함께) · `DefaultAvatar`

## 6. 3탭 셸 연동 (`CalendarHomeTabs`)

`lib/presentation/screens/calendar_home/calendar_home_tabs.dart` — 웹 `CalendarHome` 의 팝업 오케스트레이션
- `WebCalendarShell(캘린더 탭=기존 게이트/`CalendarView`, 대시보드=`WebDashboardView`, 설정=`WebSettingsView`)` — 상단 피드백 모달·연차 사전·연차 계산기 연결은 셸 기본값 그대로 유지
- **도래 확인 팝업**: 로그인 상태에서 `me` 준비 후 `pendingAccrualProvider.load(userId)` → 미확인 건이 있고 `leaveSetupRequired`/온보딩 미완료가 아니면 자동 팝업 · 「나중에 입력하기」는 `dismissed` 만 세워 닫고 배너 유지 · 배너 「입력하기」→ `reopen()` → 재팝업 · 확정 시 `removeConfirmed` + `invalidateDashboard`/`invalidateAccruals` + `loadMe(force:true)` 후 남은 건이 있으면 이어서 팝업 · 로그아웃/계정 전환 시 `reset`
- **연차일수 재설정**: 대시보드 헤더·미입력 CTA·캘린더 배너·정책 변경 직후 모두 `_openLeaveReset()` — 대시보드 탭(1)으로 전환 후 모달 · 저장 성공 시 `invalidateDashboard`·`invalidateAccruals`·`loadMe(force)`·미확인 재조회
- **정책 변경 완료**: 설정 `onLeaveSetupNeeded` → 서버가 `leaveSetupRequired=true` 로 응답하면 대시보드 탭으로 이동하며 재설정 모달 자동 오픈
- `splash_screen.dart` 의 `_buildMainTabs()` 가 `CalendarHomeTabs` 를 반환(기존 `_CalendarTabScreen` 게이트·홈 위젯 동기화·딥링크 유지, `onLoggedOut` → 로그인 화면 재유도)

## 7. 검증

- Flutter 3.41.9 / Dart 3.11.5
- `flutter analyze` — 기존 info 4건 외 **신규 0** (warning·error 0)
- `flutter test` — **500건 전부 통과** (Phase 3 414 + 신규 86)
- 신규 테스트
  - `test/domain/calendar/leave_dashboard_calc_test.dart`(13) — `resolveLeavePeriod`(그룹·발생분 범위, 서버 기간 fallback), `withMonthlyExpiry`(월차만 적용 만료일 변경·그룹 기간/만료 예정 재계산·연차 불변·법정 복귀·같은 값이면 동일 인스턴스·남은 양 0 제외), `MonthlyExpiryQueue`(0ms 낙관적 반영·실패 롤백+오류 문구·연타 큐 병합·같은 값 무요청·저장 중 서버 데이터로 기준값 덮어쓰지 않음)
  - `test/domain/calendar/policy_change_diff_test.dart`(15) — `policyToForm`·변경 없음·상시 근로자 수/입사일/산정 기준/회계연도 시작월/근무 요일·시간/휴게시간 항목과 `전 → 후` 표기·사용 단위는 계산 영향 아님·직렬화 왕복, 재인증 JWT 검증(유효·다른 사용자·다른 종류·만료·형식 오류·남은 분 올림), `initialAccrualPeriod`(월차·입사일 기준·회계연도 기준·2/29 입사자)
  - `test/presentation/dashboard_home/dashboard_view_test.dart`(17) — 연차 전용(`월차` 문구 0)·월차+연차 혼합·월차 전용·월차 없으면 만료일 카드 숨김, 360~1280px 넘침 0, 히어로·4 KPI·실제 발생분 기간·만료 예정, 미입력 안내+CTA, 재설정 버튼·새로고침, 오류 재시도, **월차 만료일 0ms 낙관적 토글**(응답 전 화면 변경·실패 롤백+토스트·연타 큐 병합), 최근 사용 8색 도트·빈 상태, 퇴사 정산 배너→모달(요약·차이·주의문구·행정해석 토글·탭 전환·닫기), `두 기준이 같아요`, 잘못된 날짜 오류
  - `test/presentation/dashboard_home/pending_accrual_test.dart`(16) — 컨트롤러(`dismissed` 메모리만·재조회 시 초기화·reopen·removeConfirmed·reset·실패 무시), 배너(1건/2건 문구·입력하기 reopen·미입력/로그아웃/0건 숨김), 모달(내용·2건 pill·계산기 예상 확정·직접 입력 미리보기/같은 값 안내·차감 오류·서버 오류 유지·나중에 입력하기), `CalendarHomeTabs` 자동 팝업→나중에→배너→재팝업→확정 후 다음 건, 새 상태(재실행)에서 재팝업, `leaveSetupRequired` 숨김
  - `test/presentation/dashboard_home/leave_reset_modal_test.dart`(12) — 미입력 2칸(조용한 `skipLog: true` 분기·자동 계산 `skipLog: false`·기간·요약·검증 문구·왼쪽 `아니오`/오른쪽 `네`·`initialAccruals` 요청·토스트·`onSaved`), 발생분별(두 경로 동일 카드 구조·지급 라벨 없음·차감 포함 안내·검증·`accruals[]` 요청·실패 배너), 1칸(연차/월차 문구·`totalLeave`/`usedLeave` 요청), 계산기 실패·발생 내역 실패 재시도
  - `test/presentation/settings_home/settings_policy_test.dart`(13) — 설정(6행 요약·중복 섹션 없음·360~1024px 넘침 0·닉네임 저장/빈 값 오류·로그아웃 확인 취소/확인·계정 탈퇴 유지), 정책 단일 팝업(즉시 열림·경고 4항목·바뀐 항목 없음·사용 단위만 변경 시 재인증 없는 PUT·계산 영향 항목 확인 단계·인증 전 안내·`이전` 왕복·재인증 성공 토큰/URL/`reauthToken` 전달·결과별 안내·2006/2005/기타 오류), `CalendarHomeTabs` 정책 변경→대시보드 탭+재설정 모달 자동 오픈

## 8. 확인 필요·남긴 메모

- **실기기 확인 필요**: `ReauthWebViewSheet` 의 실제 카카오·Google·Apple 재인증 완주와 `https://www.lawding.net/calendar/oauth#reauthToken=…` 조각 전달은 위젯 테스트에서 실행 주입으로 대체했다(설계 §8 R1)
- 로그아웃·탈퇴 시 홈 위젯 정리(`HomeWidgetDashboardSync.clear()`)는 화면 전환을 막지 않도록 `unawaited` 로 뒤에서 처리한다(실패 무시)
- 웹에는 없는 앱 고유 **계정 탈퇴**만 설정에 남겨 두었다
- 옛 `DashboardScreen`·`SettingScreen` 파일은 남아 있지만 셸에서 쓰지 않는다(회귀 테스트 영향 없음)

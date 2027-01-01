# 웹 캘린더 1:1 이식 — Phase 3 (캘린더 화면·막대 바·+N개 더보기·일정 모달 8색)

기준: `oci/docs/flutter-migration-plan-2027-01-01.md` §3.4·§3.5 · 웹 FE `main 2a881cd`(파스텔 8색) · 브랜치 `feat/web-calendar-parity`
(`main` 미수정 · 스토어 배포 없음 · BE 수정 없음)

## 1. 공유 캐시 (`CalendarDataController`, Riverpod)

| 파일 | 내용 |
|---|---|
| `lib/presentation/providers/calendar_data_controller.dart` | 웹 `CalendarDataContext` + `CalendarAuthContext`(정책·잔액·미입력 플래그) 1:1 이식. `calendarDataProvider`(NotifierProvider) 하나로 캘린더·대시보드·설정이 공유한다 |

- **월별 일정 캐시** `eventsByMonth`(키 `"YYYY-M"`) · `eventsErrorByMonth` · `eventsLoadingByMonth` · `eventsVersion`
  - `loadEvents(year, month)` — 캐시 있으면 재조회 0회, 같은 달 동시 호출은 in-flight 하나로 합침
  - `patchEventsMonth(year, month, updater)` — **한 달 캐시만 로컬 패치(재조회 없음)**, 아직 안 부른 달은 건드리지 않음
  - `invalidateEvents()` — 캐시 비우고 버전 +1 (다시 시도 시 재조회)
- **대시보드 캐시** `dashboard` · `dashboardError` · `dashboardLoading` · `dashboardVersion` — `loadDashboard(force)` · `applyDashboard` · `invalidateDashboard`
  - `GET /v1/dashboard/leave?excludePendingAnnual=true`(기존 유스케이스 기본값)
- **공휴일 캐시** `holidaysByRange`(키 `"시작연도-끝연도"`, 화면은 `viewYear±1` 3개년 키) — 실패는 캐시하지 않아 다음에 다시 시도
- **연차 발생분 캐시** `accruals` — Phase 4 재설정 모달용(불러오기·무효화만 준비)
- **내 정보** `me`(정책·잔액·`leaveSetupRequired`) — `loadMe(force)` · `applyMe`(게이트가 받은 응답 반영) · `patchBalance`(`/users/me` 재호출 없이 잔액 국소 반영) · 다른 계정으로 바뀌면 사용자 범위 캐시 비움
- **일정 변경 규칙**(CalendarView `_handleSaved`, 웹과 동일)
  - 일반 일정(전/후 모두 비연차): 걸친 달 캐시만 로컬 패치 → **재조회 0회**, 대시보드 그대로
  - 연차 일정(전/후 중 하나라도 연차): 달 캐시 패치 + `invalidateAccruals()` + **대시보드 1회 조용히 갱신** → `patchBalance`
  - 기간이 달을 넘나드는 일정은 같은 id 를 담은 다른 달 캐시도 함께 정리
- 3탭 셸의 탭 전환(`onTabChanged`)은 이제 재조회를 유발하지 않는다(캐시 유지). 설정 등에서 `leaveDataRefreshProvider` 를 올리면 `invalidateAll → loadMe(force) → 대시보드·월 일정 재조회`

## 2. 순수 로직 (웹 1:1 이식)

| 파일 | 웹 원본 | 내용 |
|---|---|---|
| `lib/domain/calendar/calendar_math.dart` | `calendarUtils.ts` 나머지 | `parseLocalDateTime`·`addDays`·`toYmdCompact`·`eventOccursOnDay`·`eventRangeText`·`formatLeaveDuration`·`minutesToDays`·`unitMinutesFor`·`buildMonthGrid`(일요일 시작, 7의 배수 칸) |
| `lib/domain/calendar/week_row_model.dart` | `CalendarView.tsx` 주차 로직 | `buildWeekRows` — 2일+ 스팬은 주 row 마다 `BarSegment`(colStart/colEnd/lane/continuesLeft/continuesRight), 하루 일정은 종일 먼저→시작 시각 순 정렬, 레인은 겹치지 않는 가장 낮은 줄, 레인 상한 초과는 `hiddenMulti`, `visibleSinglesForCell`(capacity−laneCount, 넘치면 `shownCount = max(0, singleCap−1)`), `eventsByDayMap` |

## 3. `CalendarView` (웹 `CalendarView.tsx` 1:1)

- `lib/presentation/screens/calendar_home/calendar_view.dart` — 페이지(배경 `--page`, 좌우 16/24, 최대 폭 1152/1280/1400)
  - **넓은 화면(≥1024)**: 달력 카드 + 우측 사이드(336px, 2xl≥1536 364px, 간격 20) 2단 / **모바일·태블릿**: 달력 → 선택일 → 남은 연차 → 다가오는 공휴일 세로 배치
  - **상단 배너**: `leaveSetupRequired` 면 「연차일수가 아직 입력되지 않았어요. 연차일수를 재설정해 주세요.」 + `연차일수 재설정` 버튼(→ `onOpenLeaveReset`, Phase 4 에서 재설정 모달 연결)
  - **선택한 날짜 카드**: 오늘이면 「오늘」·아니면 「{요일}요일」(`--brand-sky`) + 공휴일 pill, `{M월 D일 (요일)}` 18/900, `+ 추가` 외곽선 pill, 일정 카드(파스텔 `.ld-ev-card`: 도트·제목·연차 사용시간 흰 배지·기간·메모 2줄) 또는 빈 상태(점선 테두리·야자수·「등록된 일정이 없어요」·「이 날에 일정 등록」)
  - **남은 연차 카드**: 큰 숫자 28/900 `--brand-deep` · 「이번 달 사용 {합}」 · 진행바(그라데이션) · 월차/연차 구분 줄(`accruals` 있는 그룹만: `● 월차 #2E90FA`/`● 연차 --brand-deep`, 남은 x, 발생 x · 사용 y, 기간 ~ 기간, `만료 YYYY.MM.DD`(빨강)/`다음 YYYY.MM.DD`) · 그룹 없으면 총 연차/남은 연차 2칸 + 사용기간 · 미입력이면 안내 + `연차일수 재설정` · 둘 다 없으면 「연차 정보를 불러오면 여기에 표시돼요.」 · 「대시보드」 링크(→ `onGoDashboard`)
  - **다가오는 공휴일**: 오늘 포함 이후 3개(없으면 카드 숨김)
- `lib/presentation/screens/calendar_home/widgets/calendar_grid_card.dart` — 달력 카드
  - 헤더: `‹`·`YYYY년 M월`·`›` + 현재 달이 아니면 「오늘」 칩, 오른쪽 `+ 일정 추가`(ld-cta pill, 정책 없으면 비활성)
  - 요일 머리(일 빨강·토 파랑·평일 `#8B95A1`), 월 이동 시 선택 날짜가 그 달 밖이면 오늘이면 오늘·아니면 1일로 보정
  - **그리드**: 주 row(4px 간격) 7칸(radius 16, 선택 `#E1EFFF` 면 채움만·오늘 원형 배지 `--brand-deep`·이번 달 밖 `#FAFBFD`) — 고정 치수 + `LayoutBuilder` 로 웹 실측(`data-chip-probe`) 대체
    - compact(<640): 셀 padding 4, 날짜 24/12, 칩 16/9.5, 공휴일 9, 최소 높이 76, 레인 3
    - regular(≥640): 셀 padding 8, 날짜 28/13, 칩 18/11, 공휴일 10.5, 최소 높이 106, 레인 3
    - 넓은 화면(≥1024): 그리드 높이 `clamp(480, 100dvh−266, 820)` 주 높이 균등 분배, 주 row 별 `rowCap = max(1, floor((inner − reserve + chipGap)/pitch))` 로 레인·칩 수 산정(웹과 같은 식)
  - **공휴일 슬롯**: 주 row 별 공휴일 이름 최대 높이를 `TextPainter` 로 실측 → `reserve = ceil((maxH + dayGap)×2)/2`, 모든 이 달 칸에 같은 높이 슬롯을 둬 막대·하루 칩 줄 정렬, 이름은 2줄까지(잘림·겹침 0)
  - **2일+ 막대 바**: 주 row `Stack` 위 `Positioned` — `left = colStart×(cellW+4) + padX`, `width = (colEnd−colStart+1)×cellW + (colEnd−colStart)×4 − 2×padX` → **주 경계 일요일(col 0)·토요일(col 6) 양끝도 항상 `padX` 안쪽**에서 시작·종료해 하루 칩과 0px 정렬. `continuesLeft/Right` 면 그쪽 모서리 직각(radius 0), 아니면 6. 레인 피치 = `chipH + chipGap`
  - **하루 칩**: 파스텔 8색(`EventColors.resolve` — 저장 색 없으면 연차 BLUE·일반 VIOLET), 탭 → 수정 모달
  - **`+N개 더보기`**: `+{hiddenCount}`(≥640 「개 더보기」), 탭 → 선택 날짜를 그 날로 바꾸고 `DayEventsModal` 오픈
  - **로딩**: 그리드 위 흰 70% 오버레이 + 스피너(2px 링) · **오류**: `WebErrorBanner`(다시 시도 → `invalidateEvents`)
  - **범례**: `● 공휴일` 하나만(2027-01-01 `f0089e7` 기준 — 「연차 일정」·「일반 일정」 없음)

## 4. `DayEventsModal` · 일정 카드

- `lib/presentation/screens/calendar_home/widgets/day_events_modal.dart` — 최대 폭 440, 제목 `{M월 D일 (요일)} 일정` + 회색 `{n}개` 배지, 파스텔 카드 목록, 탭 → 닫고 수정 모달, 빈 목록 「등록된 일정이 없어요」, 아래 「일정을 누르면 수정할 수 있어요.」
- `lib/presentation/screens/calendar_home/widgets/event_card.dart` — 웹 `.ld-ev-card`(도트·제목 13.5/800·연차면 사용시간 흰 배지·`eventRangeText`·메모 2줄)

## 5. `EventModal` (웹 `EventModal.tsx` 1:1)

- `lib/presentation/screens/calendar_home/event_modal.dart` — `showEventModal(...)` 이 `showWebDialogFrame` + `WebModal`(460)으로 띄운다. 저장·삭제 중에는 바깥 클릭·Esc·X 닫힘 잠금(`canDismiss` + `dismissible`)
- **연차 사용 여부**: `WebSwitch`(미입력 상태면 비활성 + 안내 문구), 켜면 종류별 기본색 자동(직접 고른 색은 유지), 사용시간 0이면 기본값(사용 단위 기준) 자동 채움
- **사용시간**: `HOURLY` → `시간`+`분` 2칸 / `QUARTER_DAY`·`HALF_DAY`·`FULL_DAY`(단위가 정각 분) → **`시간` 단일 칸(분 칸 없음)**, 단 **예전 분 값이 남은 일정은 두 칸을 그대로 보여 주고 보존**(안내 문구), 빠른 선택 칩(단위별)·`남은 연차` 표시·`{x} 사용` 환산
- **파스텔 8색 스와치**: `BLUE·VIOLET·EMERALD·AMBER·ROSE·TEAL·ORANGE·CHARCOAL` 36px 원형(선택 흰 링 + 점 색 링 + 체크, 미선택 1px line), 오른쪽에 선택 색 이름. ≥640 한 줄 왼쪽 정렬(gap 12) / 모바일 `spaceBetween` 으로 360·390px 가로 넘침 0
- **날짜**: `WebMiniCalendar` 인라인 펼침(종료일은 시작일 minDate), 종일 토글, `WebTimeField` 시작~종료 + `오전 9:00 ~ 오후 6:00` 요약
- **제목**(50자)·**메모**(200자 + `n/200` 카운터)
- **검증 문구 원문**: 「제목을 입력해 주세요.」·「종료일은 시작일보다 빠를 수 없어요.」·「종료 시간은 시작 시간보다 늦어야 해요.」·「사용시간을 입력해 주세요.」·「{단위}에 맞는 시간으로 입력해 주세요. 예: {x}의 배수」·「남은 연차({x})보다 많이 사용할 수 없어요.」· 미입력 안내
- **푸터**: 등록 `[취소][등록]` / 수정 **왼쪽 빨간 고스트 `삭제` · 오른쪽 `[취소][저장]`**(flex 1 : 1.4, 저장 중 「저장 중…」 스피너)
- **저장**: `POST /v1/calendar-events` 응답 `{id,title,color}` 를 받는 `createCalendarEventReturning` 추가 → 로컬 패치에 id·서버 색 반영. 수정은 `PUT` 후 요청 값으로 패치. 토스트 「일정을 등록했어요.」/「연차 일정을 등록했어요.」/「일정을 수정했어요.」/「일정을 삭제했어요.」, 실패는 서버 메시지(없으면 「일정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.」/「일정을 삭제하지 못했어요.」) `WebErrorBanner`
- **삭제 확인**: `WebConfirmDialog`(제목 「일정을 삭제할까요?」, 연차면 「연차 일정을 삭제하면 차감된 연차 사용시간이 다시 남은 연차로 돌아와요.」 아니면 「삭제한 일정은 되돌릴 수 없어요.」, `삭제` danger, 처리 중 잠금)

## 6. 공용 자산 변경(하위호환)

- `WebModal` 에 `titleWidget`(제목 자리에 위젯 — 더보기 모달의 개수 배지), `showWebDialogFrame` 에 `canDismiss`(닫기 직전 확인 — 저장 중 잠금) 추가
- `CalendarEventRepository.createCalendarEventReturning` + `CalendarEventCreated{id,title,color}` 추가(기존 `createCalendarEvent` 는 그대로)
- `LeaveYearlyBalance` 에 `startDate`·`endDate`·`copyWith` 추가(`/users/me`·`/latest` 응답의 연차 기간을 「남은 연차」 카드 사용기간에 사용)

## 7. 3탭 셸 연동 (`splash_screen.dart`)

- `_CalendarTabScreen` 의 로그인 후 화면을 기존 `CalendarScreen` → `CalendarView` 로 교체
  - `onGoDashboard`·`onOpenLeaveReset` → 대시보드 탭(1) 전환(Phase 4 에서 재설정 모달 자동 오픈 연결)
  - `GET /v1/users/me` 성공 시마다 `calendarDataProvider.applyMe(me)` 로 공유 캐시에 정책·잔액·미입력 플래그 반영(스플래시 복원·게이트·로그인·온보딩 완료)
  - 탭 전환 시 재조회(`leaveDataRefreshProvider++`) 제거 — 캐시 유지
  - 기존 2×2 홈 위젯 동기화(`DashboardScreen`·`CalendarWidgetSync`)와 딥링크(`add-calendar` → 탭 0)는 그대로

## 8. 검증

- Flutter 3.41.9 / Dart 3.11.5
- `flutter analyze` — 기존 info 4건 외 **신규 0**
- `flutter test` — **414건 전부 통과** (Phase 2 348 + 신규 66)
- 신규 테스트
  - `test/domain/calendar/week_row_model_test.dart`(17) — 월 그리드(6주/5주), 레인 분리·재사용, 레인 상한 초과 `hiddenMulti`, 주 경계(금~화 `continuesLeft/Right`), 월 경계 잘림, 하루 일정 정렬, `visibleSinglesForCell`(5건→2+3, 레인 1개→1+3, 3/3→전부 더보기), `eventOccursOnDay`·`eventRangeText`·`formatLeaveDuration`·`unitMinutesFor`
  - `test/presentation/calendar_home/calendar_view_test.dart`(17) — 일요일 시작 막대 `padX` 인셋·하루 칩 0px 정렬, 토요일 종료 막대 `padX` 인셋, 겹침 레인 피치=chipH+chipGap, 공휴일 「신정」 슬롯 아래 칩 정렬(잘림 0), 범례 공휴일만, 5건 `+3` → `DayEventsModal` 5건·개수 배지 → 카드 탭 시 수정 모달 연결, 더보기 시 선택 날짜 변경, 일반 일정 로컬 패치(재조회 0회)·연차 일정 대시보드 1회 갱신, 월 캐시 재사용, 월 이동 시 선택 날짜 보정·「오늘」, 선택일 카드 전환, 월차/연차 구분 줄·다가오는 공휴일·대시보드 링크, 미입력 배너·차단·일반 일정 허용, 1280px 2단·390px 세로, 360·390·430·768·1024·1280px 가로 넘침 0
  - `test/presentation/calendar_home/event_modal_test.dart`(14) — 8색 스와치·기본색·직접 고른 색 유지, 360/390px 한 줄·넘침 0, `HALF_DAY` 분 칸 숨김, `HOURLY` 두 칸, 예전 분 값(4시간 30분) 보존, 등록/수정 푸터 버튼 배치(삭제 < 취소 < 저장), 검증 문구, 일반·연차 등록 페이로드와 콜백, 남은 연차 초과 차단, 미입력 상태 차단·일반 허용, 삭제 확인→콜백·토스트·닫힘, 저장 실패 배너
  - `test/presentation/calendar_data_controller_test.dart`(13) — 월 캐시·로컬 패치·무효화·오류, 공휴일 캐시(실패 미캐시), 대시보드 캐시·force·applyDashboard·오류, loadMe 캐시·force, patchBalance, 계정 전환 시 캐시 비움, 발생분 캐시
  - `test/data/calendar_event/create_calendar_event_returning_test.dart`(5) — POST 응답 `{id,title,color}` 파싱, null/미허용 색 정규화, data 없음 실패, 서버 오류 메시지 보존

## 9. Phase 4 로 넘기는 메모

- `CalendarView.onOpenLeaveReset`(배너·남은 연차 카드·모달 안내의 「연차일수 재설정」)은 지금 대시보드 탭 전환만 한다 — Phase 4 에서 `LeaveResetModal` 자동 오픈을 연결한다(`calendarDataProvider.invalidateDashboard/invalidateAccruals`·`loadMe(force)` 재사용)
- `CalendarDataController.accruals` 캐시·`applyDashboard`·`invalidateAll` 은 Phase 4(대시보드 낙관적 토글·재설정·도래 확인)용으로 이미 준비돼 있다
- 옛 `CalendarScreen`·`AddCalendarEventScreen` 파일은 남아 있지만 셸에서 쓰지 않는다(회귀 테스트 `add_calendar_event_half_day_test` 는 그대로 통과)

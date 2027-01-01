# CI/CD 설정 가이드 — Mac 없이 Android · iOS 자동 빌드/배포

이 문서는 **`LawdingCompany/Lawding_Flutter` 저장소를 처음 넘겨받은 사람도 그대로 따라 할 수 있도록** 만든 설정 안내서입니다.
Mac이 없어도 GitHub Actions(클라우드 컴퓨터)에서 Android APK/AAB와 iOS IPA를 만들고 TestFlight에 올릴 수 있습니다.
(공개 저장소라 GitHub Actions의 Linux·macOS 실행 시간은 무료입니다.)

> ⚠️ **가장 중요한 보안 규칙**
> 이 저장소는 **공개(public)** 입니다. 아래 파일/값은 **절대 커밋하지 말고 GitHub Secrets에만** 넣으세요.
> - `.env` · `android/key.properties` · `*.jks`/`*.keystore`
> - `android/app/google-services.json` · `ios/Runner/GoogleService-Info.plist`
> - Apple `.p12` 인증서 · `.mobileprovision` 프로파일 · App Store Connect API 키(`.p8`)
> - `APP_TEST_KEY`(테스트용 비밀 키) — 출시 빌드에는 넣지 않습니다.

---

## 1. 전체 그림

| 워크플로 파일 | 실행 시점 | 하는 일 | 필요한 시크릿 |
|---|---|---|---|
| `.github/workflows/flutter-ci.yml` | PR / push(자동) · 수동 | `flutter analyze` · `flutter test` 검증 | 없음 (`.env`는 더미로 생성) |
| `.github/workflows/android-release.yml` | **수동 실행만** | 서명된 **APK + AAB** 빌드 → GitHub Artifacts 저장 | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_PROPERTIES`, `GOOGLE_SERVICES_JSON`, `ENV_FILE` |
| `.github/workflows/ios-testflight.yml` | **수동 실행만** | 서명된 **IPA** 빌드 → Artifacts 저장 → **TestFlight 업로드** | `GOOGLE_SERVICE_INFO_PLIST`, `ENV_FILE`, `IOS_DIST_CERT_P12_BASE64`, `IOS_DIST_CERT_PASSWORD`, `IOS_PROVISION_PROFILE_BASE64`, `ASC_API_KEY_P8`, `ASC_API_KEY_ID`, `ASC_ISSUER_ID` (+ 선택 `IOS_PROVISION_PROFILE_WIDGET_BASE64`) |

**저장소 구조 메모**
- 실제 Flutter 앱은 저장소 안 **`lawding_flutter/`** 폴더에 있습니다. 워크플로는 모두 이 폴더에서 실행됩니다.
- 워크플로 파일은 GitHub 규칙상 저장소 맨 위 **`.github/workflows/`** 에만 둘 수 있습니다.
- 이 문서는 **`docs/CI_CD_SETUP.md`**(저장소 맨 위)에 있습니다.
- 두 배포 워크플로는 **`workflow_dispatch`(수동 버튼)로만** 실행됩니다. push/PR만으로 스토어에 올라가지 않습니다.
- Android 워크플로의 Play Store 업로드는 **주석으로만** 넣어 두었습니다(기본 꺼짐).

---

## 2. 준비물 체크리스트

### 공통
- [ ] GitHub 저장소 **관리자(Admin) 권한** — Secrets 등록은 관리자만 할 수 있습니다.
- [ ] Firebase 콘솔 프로젝트 **`lawding-flutter`** 접근 권한
      (`google-services.json`, `GoogleService-Info.plist` 다운로드용)

### Android
- [ ] **업로드 키스토어**(`upload-keystore.jks`)와 그 비밀번호·별칭(alias)
      → 이전 담당자(KimRoks)에게 인계 요청. 받지 못하면 Play Console → 앱 → 설정 → **앱 서명**에서 「업로드 키 재설정」을 요청합니다.
- [ ] `com.lawding.annualleavecalculator` 앱의 `google-services.json`

### iOS
- [ ] **Apple Developer Program** 계정(팀 ID `85T5UV3AAF`) · **App Store Connect** 접근
      (앱 이름 「연차계산기」, App Store ID `6751892414`, 번들 ID `GGimiOwner.AnnualLeaveCalculator`)
- [ ] **App Store Connect API 키** — App Store Connect에서 직접 만들 수 있습니다(맥 불필요, §4 참고)
- [ ] **Apple Distribution 인증서(.p12)** 와 암호
      → 이전 담당자에게 인계가 가장 쉽습니다. 없으면 §4.2의 OpenSSL 방법으로 새로 만듭니다.
- [ ] **배포용(Profile type: App Store Connect) 프로비저닝 프로파일 2개**
      - 앱: `GGimiOwner.AnnualLeaveCalculator`
      - 홈 위젯 확장: `GGimiOwner.AnnualLeaveCalculator.LawdingWidget` ← **이걸 빼먹으면 iOS 빌드가 실패합니다**
      - 두 App ID 모두 **App Group `group.com.lawding.annualleavecalculator`** capability가 켜져 있어야 합니다.
- [ ] `GGimiOwner.AnnualLeaveCalculator` 용 `GoogleService-Info.plist`

---

## 3. GitHub Secrets 등록하기

1. GitHub 저장소 페이지 → **Settings** → 왼쪽 **Secrets and variables** → **Actions**
2. **New repository secret** 클릭 → 이름(Name)과 값(Secret)을 붙여넣고 **Add secret**
3. 아래 표의 이름을 **한 글자도 다르게 쓰지 말고** 그대로 입력합니다.

### 3.1 시크릿 목록

| 시크릿 이름 | 필수 | 무엇을 넣나 | 어떻게 만드나 |
|---|---|---|---|
| `ENV_FILE` | 공통 | 앱 환경변수 파일 내용. 한 줄이면 충분합니다: `BASE_URL=https://api.lawding.net` | 그대로 입력 (또는 파일을 base64로) |
| `ANDROID_KEYSTORE_BASE64` | Android | 업로드 키스토어 `upload-keystore.jks` | **반드시 base64** (아래 명령) |
| `ANDROID_KEY_PROPERTIES` | Android | `key.properties` **내용 원문**(여러 줄) | 아래 예시 그대로 |
| `GOOGLE_SERVICES_JSON` | Android | Firebase Android `google-services.json` **내용 원문**(여러 줄) | Firebase 콘솔에서 다운로드한 파일을 메모장으로 열어 전체 복사 |
| `GOOGLE_SERVICE_INFO_PLIST` | iOS | Firebase iOS `GoogleService-Info.plist` **내용 원문**(XML 여러 줄) | 파일을 텍스트 편집기로 열어 전체 복사 |
| `IOS_DIST_CERT_P12_BASE64` | iOS | Apple **Distribution 인증서** `.p12` | **반드시 base64** |
| `IOS_DIST_CERT_PASSWORD` | iOS | `.p12`를 만들 때 정한 암호 | 그대로 입력 |
| `IOS_PROVISION_PROFILE_BASE64` | iOS | 배포 프로파일. **앱·위젯 두 `.mobileprovision`을 함께 zip 해서 base64** | 아래 명령 |
| `IOS_PROVISION_PROFILE_WIDGET_BASE64` | 선택 | 위젯 프로파일만 따로 넣을 때 | `IOS_PROVISION_PROFILE_BASE64`에 zip으로 넣으면 필요 없음 |
| `ASC_API_KEY_P8` | iOS | App Store Connect API 키 파일 `.p8` 내용(`-----BEGIN PRIVATE KEY-----…`) | 파일을 텍스트 편집기로 열어 전체 복사 |
| `ASC_API_KEY_ID` | iOS | API 키의 **Key ID**(예: `2X9ABCDEFG`) | App Store Connect 화면에서 확인 |
| `ASC_ISSUER_ID` | iOS | **Issuer ID**(UUID 형태) | App Store Connect 화면에서 확인 |

> 💡 `ENV_FILE` · `ANDROID_KEY_PROPERTIES` · `GOOGLE_SERVICES_JSON` · `GOOGLE_SERVICE_INFO_PLIST` · `ASC_API_KEY_P8` 은
> **원문 그대로** 넣어도 되고 **base64로 인코딩해서** 넣어도 워크플로가 자동으로 구분해 복원합니다.
> `ANDROID_KEYSTORE_BASE64` · `IOS_DIST_CERT_P12_BASE64` · `IOS_PROVISION_PROFILE_BASE64` 는 바이너리 파일이므로 **반드시 base64** 입니다.

### 3.2 `ANDROID_KEY_PROPERTIES` 에 들어갈 내용 예시

```
storePassword=키스토어_비밀번호
keyPassword=키_비밀번호
keyAlias= 키_별칭
storeFile=upload-keystore.jks
```

- `storeFile` 은 **`upload-keystore.jks`** 로 적습니다.
  워크플로가 키스토어를 `lawding_flutter/android/app/upload-keystore.jks` 에 복원하고,
  `android/app/build.gradle.kts` 는 이 경로를 `android/app` 기준으로 읽기 때문입니다.
  (이 값이 다르면 워크플로가 시작할 때 키스토어를 찾지 못해 에러로 알려 줍니다.)
- `keyAlias`·비밀번호는 실제 키스토어 값과 같아야 합니다. 다르면 빌드 중 서명 단계에서 실패합니다.
- 비밀번호 앞뒤에 공백을 넣지 마세요.

### 3.3 base64 만드는 명령 (Windows / Mac 공통)

**Windows PowerShell** (파일 경로만 바꿔서 복사·실행 → 결과가 클립보드에 복사됨)

```powershell
# .jks · .p12 같은 바이너리 파일
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\경로\upload-keystore.jks")) | Set-Clipboard

# 두 프로파일을 하나의 zip으로 묶기 (먼저 zip 만들기)
Compress-Archive -Path "C:\경로\app.mobileprovision","C:\경로\widget.mobileprovision" -DestinationPath "C:\경로\profiles.zip"
[Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\경로\profiles.zip")) | Set-Clipboard
```

**Mac / Linux** (결과가 클립보드로)

```bash
base64 -i upload-keystore.jks | pbcopy            # macOS (Linux는 pbcopy 대신 xclip 등)
base64 -i distribution.p12  | pbcopy
base64 -i profiles.zip      | pbcopy
```

> base64 문자열에 **줄바꿈이 섞여도** 워크플로가 공백을 지우고 디코딩하므로 그대로 붙여넣어도 됩니다.

---

## 4. Apple 쪽 준비 (Mac 없이 브라우저로)

### 4.1 App Store Connect API 키 만들기
1. <https://appstoreconnect.apple.com> → **사용자 및 액세스** → **통합(Integrations)** → **App Store Connect API**
2. 왼쪽 **팀 키**에서 **+** (키 생성). 이름은 아무거나(예: `GitHub Actions TestFlight`), 권한은 **App Manager**.
3. 생성 직후 **`.p8` 파일을 딱 한 번만** 내려받을 수 있습니다 → 파일 내용 전체를 `ASC_API_KEY_P8` 에 넣습니다.
4. 같은 화면의 **키 ID** → `ASC_API_KEY_ID`, 위쪽의 **Issuer ID** → `ASC_ISSUER_ID`.

### 4.2 배포 인증서(.p12) · 프로파일 2개
가장 쉬운 방법은 **이전 담당자(KimRoks)에게 인계받는 것**입니다.
인계가 안 되면 Apple Developer 계정에서 새로 만듭니다.

**인증서 새로 만들기(OpenSSL, Windows PowerShell에서도 가능)**
```powershell
# 1) 개인키 + CSR(서명 요청서) 만들기 — openssl 이 설치돼 있어야 함 (Windows는 Git Bash 또는 WSL 권장)
openssl genrsa -out apple-key.pem 2048
openssl req -new -key apple-key.pem -out CertSigningRequest.certSigningRequest -subj "/emailAddress=본인@이메일/CN=Lawding Distribution/C=KR"

# 2) developer.apple.com → Certificates → + → 「Apple Distribution」 선택 → 위 CSR 업로드 → .cer 다운로드
# 3) .cer 를 사람이 읽는 PEM으로 바꾸고, 개인키와 합쳐 .p12 만들기 (암호는 IOS_DIST_CERT_PASSWORD 로!)
openssl x509 -inform DER -in distribution.cer -out distribution.pem
openssl pkcs12 -export -inkey apple-key.pem -in distribution.pem -out distribution.p12
```
- `distribution.p12` → base64 → `IOS_DIST_CERT_P12_BASE64`
- `.p12` 만들 때 입력한 암호 → `IOS_DIST_CERT_PASSWORD`

**프로파일 2개 만들기**
1. <https://developer.apple.com/account> → **Identifiers**: 앱(`GGimiOwner.AnnualLeaveCalculator`)과 위젯(`GGimiOwner.AnnualLeaveCalculator.LawdingWidget`) App ID에 **App Groups**(`group.com.lawding.annualleavecalculator`) capability가 켜져 있는지 확인
2. **Profiles** → **+** → **App Store Connect**(배포용) → App ID 선택 → 방금 만든 배포 인증서 선택 → 프로파일 이름 입력 → Generate & Download
   - 앱 프로파일 1개, 위젯 프로파일 1개 (프로파일 이름은 기억해 둘 필요 없음 — 워크플로가 파일에서 자동으로 읽습니다)
3. 두 `.mobileprovision` 파일을 **하나의 zip**으로 묶어 base64 → `IOS_PROVISION_PROFILE_BASE64`

### 4.3 iOS 워크플로가 자동으로 해주는 것
- Xcode 프로젝트는 원래 자동 서명인데, 클라우드 러너에는 Apple ID 로그인이 없어 그대로는 실패합니다.
  그래서 워크플로가 **러너의 복사본에만** 수동 서명(Manual)을 적용합니다(저장소 파일은 바뀌지 않음).
- 앱과 위젯에 각각 다른 프로파일을 연결하고, **위젯 확장의 버전을 앱 버전과 같게** 맞춥니다(앱스토어 검증 규칙).
- 빌드 후 `xcrun altool` 로 TestFlight 업로드 → 실패하면 `xcodebuild -exportArchive(destination=upload)` 로 한 번 더 시도합니다.

---

## 5. 처음 실행 순서

### 5-0. 자동 검증(CI) 확인
PR을 올리거나 `feat/**`·`main` 브랜치에 push하면 **Actions → Flutter CI** 가 자동 실행됩니다.
- 하는 일: `.env` 더미 생성 → `flutter pub get` → `flutter analyze --no-fatal-infos` → `flutter test`
- `--no-fatal-infos` 를 쓰는 이유: 기존 코드의 스타일 제안(info) 4건 때문에 기본 `flutter analyze` 가 exit 1 을 내기 때문입니다. **error·warning은 그대로 실패**로 처리됩니다.
- 로컬에서 미리 확인하려면 (`lawding_flutter/` 폴더에서):
  ```bash
  printf 'BASE_URL=https://api.lawding.net\n' > .env   # .env 는 gitignore 대상
  flutter pub get
  flutter analyze --no-fatal-infos
  flutter test
  ```
  현재 기준: **테스트 500건 전부 통과**.

### 5-1. Android 첫 릴리스 (APK/AAB)
1. GitHub → **Actions** 탭 → 왼쪽 **Android Release Build (APK/AAB)** → **Run workflow**
2. 입력값
   - `build_name`: 비우면 `lawding_flutter/pubspec.yaml` 의 `version` 앞부분(예: `1.4.7`). 첫 새 버전은 `1.5.0` 처럼 입력
   - `build_number`: 비우면 `pubspec.yaml` 의 `+뒤 숫자`(현재 `34`). **Play Console 에 이미 올라간 versionCode 보다 커야 합니다** (예: `35`)
3. **Run workflow** → 5~10분 기다린 뒤 초록 체크 확인
4. 실행 화면 맨 아래 **Artifacts** 에서 내려받기
   - `android-release-apk-<버전>` → `app-release.apk` (실기기 설치·테스트용)
   - `android-release-aab-<버전>` → `app-release.aab` (**Play Console 업로드용** — 내부 테스트 트랙에 수동 업로드)
   - `android-release-mapping-<버전>` → `mapping.txt` (선택: Play Console 「앱 무결성/난독화 해제」에 업로드)
5. Play Console → 앱 → **테스트 → 내부 테스트** → 새 버전 만들기 → AAB 업로드 → 출시 노트 작성 → 검토 제출
6. (나중에 필요하면) 워크플로 맨 아래 주석에 있는 `r0adkll/upload-google-play` 단계를 풀어 자동 업로드로 바꿀 수 있습니다.
   Play Console → 설정 → API 액세스에서 서비스 계정 JSON을 만들어 `PLAY_SERVICE_ACCOUNT_JSON` 시크릿에 넣으면 됩니다.

### 5-2. iOS 첫 TestFlight
1. §3의 iOS 시크릿 8개(+선택 1개)가 모두 등록돼 있는지 확인
2. GitHub → **Actions** → 왼쪽 **iOS TestFlight Build & Upload** → **Run workflow**
3. 입력값
   - `build_name` · `build_number`: 비우면 `pubspec.yaml` 값. **TestFlight 는 이전 빌드 번호보다 커야** 새 빌드가 올라갑니다 (예: `1.5.0` / `35`)
   - `upload_to_testflight`: 켜 둔 채로 실행(끄면 IPA 파일만 만들어 Artifacts에 저장)
4. **Run workflow** → 첫 빌드는 CocoaPods 설치 때문에 **20~45분** 정도 걸릴 수 있습니다.
5. 성공하면 **App Store Connect → 내 앱 → TestFlight** 에서 빌드가 **처리 중(Processing)** → **사용 가능** 으로 바뀔 때까지 5~30분 기다립니다.
   - 처리 중 오류 메일이 오면 §7 문제 해결 표를 보세요.
6. 내부 테스터(본인 Apple ID 등)를 추가 → 아이폰 **TestFlight** 앱에서 설치 → 실기기 확인(§6)

---

## 6. 실기기 확인 체크리스트 (스토어 제출 전)

- [ ] **소셜 재인증(`#reauthToken`)** — 설정 → 연차 정책 수정 → 계산에 영향 있는 항목 변경 → 확인 단계에서 카카오/Google/Apple 재인증을 실제로 완주하고, `https://www.lawding.net/calendar/oauth#reauthToken=…` 의 조각이 앱으로 전달되는지(자동으로 닫히고 `✓ 인증 완료` 배지가 뜨는지) 확인
      *(위젯 테스트는 실행 주입으로 대체했으므로 실기기 1회 확인 필수)*
- [ ] **스토어 서명 키로 서명된 빌드인지** — Android 는 Play Console 내부 테스트로 설치한 빌드가 정상 설치·실행되는지, iOS 는 TestFlight 빌드가 정상 설치되는지 확인 (디버그 서명 빌드는 스토어에 올릴 수 없습니다)
- [ ] 로그인(카카오·Google·Apple) · 온보딩 7단계 · 캘린더(막대·+N개 더보기·일정 등록/수정/삭제) · 대시보드(월차 만료일 토글 0ms) · 도래 확인/입력 팝업 · 연차일수 재설정 · 퇴사 정산 모달
- [ ] 앱 고유 기능 회귀: 홈 위젯 6종 숫자/캘린더 갱신, 딥링크(`add-calendar`), 앱 버전 체크(강제 업데이트), 계산기·연차 사전·피드백, 계정 탈퇴
- [ ] `X-Policy-Reset-Flow` (앱 정책 변경 시 초기화 + 재인증) 는 BE에도 배포돼 있어야 동작합니다.

---

## 7. 자주 겪는 문제

| 증상 | 원인 | 해결 |
|---|---|---|
| `... 시크릿이 비어 있습니다` | 시크릿 이름 오타 또는 미등록 | §3 표의 이름과 똑같이 등록 (대소문자 구분) |
| `ANDROID_KEYSTORE_BASE64 은(는) base64 값이어야 합니다` | 파일 경로나 평문을 넣음 | §3.3 명령으로 base64로 만들어 붙여넣기 |
| `키스토어를 찾을 수 없습니다` | `key.properties` 의 `storeFile` 값이 다름 | `storeFile=upload-keystore.jks` 로 수정 |
| Android `SigningConfig ... keystore` / 서명 오류 | 키스토어 비밀번호·alias 불일치 | `ANDROID_KEY_PROPERTIES` 값 확인 |
| Android `File google-services.json is missing` | 시크릿 누락/빈 값 | `GOOGLE_SERVICES_JSON` 등록 |
| Play Console 이 versionCode 가 낮다고 거절 | 이전보다 작은 build_number | `build_number` 를 이전보다 크게 입력 (예: 35, 36…) |
| iOS `배포용 프로파일이 부족합니다` | 위젯 프로파일 누락 | 두 `.mobileprovision` 을 함께 zip 해서 `IOS_PROVISION_PROFILE_BASE64` 에 넣거나 `IOS_PROVISION_PROFILE_WIDGET_BASE64` 등록 |
| iOS `No signing certificate "iOS Distribution" found` / 프로파일과 인증서 불일치 | `.p12` 와 프로파일이 다른 인증서로 만들어짐 | 같은 배포 인증서로 프로파일 2개를 다시 생성 |
| iOS `Provisioning profile doesn't include the ... entitlement` | App Group capability 누락 | 두 App ID에 `group.com.lawding.annualleavecalculator` App Group 켜기 → 프로파일 재발급 |
| iOS export 단계 `Invalid value for method` | Xcode 버전에 따라 값이 다름 | `.github/workflows/ios-testflight.yml` 의 `ExportOptions.plist` 생성 부분에서 `app-store-connect` → `app-store` 로 변경 |
| TestFlight 에 빌드가 안 보임 | 처리 중(5~30분) 또는 이메일로 온 검증 오류 | App Store Connect → TestFlight 확인, Apple 이 보낸 `ITMS-…` 메일 확인 |
| iOS 빌드가 `CODE_SIGN` 에러로 오래 걸림 | CocoaPods 첫 설치 | 정상입니다. 첫 실행은 20~45분 정도 걸릴 수 있습니다. |
| `flutter analyze` 만 실패 | 새 warning/error | 워크플로 로그의 파일·줄 확인 후 수정 |

---

## 8. 버전 올리기 · 배포 후 할 일

1. **버전 올리기** — `lawding_flutter/pubspec.yaml` 의 `version` (예: `1.5.0+35`). 워크플로 입력값으로 덮어쓸 수도 있지만, 스토어·문서와 맞추려면 pubspec도 함께 올립니다.
2. **스토어 제출**
   - Android: Play Console 내부 테스트 → 프로덕션 (심사)
   - iOS: TestFlight 확인 → App Store Connect에서 **심사 제출** (스크린샷·릴리스 노트는 웹 콘솔에서)
3. **관리자 앱 버전 등록** — 배포 후 `www.lawding.net/admin` → 「앱 버전」 탭에 iOS/Android 새 버전과 강제 업데이트 여부를 등록합니다.
4. **배포 후 리마인더 — `rollover` 자동 `A` 제거**
   - 현재 BE 배치(`rollover`, 매일 00:05)는 연차(`A`, `BATCH`)를 **자동 생성**합니다.
   - 새 앱의 「연차 도래 확인·입력 팝업」은 이미 만들어진 행을 확정(`confirm`)하는 구조라서, **스토어에 새 앱이 모두 배포된 것을 확인한 뒤에만** BE의 rollover 자동 `A` 생성을 제거해야 합니다(그 전에 끄면 신규 연차가 생기지 않아 사용자가 입력할 행이 없어집니다).
   - 제거 시에는 앱에서 도래 연차를 직접 만드는 API(예: `POST …/leave-yearly-balance/accruals/annual` 또는 `PUT …/reset`의 `initialAccruals` 재사용)가 함께 필요합니다 — 별도 작업으로 진행하세요.
5. **정리** — 시크릿이 바뀌었거나 노출됐다면 해당 키·인증서를 폐기하고 새로 등록합니다. (특히 `.p8` 은 재다운로드 불가이므로 분실 시 새 키 생성)

---

## 9. 워크플로 파일 요약 (유지보수용)

- `flutter-ci.yml` — `ubuntu-latest`, Flutter `3.41.x`(`subosito/flutter-action@v2`), `working-directory: lawding_flutter`, `.env` 더미(`BASE_URL=https://api.lawding.net`) 생성 → `flutter pub get` → `flutter analyze --no-fatal-infos` → `flutter test`. `push(main, feat/**)`·`pull_request(main)`·수동 실행.
- `android-release.yml` — `ubuntu-latest`, JDK 17, 시크릿 4개 복원 → `flutter build apk --release` + `flutter build appbundle --release` (입력값으로 `--build-name/--build-number` 덮어쓰기) → Artifacts(APK·AAB·mapping) 업로드. Play 업로드 단계는 주석.
- `ios-testflight.yml` — `macos-latest`, 시크릿 복원(.env·plist·p8) → 임시 키체인에 `.p12` import → 프로파일 2개 설치 → 러너에서만 Xcode 프로젝트 수동 서명 패치 + 위젯 버전 동기화 → ExportOptions.plist 생성 → `flutter build ipa --release --export-options-plist=…` → IPA Artifact → `xcrun altool --upload-app`(실패 시 `xcodebuild -exportArchive destination=upload` 재시도).

import 'package:flutter/material.dart';

/// 웹 연차 캘린더(`www.lawding.net/calendar`) 디자인 토큰을 Flutter 로 1:1 이식한 값.
///
/// 기준 소스: 웹 FE `src/index.css`(`:root` CSS 변수·`.ld-card`·`.ld-gradient`·`.ld-cta`)와
/// `pages/CalendarPage/components/ui.tsx`(모달·확인 모달·스위치·토스트 수치).
/// 화면마다 색·간격을 따로 적지 말고 이 파일의 토큰만 쓴다.
class WebColors {
  WebColors._();

  // ── 브랜드 (LawDing 블루) ─────────────────────────────────────────────
  /// `--brand-deep` 주 브랜드 — CTA·활성·강조 글자
  static const Color brandDeep = Color(0xFF0057B8);

  /// CTA hover/눌림 배경 (`hover:bg-[#00489a]`)
  static const Color brandDeepPressed = Color(0xFF00489A);

  /// `--brand-sky` 밝은 브랜드 — 아이콘·라벨
  static const Color brandSky = Color(0xFF0081E5);

  /// `--brand-soft` 연파랑 배경 — 선택 칸·배지·안내 박스
  static const Color brandSoft = Color(0xFFEBF5FF);

  /// `--brand-line` 연파랑 테두리
  static const Color brandLine = Color(0xFFD7E9FF);

  /// 포커스 링 강조 블루(대시보드 `focus-visible:ring-[#0064FF]/40`)
  static const Color brandAccent = Color(0xFF0064FF);

  // ── 글자 ─────────────────────────────────────────────────────────────
  /// `--ink` 본문 진한 글자
  static const Color ink = Color(0xFF191F28);

  /// 보조 진한 글자 (`#333D4B`) — 헤더 버튼·날짜 숫자
  static const Color inkSoft = Color(0xFF333D4B);

  /// 회색 글자 (`#4E5968`) — 비활성 탭·보조 버튼
  static const Color gray = Color(0xFF4E5968);

  /// `--muted` 보조 글자
  static const Color muted = Color(0xFF6B7684);

  /// 밝은 회색 글자 (`#8B95A1`) — 요일 머리·비활성 아이콘
  static const Color mutedLight = Color(0xFF8B95A1);

  /// 이번 달이 아닌 날짜 (`#BCC4CE`)
  static const Color disabledText = Color(0xFFBCC4CE);

  // ── 배경·면 ──────────────────────────────────────────────────────────
  /// `--surface` 카드·모달 배경
  static const Color surface = Color(0xFFFFFFFF);

  /// `--page` 페이지 배경
  static const Color page = Color(0xFFF6F8FB);

  /// 입력·회색 박스 배경 (`#F7F9FC`)
  static const Color field = Color(0xFFF7F9FC);

  /// 세그먼트 트랙·칩 배경 (`#F2F4F6`)
  static const Color chipBg = Color(0xFFF2F4F6);

  /// 달력 칸 hover (`#F5F8FC`)
  static const Color cellHover = Color(0xFFF5F8FC);

  /// 이번 달이 아닌 칸 (`#FAFBFD`)
  static const Color cellOutOfMonth = Color(0xFFFAFBFD);

  /// 선택한 날짜 칸 — 면 채움만, 테두리·링 없음 (`#E1EFFF`)
  static const Color selectedDate = Color(0xFFE1EFFF);

  // ── 선 ───────────────────────────────────────────────────────────────
  /// `--line` 기본 테두리
  static const Color line = Color(0xFFE5E8EB);

  /// 모달 헤더·푸터 구분선 (`#EEF1F4`)
  static const Color divider = Color(0xFFEEF1F4);

  // ── 상태 ─────────────────────────────────────────────────────────────
  /// 위험·삭제·확인 빨강 (`#E5484D`)
  static const Color danger = Color(0xFFE5484D);

  /// 위험 버튼 hover (`#D13C41`)
  static const Color dangerPressed = Color(0xFFD13C41);

  /// 오류 배너 배경 (`#FFF5F5`)
  static const Color dangerBg = Color(0xFFFFF5F5);

  /// 오류 배너 테두리 (`#FFD5D8`)
  static const Color dangerBorder = Color(0xFFFFD5D8);

  /// 오류 배너 글자 (`#C02A30`)
  static const Color dangerText = Color(0xFFC02A30);

  /// 경고 배너 배경 (`#FFF8E8`)
  static const Color amberBg = Color(0xFFFFF8E8);

  /// 경고 배너 테두리 (`#FFE0A8`)
  static const Color amberBorder = Color(0xFFFFE0A8);

  /// 경고 배너 글자 (`#8A5300`)
  static const Color amberText = Color(0xFF8A5300);

  /// 경고 배너 아이콘 (`#B26A00`)
  static const Color amberIcon = Color(0xFFB26A00);

  /// 성공 배지 배경 (`#E7F8EF`)
  static const Color successBg = Color(0xFFE7F8EF);

  /// 성공 배지 테두리 (`#BDEBD3`)
  static const Color successBorder = Color(0xFFBDEBD3);

  /// 성공 배지 글자 (`#0B7A48`)
  static const Color successText = Color(0xFF0B7A48);

  /// 스위치 꺼짐 트랙 (`#D5DAE1`)
  static const Color switchOff = Color(0xFFD5DAE1);

  // ── 달력 ─────────────────────────────────────────────────────────────
  /// 일요일·공휴일 (`#E5484D`)
  static const Color sunday = Color(0xFFE5484D);

  /// 토요일 (`#3B82F6`)
  static const Color saturday = Color(0xFF3B82F6);

  /// 요일 머리 평일 (`#8B95A1`)
  static const Color weekdayHeader = Color(0xFF8B95A1);

  /// 월차 그룹 포인트 (`#2E90FA`)
  static const Color monthlyAccent = Color(0xFF2E90FA);

  // ── 토스트 ───────────────────────────────────────────────────────────
  /// 토스트 배경 (`#191F28`)
  static const Color toastBg = Color(0xFF191F28);

  /// 토스트 성공 아이콘 (`#6EE7B7`)
  static const Color toastSuccess = Color(0xFF6EE7B7);

  /// 토스트 오류 아이콘 (`#FDA4AF`)
  static const Color toastError = Color(0xFFFDA4AF);

  /// 토스트 정보 아이콘 (`#7DD3FC`)
  static const Color toastInfo = Color(0xFF7DD3FC);

  // ── 딤(모달 바깥) ─────────────────────────────────────────────────────
  /// 모달 딤 — `#0B1B33` 45%
  static const Color barrier = Color(0x730B1B33);

  /// 모달 딤 블러 시그마 (`backdrop-blur-[2px]`)
  static const double barrierBlurSigma = 2;
}

/// 웹 타이포그래피 — Pretendard 크기·굵기·자간 근사치.
class WebTypography {
  WebTypography._();

  static const String fontFamily = 'Pretendard';

  static FontWeight _weight(int weight) {
    switch (weight) {
      case 100:
        return FontWeight.w100;
      case 200:
        return FontWeight.w200;
      case 300:
        return FontWeight.w300;
      case 400:
        return FontWeight.w400;
      case 500:
        return FontWeight.w500;
      case 600:
        return FontWeight.w600;
      case 700:
        return FontWeight.w700;
      case 800:
        return FontWeight.w800;
      case 900:
        return FontWeight.w900;
      default:
        return FontWeight.w400;
    }
  }

  /// 임의 크기·굵기 텍스트 스타일
  static TextStyle text({
    required double size,
    required int weight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: _weight(weight),
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  /// 모달 제목 — 16/800, 자간 -0.02em
  static TextStyle modalTitle({Color? color}) => text(
    size: 16,
    weight: 800,
    color: color ?? WebColors.ink,
    letterSpacing: -0.32,
  );

  /// 확인 모달 제목 — 17/800, 자간 -0.02em
  static TextStyle confirmTitle({Color? color}) => text(
    size: 17,
    weight: 800,
    color: color ?? WebColors.ink,
    letterSpacing: -0.34,
  );

  /// 페이지 대제목 — 24/900 (웹 20~26/900)
  static TextStyle pageTitle({Color? color}) => text(
    size: 24,
    weight: 900,
    color: color ?? WebColors.ink,
    letterSpacing: -0.5,
  );

  /// 카드 제목 — 13.5/800
  static TextStyle cardTitle({Color? color}) => text(
    size: 13.5,
    weight: 800,
    color: color ?? WebColors.ink,
    letterSpacing: -0.2,
  );

  /// 섹션 제목 — 13/800
  static TextStyle sectionTitle({Color? color}) => text(
    size: 13,
    weight: 800,
    color: color ?? WebColors.ink,
    letterSpacing: -0.2,
  );

  /// 본문 — 13/500
  static TextStyle body({Color? color}) =>
      text(size: 13, weight: 500, color: color ?? WebColors.ink, height: 1.5);

  /// 강조 본문 — 13/700
  static TextStyle bodyStrong({Color? color}) =>
      text(size: 13, weight: 700, color: color ?? WebColors.ink, height: 1.45);

  /// 확인 모달 메시지 — 13.5/400, 넓은 줄간격
  static TextStyle dialogMessage({Color? color}) => text(
    size: 13.5,
    weight: 400,
    color: color ?? WebColors.muted,
    height: 1.6,
  );

  /// 캡션 — 11.5/600
  static TextStyle caption({Color? color}) => text(
    size: 11.5,
    weight: 600,
    color: color ?? WebColors.muted,
    height: 1.4,
  );

  /// 칩 글자 — 11/700
  static TextStyle chip({Color? color}) =>
      text(size: 11, weight: 700, color: color ?? WebColors.ink, height: 1.2);

  /// 버튼 글자 — 14/700
  static TextStyle button({Color? color}) =>
      text(size: 14, weight: 700, color: color ?? Colors.white);

  /// 헤더 브랜드 로고 — 19/800, 자간 -0.03em
  static TextStyle brandLogo({Color? color}) => text(
    size: 19,
    weight: 800,
    color: color ?? WebColors.ink,
    letterSpacing: -0.57,
  );

  /// 헤더 배지 pill — 11/800
  static TextStyle pill({Color? color}) =>
      text(size: 11, weight: 800, color: color ?? WebColors.brandDeep);

  /// 헤더 버튼 — 12.5/700
  static TextStyle headerButton({Color? color}) =>
      text(size: 12.5, weight: 700, color: color ?? WebColors.inkSoft);

  /// 탭 라벨 — 13/700(PC 필), 11/800(모바일 하단)
  static TextStyle tabLabel({Color? color, bool compact = false}) => compact
      ? text(
          size: 11,
          weight: 800,
          color: color ?? WebColors.mutedLight,
          height: 1.0,
        )
      : text(size: 13, weight: 700, color: color ?? WebColors.gray);

  /// 토스트 글자 — 13/600
  static TextStyle toast({Color? color}) =>
      text(size: 13, weight: 600, color: color ?? Colors.white, height: 1.3);

  /// 큰 숫자(히어로) — 32/900
  static TextStyle heroNumber({Color? color}) => text(
    size: 32,
    weight: 900,
    color: color ?? WebColors.brandDeep,
    letterSpacing: -0.6,
  );
}

/// 모서리 반경 — 웹 radius 토큰
class WebRadius {
  WebRadius._();

  /// `.ld-card`·모달 패널 — 28
  static const double card = 28;
  static const double modal = 28;

  /// 카드 내부 큰 요소·버튼 — 16
  static const double control = 16;

  /// 이벤트 카드·날짜 칸 — 16
  static const double eventCard = 16;
  static const double dayCell = 16;

  /// 일반 입력·작은 배지 — 12
  static const double small = 12;

  /// 칩·막대 바 — 6
  static const double chip = 6;

  /// pill(둥근 전체)
  static const double pill = 999;

  static const Radius r28 = Radius.circular(card);
  static const Radius r16 = Radius.circular(control);
  static const Radius r6 = Radius.circular(chip);
}

/// 간격 — 4px 그리드(Tailwind 스케일)
class WebSpacing {
  WebSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double section = 40;

  /// 페이지 좌우 여백 (`px-4` 모바일)
  static const double pageH = 16;

  /// 모달 좌우 여백 (`px-5` 모바일)
  static const double modalH = 20;

  /// 카드 안쪽 여백
  static const double cardPadding = 20;
}

/// 그림자 — 웹 box-shadow 값
class WebShadows {
  WebShadows._();

  /// `.ld-card` — `0 12px 32px rgba(15,23,42,.06)`
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 32, offset: Offset(0, 12)),
  ];

  /// 모달 패널 — `0 24px 60px rgba(11,27,51,.28)`
  static const List<BoxShadow> modal = [
    BoxShadow(color: Color(0x470B1B33), blurRadius: 60, offset: Offset(0, 24)),
  ];

  /// 토스트 — `0 12px 30px rgba(11,27,51,.35)`
  static const List<BoxShadow> toast = [
    BoxShadow(color: Color(0x590B1B33), blurRadius: 30, offset: Offset(0, 12)),
  ];

  /// `.ld-cta` — `0 8px 20px rgba(0,87,184,.25)`
  static const List<BoxShadow> cta = [
    BoxShadow(color: Color(0x400057B8), blurRadius: 20, offset: Offset(0, 8)),
  ];

  /// 스위치 thumb — `0 2px 6px rgba(15,23,42,.18)`
  static const List<BoxShadow> thumb = [
    BoxShadow(color: Color(0x2E0F172A), blurRadius: 6, offset: Offset(0, 2)),
  ];

  /// 활성 탭 pill — `0 2px 8px rgba(15,23,42,.08)`
  static const List<BoxShadow> pill = [
    BoxShadow(color: Color(0x140F172A), blurRadius: 8, offset: Offset(0, 2)),
  ];
}

/// 그라데이션 — `.ld-gradient`/`.ld-cta`: `linear-gradient(135deg,#0057B8,#0081E5)`
class WebGradients {
  WebGradients._();

  static const LinearGradient brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [WebColors.brandDeep, WebColors.brandSky],
  );
}

/// 애니메이션 시간
class WebDurations {
  WebDurations._();

  /// `.ld-fade-up` 등장 — 200ms(fast) / 웹 280ms
  static const Duration fadeUp = Duration(milliseconds: 220);
  static const Duration switchToggle = Duration(milliseconds: 200);
  static const Duration toastVisible = Duration(milliseconds: 3200);
}

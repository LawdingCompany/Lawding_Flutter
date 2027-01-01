import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';
import 'web_spinner.dart';

/// 로그인 제공자 이름 (웹 `PROVIDER_NAME`)
const Map<String, String> providerNames = {
  'kakao': '카카오',
  'google': 'Google',
  'apple': 'Apple',
};

/// provider 문자열 정규화 — kakao · google · apple (그 외 null)
String? normalizeProvider(String? provider) {
  final key = (provider ?? '').trim().toLowerCase();
  if (key == 'kakao' || key == 'google' || key == 'apple') return key;
  return null;
}

/// 표시용 제공자 이름 — 알 수 없는 값이면 원래 값을 그대로 돌려준다.
String providerDisplayName(String? provider) {
  final key = normalizeProvider(provider);
  if (key != null) return providerNames[key]!;
  return (provider ?? '').trim();
}

/// 로그인 방식 브랜드 아이콘 배지 — 카카오(노랑 말풍선) · Google(흰 배지) · Apple(검정 배경)
class ProviderBadge extends StatelessWidget {
  final String? provider;
  final double size;

  const ProviderBadge({super.key, required this.provider, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final key = normalizeProvider(provider);
    if (key == null) return const SizedBox.shrink();
    final (Color bg, Color fg, Widget glyph) = switch (key) {
      'kakao' => (
        const Color(0xFFFEE500),
        const Color(0xFF191600),
        Icon(Icons.chat_bubble_rounded, size: size * 0.56, color: const Color(0xFF191600)),
      ),
      'google' => (
        Colors.white,
        const Color(0xFF4285F4),
        Text(
          'G',
          style: WebTypography.text(
            size: size * 0.58,
            weight: 900,
            color: const Color(0xFF4285F4),
            height: 1.0,
          ),
        ),
      ),
      _ => (
        const Color(0xFF191F28),
        Colors.white,
        Icon(Icons.apple, size: size * 0.6, color: Colors.white),
      ),
    };
    return Semantics(
      image: true,
      label: '${providerNames[key]} 로그인',
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: key == 'google'
              ? Border.all(color: const Color(0xFFE5E8EB))
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: glyph,
      ),
    );
  }
}

/// 프로필·계정 영역용 로그인 방식 태그 — 배지 + "카카오 계정"
class ProviderTag extends StatelessWidget {
  final String? provider;

  const ProviderTag({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final key = normalizeProvider(provider);
    if (key == null) {
      final raw = (provider ?? '').trim();
      if (raw.isEmpty) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(WebRadius.pill),
          border: Border.all(color: WebColors.line),
        ),
        child: Text(
          '$raw 계정',
          style: WebTypography.text(
            size: 11.5,
            weight: 800,
            color: WebColors.gray,
            height: 1.0,
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(WebRadius.pill),
        border: Border.all(color: WebColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ProviderBadge(provider: key, size: 22),
          const SizedBox(width: 6),
          Text(
            '${providerNames[key]} 계정',
            style: WebTypography.text(
              size: 11.5,
              weight: 800,
              color: WebColors.gray,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

/// 소셜 재인증용 브랜드 버튼 — 카카오(#FEE500) · Google(흰 배경·#DADCE0 테두리) · Apple(#000000)
class ProviderBrandButton extends StatelessWidget {
  final String? provider;
  final String? displayName;
  final bool busy;
  final VoidCallback onTap;

  const ProviderBrandButton({
    super.key,
    required this.provider,
    this.displayName,
    this.busy = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final key = normalizeProvider(provider);
    final name = key != null
        ? providerNames[key]!
        : ((displayName ?? provider ?? '').trim().isEmpty
              ? '소셜'
              : (displayName ?? provider ?? '').trim());
    final label = '$name로 인증';
    final (Color bg, Color fg, Border? border, Widget? icon, Color spinnerArc, Color spinnerTrack) =
        switch (key) {
      'kakao' => (
        const Color(0xFFFEE500),
        const Color(0xD9000000),
        null,
        const Icon(Icons.chat_bubble_rounded, size: 18, color: Color(0xD9000000)),
        const Color(0xDD000000),
        const Color(0x33000000),
      ),
      'google' => (
        Colors.white,
        const Color(0xFF1F1F1F),
        Border.all(color: const Color(0xFFDADCE0)),
        Text(
          'G',
          style: WebTypography.text(
            size: 17,
            weight: 900,
            color: const Color(0xFF4285F4),
            height: 1.0,
          ),
        ),
        const Color(0xFF1F1F1F),
        const Color(0xFFDADCE0),
      ),
      'apple' => (
        Colors.black,
        Colors.white,
        null,
        const Icon(Icons.apple, size: 19, color: Colors.white),
        Colors.white,
        const Color(0x4DFFFFFF),
      ),
      _ => (
        Colors.white,
        WebColors.inkSoft,
        Border.all(color: WebColors.line),
        null,
        WebColors.brandDeep,
        WebColors.line,
      ),
    };
    return Semantics(
      button: true,
      label: label,
      child: Opacity(
        opacity: busy ? 0.7 : 1,
        child: InkWell(
          key: const ValueKey('reauth-provider-button'),
          onTap: busy ? null : onTap,
          borderRadius: BorderRadius.circular(WebRadius.small),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(WebRadius.small),
              border: border,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  WebSpinner(
                    size: 16,
                    trackColor: spinnerTrack,
                    arcColor: spinnerArc,
                  )
                else if (icon != null)
                  icon,
                if (busy || icon != null) const SizedBox(width: 6),
                Text(
                  busy ? '이동 중…' : label,
                  style: WebTypography.text(
                    size: 13,
                    weight: 700,
                    color: fg,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 프로필 기본 아바타 — 중립 인물 일러스트(연파랑 원 + 사람 실루엣)
class DefaultAvatar extends StatelessWidget {
  final double size;

  const DefaultAvatar({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: WebColors.brandSoft,
        shape: BoxShape.circle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            top: size * 0.16,
            child: Container(
              width: size * 0.34,
              height: size * 0.34,
              decoration: const BoxDecoration(
                color: Color(0xFFBBD5FB),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            bottom: -size * 0.12,
            child: Container(
              width: size * 0.72,
              height: size * 0.52,
              decoration: const BoxDecoration(
                color: Color(0xFFBBD5FB),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(999),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

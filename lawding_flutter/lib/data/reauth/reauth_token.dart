import 'dart:convert';

/// 서버가 발급한 재인증 확인 토큰(JWT)의 payload 중 화면이 쓰는 값.
///
/// 서명 검증은 서버가 한다 — 앱은 만료 시각 안내와 "이 사용자의 재인증 토큰인지" 확인용으로만 읽는다.
class ReauthTokenPayload {
  final String? sub;
  final int? exp;
  final String? jti;
  final String? tokenType;

  const ReauthTokenPayload({this.sub, this.exp, this.jti, this.tokenType});
}

/// JWT payload(base64url) 디코드 — 형식이 아니면 null
ReauthTokenPayload? decodeJwtPayload(String? token) {
  if (token == null || token.isEmpty) return null;
  try {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    var base64 = parts[1].replaceAll('-', '+').replaceAll('_', '/');
    final pad = (4 - base64.length % 4) % 4;
    base64 = base64 + ('=' * pad);
    final decoded = utf8.decode(base64Decode(base64));
    final json = jsonDecode(decoded);
    if (json is! Map<String, dynamic>) return null;
    return ReauthTokenPayload(
      sub: json['sub']?.toString(),
      exp: (json['exp'] as num?)?.toInt(),
      jti: json['jti']?.toString(),
      tokenType: json['tokenType']?.toString(),
    );
  } catch (_) {
    return null;
  }
}

/// 재인증 확인 토큰이 이 사용자에게 발급된 REAUTH 토큰이고 아직 유효시간 안인지
bool isReauthTokenValidFor(
  String? token,
  int? userId, {
  DateTime? now,
}) {
  if (token == null || token.isEmpty || userId == null) return false;
  final payload = decodeJwtPayload(token);
  if (payload == null || payload.tokenType != 'REAUTH') return false;
  if (payload.sub != userId.toString()) return false;
  final exp = payload.exp;
  if (exp == null) return false;
  final current = now ?? DateTime.now();
  return exp * 1000 > current.millisecondsSinceEpoch;
}

/// 재인증 확인 토큰의 남은 유효시간(분, 올림). 알 수 없으면 null
int? reauthRemainingMinutes(String? token, {DateTime? now}) {
  if (token == null || token.isEmpty) return null;
  final payload = decodeJwtPayload(token);
  final exp = payload?.exp;
  if (exp == null) return null;
  final current = now ?? DateTime.now();
  final remainingMs = exp * 1000 - current.millisecondsSinceEpoch;
  if (remainingMs <= 0) return 0;
  return (remainingMs / 60000).ceil();
}

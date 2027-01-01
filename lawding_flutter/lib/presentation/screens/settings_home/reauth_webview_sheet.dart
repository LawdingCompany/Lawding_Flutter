import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../shared/theme/web_tokens.dart';

/// 소셜 재인증 결과 — 웹 `policyReauth.ts` 의 ReauthResult 와 같은 구분
enum ReauthStatus { success, mismatch, error, cancelled }

class ReauthResult {
  final ReauthStatus status;
  final String? token;

  const ReauthResult.success(this.token) : status = ReauthStatus.success;
  const ReauthResult.mismatch() : status = ReauthStatus.mismatch, token = null;
  const ReauthResult.error() : status = ReauthStatus.error, token = null;
  const ReauthResult.cancelled() : status = ReauthStatus.cancelled, token = null;
}

/// 재인증 콜백 주소 — BE `OAuth2SuccessHandler.redirectReauthResult` 와 동일
const String reauthCallbackPrefix = 'https://www.lawding.net/calendar/oauth';

/// 재인증 결과 URL 해석 — `?reauth=success#reauthToken=…` / `?reauth=mismatch`
ReauthResult parseReauthCallbackUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return const ReauthResult.error();
  final reauth = uri.queryParameters['reauth'];
  if (reauth == 'mismatch') return const ReauthResult.mismatch();
  if (reauth == 'success') {
    String? token;
    final fragment = uri.fragment;
    if (fragment.isNotEmpty) {
      for (final part in fragment.split('&')) {
        final eq = part.indexOf('=');
        if (eq <= 0) continue;
        final key = part.substring(0, eq);
        if (key == 'reauthToken') {
          token = Uri.decodeComponent(part.substring(eq + 1));
          break;
        }
      }
    }
    if (token != null && token.isNotEmpty) {
      return ReauthResult.success(token);
    }
    return const ReauthResult.error();
  }
  return const ReauthResult.error();
}

/// `webview_flutter` 기반 소셜 재인증 화면 (설계 §5.6 R1 · BE 무변경).
///
/// `GET {BASE}/v1/oauth2/authorization/{provider}?client=web&reauth=1&uid={userId}` 를 WebView 로 열고,
/// `https://www.lawding.net/calendar/oauth?...` 로 이동하는 순간 URL 조각(`#reauthToken=…`)을 가로채
/// 닫으면서 토큰을 돌려준다.
///
/// ⚠ 실제 카카오·Google·Apple 로그인 완주와 조각 전달은 실기기에서 확인해야 한다(설계 §8 R1).
class ReauthWebViewSheet extends StatefulWidget {
  final String url;

  const ReauthWebViewSheet({super.key, required this.url});

  static Future<ReauthResult> show(BuildContext context, String url) async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<ReauthResult>(
        fullscreenDialog: true,
        builder: (_) => ReauthWebViewSheet(url: url),
      ),
    );
    return result ?? const ReauthResult.cancelled();
  }

  @override
  State<ReauthWebViewSheet> createState() => _ReauthWebViewSheetState();
}

class _ReauthWebViewSheetState extends State<ReauthWebViewSheet> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onNavigationRequest: (request) {
            if (_tryHandle(request.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  /// 재인증 콜백 주소면 결과를 해석해 화면을 닫는다
  bool _tryHandle(String url) {
    if (_finished) return true;
    if (!url.startsWith(reauthCallbackPrefix)) return false;
    _finished = true;
    final result = parseReauthCallbackUrl(url);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          '소셜 재인증',
          style: WebTypography.text(
            size: 16,
            weight: 800,
            color: WebColors.ink,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: WebColors.ink),
          onPressed: () => Navigator.of(context).pop(const ReauthResult.cancelled()),
        ),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}

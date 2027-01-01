import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/web_tokens.dart';

/// 토스트 톤 — 성공(초록 체크)·오류(빨간 경고)·정보(하늘색 안내)
enum WebToastTone { success, error, info }

class _ToastData {
  final int id;
  final String message;
  final WebToastTone tone;

  const _ToastData({
    required this.id,
    required this.message,
    required this.tone,
  });
}

/// 웹 `components/ui.tsx` 의 `Toast` 1:1 이식.
///
/// · 하단 가운데(모바일 bottom 96px + 안전영역 / 넓은 화면 bottom 32px)
/// · `#191F28` 배경·흰 글자 13/600·radius 16·최대 3개·3.2초
/// · 좌측 아이콘: 성공 `#6EE7B7` / 오류 `#FDA4AF` / 정보 `#7DD3FC`
///
/// 사용: `WebToast.show(context, '저장했어요.')`, `WebToast.show(context, msg, tone: WebToastTone.error)`
class WebToast {
  WebToast._();

  static final WebToast _instance = WebToast._();

  OverlayEntry? _entry;
  OverlayState? _overlay;
  final ValueNotifier<List<_ToastData>> _toasts = ValueNotifier(const []);
  final Map<int, Timer> _timers = {};
  int _nextId = 1;

  static void show(
    BuildContext context,
    String message, {
    WebToastTone tone = WebToastTone.success,
  }) {
    _instance._show(context, message, tone);
  }

  /// 표시 중인 토스트를 모두 닫는다(화면 전환이나 테스트 정리용)
  static void dismissAll() {
    _instance._dismissAll();
  }

  void _show(BuildContext context, String message, WebToastTone tone) {
    final overlay = Overlay.of(context, rootOverlay: true);

    final id = _nextId++;
    final next = [
      ..._toasts.value,
      _ToastData(id: id, message: message, tone: tone),
    ];
    // 최대 3개 — 오래된 것부터 내린다
    while (next.length > 3) {
      final removed = next.removeAt(0);
      _timers.remove(removed.id)?.cancel();
    }
    _toasts.value = next;

    if (_entry == null || _overlay != overlay) {
      if (_entry != null && _entry!.mounted) {
        _entry!.remove();
      }
      _entry = OverlayEntry(builder: (_) => _WebToastHost(toasts: _toasts));
      overlay.insert(_entry!);
      _overlay = overlay;
    }

    _timers[id] = Timer(WebDurations.toastVisible, () {
      _timers.remove(id);
      final updated = _toasts.value.where((t) => t.id != id).toList();
      _toasts.value = updated;
      if (updated.isEmpty) _removeEntry();
    });
  }

  void _removeEntry() {
    if (_entry != null && _entry!.mounted) {
      _entry!.remove();
    }
    _entry = null;
    _overlay = null;
  }

  void _dismissAll() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    _toasts.value = const [];
    _removeEntry();
  }
}

class _WebToastHost extends StatelessWidget {
  final ValueNotifier<List<_ToastData>> toasts;

  const _WebToastHost({required this.toasts});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final wide = media.size.width >= 768;
    final bottom = (wide ? 32.0 : 96.0) + media.padding.bottom;

    return ValueListenableBuilder<List<_ToastData>>(
      valueListenable: toasts,
      builder: (context, items, _) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Positioned(
          left: 16,
          right: 16,
          bottom: bottom,
          child: IgnorePointer(
            ignoring: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _ToastBubble(key: ValueKey(item.id), data: item),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ToastBubble extends StatelessWidget {
  final _ToastData data;

  const _ToastBubble({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final (icon, iconColor) = switch (data.tone) {
      WebToastTone.success => (
        Icons.check_circle_rounded,
        WebColors.toastSuccess,
      ),
      WebToastTone.error => (Icons.error_rounded, WebColors.toastError),
      WebToastTone.info => (Icons.info_rounded, WebColors.toastInfo),
    };

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: WebDurations.fadeUp,
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 10),
          child: child,
        ),
      ),
      child: Semantics(
        liveRegion: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: WebColors.toastBg,
              borderRadius: BorderRadius.circular(WebRadius.control),
              boxShadow: WebShadows.toast,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(data.message, style: WebTypography.toast()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

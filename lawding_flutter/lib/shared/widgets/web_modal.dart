import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/web_tokens.dart';

/// 웹 `components/ui.tsx` 의 `Modal` 을 1:1 로 옮긴 공통 모달 프레임.
///
/// · 딤 `#0B1B33` 45% + blur 2
/// · 패널 흰색·radius 28·그림자, 최대 높이 92%(세로 스크롤)
/// · 헤더(제목 16/800 + X 닫기) · 본문 스크롤 · 푸터(위 구분선) 구조
/// · 바깥 클릭·X·뒤로가기(Esc)로 닫힘 — [dismissible] 이 false(저장 중 등)면 막는다
/// · 열릴 때 본문 스크롤 맨 위로, [scrollResetKey] 가 바뀌면 다시 맨 위로
///
/// 화면에 띄우려면 [showWebModal] 을 쓴다.
class WebModal extends StatefulWidget {
  final String? title;

  /// 제목 자리에 텍스트 대신 그릴 위젯(예: 일정 수 + 개수 배지) — [title] 보다 우선한다
  final Widget? titleWidget;
  final Widget? titleTrailing;
  final Widget child;
  final Widget? footer;
  final VoidCallback? onClose;
  final double maxWidth;
  final bool dismissible;
  final Object? scrollResetKey;
  final EdgeInsetsGeometry bodyPadding;

  const WebModal({
    super.key,
    this.title,
    this.titleWidget,
    this.titleTrailing,
    required this.child,
    this.footer,
    this.onClose,
    this.maxWidth = 460,
    this.dismissible = true,
    this.scrollResetKey,
    this.bodyPadding = const EdgeInsets.symmetric(
      horizontal: WebSpacing.modalH,
      vertical: WebSpacing.lg,
    ),
  });

  @override
  State<WebModal> createState() => _WebModalState();
}

class _WebModalState extends State<WebModal> {
  final ScrollController _scrollController = ScrollController();

  @override
  void didUpdateWidget(covariant WebModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollResetKey != widget.scrollResetKey) {
      _jumpToTop();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _jumpToTop() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = media.size.height * 0.92;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.maxWidth,
        maxHeight: maxHeight,
      ),
      child: Material(
        color: Colors.transparent,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.modal),
            boxShadow: WebShadows.modal,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(WebRadius.modal),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.title != null || widget.titleWidget != null)
                  _buildHeader(),
                Flexible(
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: widget.bodyPadding,
                    child: widget.child,
                  ),
                ),
                if (widget.footer != null) _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 10, 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: WebColors.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child:
                widget.titleWidget ??
                Text(
                  widget.title ?? '',
                  style: WebTypography.modalTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          ),
          if (widget.titleTrailing != null) widget.titleTrailing!,
          _ModalCloseButton(
            enabled: widget.dismissible,
            onTap: widget.dismissible ? widget.onClose : null,
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: WebSpacing.modalH,
        vertical: 14,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: WebColors.divider)),
        color: WebColors.surface,
      ),
      child: widget.footer,
    );
  }
}

class _ModalCloseButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback? onTap;

  const _ModalCloseButton({required this.enabled, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '닫기',
      enabled: enabled,
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            Icons.close_rounded,
            size: 18,
            color: enabled ? WebColors.mutedLight : WebColors.disabledText,
          ),
        ),
      ),
    );
  }
}

/// 딤·블러·가운데 정렬·등장 애니메이션·바깥 클릭/Esc 닫힘을 담당하는 공통 다이얼로그 프레임.
/// [showWebModal] 과 [showWebConfirmDialog] 가 함께 쓴다.
///
/// [panelBuilder] 가 패널(예: [WebModal])을 돌려주고, 받은 `handleClose` 로 닫는다.
/// [dismissible] 이 false 면 바깥 클릭·뒤로가기(Esc)로 닫히지 않는다.
/// [canDismiss] 가 있으면 바깥 클릭·뒤로가기·Esc 로 닫기 전에 매번 확인한다(저장 중 잠금 등).
Future<T?> showWebDialogFrame<T>({
  required BuildContext context,
  required String barrierLabel,
  required Widget Function(BuildContext dialogContext, VoidCallback handleClose)
  panelBuilder,
  bool dismissible = true,
  bool Function()? canDismiss,
  T? dismissResult,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierLabel: barrierLabel,
    barrierColor: Colors.transparent,
    transitionDuration: WebDurations.fadeUp,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      void handleClose() {
        if (!dismissible) return;
        if (canDismiss != null && !canDismiss()) return;
        Navigator.of(dialogContext).pop(dismissResult);
      }

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) handleClose();
        },
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): handleClose,
          },
          child: Focus(
            autofocus: true,
            child: Stack(
              children: [
                // 딤 + blur — 바깥을 누르면 닫힘(저장 중에는 막힘)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: handleClose,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: WebColors.barrierBlurSigma,
                        sigmaY: WebColors.barrierBlurSigma,
                      ),
                      child: const ColoredBox(color: WebColors.barrier),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: WebSpacing.pageH,
                        vertical: WebSpacing.xxl,
                      ),
                      child: Center(
                        child: panelBuilder(dialogContext, handleClose),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// [WebModal] 을 딤·블러·가운데 정렬·등장 애니메이션과 함께 띄운다.
///
/// [builder] 가 모달 본문을, [footerBuilder] 가 푸터를 만든다.
/// [dismissible] 이 false 면 바깥 클릭·X·뒤로가기로 닫히지 않는다(저장 중 잠금).
Future<T?> showWebModal<T>({
  required BuildContext context,
  String? title,
  Widget? titleTrailing,
  required WidgetBuilder builder,
  WidgetBuilder? footerBuilder,
  double maxWidth = 460,
  bool dismissible = true,
  Object? scrollResetKey,
  EdgeInsetsGeometry? bodyPadding,
}) {
  return showWebDialogFrame<T>(
    context: context,
    barrierLabel: title ?? '모달',
    dismissible: dismissible,
    panelBuilder: (dialogContext, handleClose) {
      return WebModal(
        title: title,
        titleTrailing: titleTrailing,
        maxWidth: maxWidth,
        dismissible: dismissible,
        scrollResetKey: scrollResetKey,
        bodyPadding:
            bodyPadding ??
            const EdgeInsets.symmetric(
              horizontal: WebSpacing.modalH,
              vertical: WebSpacing.lg,
            ),
        onClose: handleClose,
        footer: footerBuilder?.call(dialogContext),
        child: Builder(builder: builder),
      );
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../infrastructure/services/analytics_service.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../providers/providers.dart';
import '../calculator/calculator_screen.dart';
import '../dictionary/dictionary_screen.dart';
import '../feedback/feedback_screen.dart';

/// 웹 연차 캘린더와 동일한 3탭 — 캘린더 · 대시보드 · 설정.
///
/// [index] 는 `activeTabIndexProvider` 값과 같다(0 캘린더, 1 대시보드, 2 설정).
enum WebShellTab {
  calendar(0, '캘린더', Icons.calendar_today_rounded),
  dashboard(1, '대시보드', Icons.space_dashboard_rounded),
  settings(2, '설정', Icons.settings_rounded);

  const WebShellTab(this.tabIndex, this.label, this.icon);

  /// `activeTabIndexProvider` 값과 같은 탭 인덱스(0·1·2)
  final int tabIndex;
  final String label;
  final IconData icon;

  static WebShellTab fromIndex(int index) {
    for (final tab in values) {
      if (tab.tabIndex == index) return tab;
    }
    return calendar;
  }
}

/// D1 확정(웹과 동일한 3탭) 네비게이션 셸.
///
/// · 상단 헤더: LawDing 로고 + 「연차 캘린더」 배지 · 넓은 화면 가운데 3탭 pill ·
///   오른쪽 「피드백」「연차 사전(앱 고유)」「연차 계산기」 버튼 · 아바타(→ 설정 탭)
/// · 좁은 화면: 웹 모바일처럼 하단 3탭 바 (`캘린더 · 대시보드 · 설정`)
/// · 바깥 탭 전환은 `activeTabIndexProvider`(0/1/2) 로도 동작한다(딥링크·대시보드 링크 등).
///
/// 탭 안의 화면은 주입받는다 — Phase 1 에서는 기존 캘린더 게이트·대시보드·설정 화면을 그대로 꽂고,
/// Phase 2~4 에서 웹 1:1 화면으로 바꿔 끼운다.
class WebCalendarShell extends ConsumerStatefulWidget {
  final Widget calendarTab;
  final Widget dashboardTab;
  final Widget settingsTab;

  /// 상단 「피드백」 버튼 동작 — 없으면 기존 피드백 화면을 연다
  final VoidCallback? onOpenFeedback;

  /// 상단 「연차 계산기」 버튼 동작 — 없으면 기존 계산기 화면을 연다
  final VoidCallback? onOpenCalculator;

  /// 상단 「연차 사전」 버튼 동작 — 없으면 기존 사전 화면을 연다 (앱 고유 기능 유지)
  final VoidCallback? onOpenDictionary;

  /// 탭이 바뀔 때 알림(액션 활성화 시 캘린더 재조회 등)
  final ValueChanged<WebShellTab>? onTabChanged;

  final int initialTabIndex;

  const WebCalendarShell({
    super.key,
    required this.calendarTab,
    required this.dashboardTab,
    required this.settingsTab,
    this.onOpenFeedback,
    this.onOpenCalculator,
    this.onOpenDictionary,
    this.onTabChanged,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<WebCalendarShell> createState() => _WebCalendarShellState();
}

class _WebCalendarShellState extends ConsumerState<WebCalendarShell> {
  late WebShellTab _tab;

  @override
  void initState() {
    super.initState();
    final providerIndex = ref.read(activeTabIndexProvider);
    final start = providerIndex != 0 ? providerIndex : widget.initialTabIndex;
    _tab = WebShellTab.fromIndex(start);
  }

  void _selectTab(WebShellTab tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    if (ref.read(activeTabIndexProvider) != tab.tabIndex) {
      ref.read(activeTabIndexProvider.notifier).state = tab.tabIndex;
    }
    AnalyticsService().logTabChanged(index: tab.tabIndex, tabName: tab.label);
    widget.onTabChanged?.call(tab);
  }

  void _onExternalTabChanged(int next) {
    final tab = WebShellTab.fromIndex(next);
    if (tab == _tab) return;
    setState(() => _tab = tab);
    AnalyticsService().logTabChanged(index: tab.tabIndex, tabName: tab.label);
    widget.onTabChanged?.call(tab);
  }

  void _openFeedback(BuildContext context) {
    if (widget.onOpenFeedback != null) {
      widget.onOpenFeedback!();
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const FeedbackScreen()));
  }

  void _openCalculator(BuildContext context) {
    if (widget.onOpenCalculator != null) {
      widget.onOpenCalculator!();
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CalculatorScreen()));
  }

  void _openDictionary(BuildContext context) {
    if (widget.onOpenDictionary != null) {
      widget.onOpenDictionary!();
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DictionaryScreen()));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(activeTabIndexProvider, (_, next) {
      _onExternalTabChanged(next);
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final wide = width >= 768;
        return Scaffold(
          backgroundColor: WebColors.page,
          body: Column(
            children: [
              _buildHeader(context, width, wide),
              Expanded(
                child: IndexedStack(
                  index: _tab.tabIndex,
                  children: [
                    widget.calendarTab,
                    widget.dashboardTab,
                    widget.settingsTab,
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : _ShellBottomNav(active: _tab, onSelect: _selectTab),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, double width, bool wide) {
    final showLabels = width >= 430;
    final showDictionaryLabel = width >= 640;
    final showPill = width >= 460;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xD9FFFFFF), // white/85
        border: Border(
          bottom: BorderSide(color: WebColors.line.withValues(alpha: 0.8)),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 16),
            child: Row(
              children: [
                Text('LawDing', style: WebTypography.brandLogo()),
                if (showPill) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: WebColors.brandSoft,
                      borderRadius: BorderRadius.circular(WebRadius.pill),
                    ),
                    child: Text('연차 캘린더', style: WebTypography.pill()),
                  ),
                ],
                Expanded(
                  child: wide
                      ? Center(
                          child: _HeaderTabNav(
                            active: _tab,
                            onSelect: _selectTab,
                          ),
                        )
                      : const SizedBox(),
                ),
                _HeaderActionButton(
                  buttonKey: const ValueKey('shell-feedback'),
                  icon: Icons.forum_rounded,
                  label: '피드백',
                  showLabel: showLabels,
                  semanticLabel: '피드백 보내기',
                  onTap: () => _openFeedback(context),
                ),
                const SizedBox(width: 6),
                _HeaderActionButton(
                  buttonKey: const ValueKey('shell-dictionary'),
                  icon: Icons.menu_book_rounded,
                  label: '사전',
                  showLabel: showDictionaryLabel,
                  semanticLabel: '연차 사전',
                  onTap: () => _openDictionary(context),
                ),
                const SizedBox(width: 6),
                _HeaderActionButton(
                  buttonKey: const ValueKey('shell-calculator'),
                  icon: Icons.calculate_rounded,
                  label: showDictionaryLabel ? '연차 계산기' : '계산기',
                  showLabel: showLabels,
                  semanticLabel: '연차 계산기',
                  onTap: () => _openCalculator(context),
                ),
                const SizedBox(width: 8),
                _AvatarButton(
                  buttonKey: const ValueKey('shell-avatar'),
                  onTap: () => _selectTab(WebShellTab.settings),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 넓은 화면 헤더 가운데 3탭 pill — `#F2F4F6` 트랙 위 활성 탭만 흰 pill
class _HeaderTabNav extends StatelessWidget {
  final WebShellTab active;
  final ValueChanged<WebShellTab> onSelect;

  const _HeaderTabNav({required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: WebColors.chipBg,
        borderRadius: BorderRadius.circular(WebRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tab in WebShellTab.values)
            _HeaderTabButton(
              tab: tab,
              active: tab == active,
              onTap: () => onSelect(tab),
            ),
        ],
      ),
    );
  }
}

class _HeaderTabButton extends StatelessWidget {
  final WebShellTab tab;
  final bool active;
  final VoidCallback onTap;

  const _HeaderTabButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        key: ValueKey('shell-nav-${tab.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.pill),
        child: AnimatedContainer(
          duration: WebDurations.switchToggle,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? WebColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(WebRadius.pill),
            boxShadow: active ? WebShadows.pill : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tab.icon,
                size: 14,
                color: active ? WebColors.brandDeep : WebColors.gray,
              ),
              const SizedBox(width: 6),
              Text(
                tab.label,
                style: WebTypography.tabLabel(
                  color: active ? WebColors.brandDeep : WebColors.gray,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  final Key? buttonKey;
  final IconData icon;
  final String label;
  final bool showLabel;
  final String semanticLabel;
  final VoidCallback onTap;

  const _HeaderActionButton({
    this.buttonKey,
    required this.icon,
    required this.label,
    required this.showLabel,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.pill),
        child: Container(
          height: 40,
          width: showLabel ? null : 40,
          padding: EdgeInsets.symmetric(horizontal: showLabel ? 12 : 0),
          decoration: BoxDecoration(
            color: WebColors.surface,
            borderRadius: BorderRadius.circular(WebRadius.pill),
            border: Border.all(color: WebColors.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: WebColors.inkSoft),
              if (showLabel) ...[
                const SizedBox(width: 5),
                Text(label, style: WebTypography.headerButton()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarButton extends StatelessWidget {
  final Key? buttonKey;
  final VoidCallback onTap;

  const _AvatarButton({this.buttonKey, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '설정으로 이동',
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: WebColors.brandSoft,
            shape: BoxShape.circle,
            border: Border.all(color: WebColors.brandLine),
          ),
          child: const Icon(
            Icons.person_rounded,
            size: 20,
            color: WebColors.brandDeep,
          ),
        ),
      ),
    );
  }
}

/// 모바일 하단 3탭 바 — 웹 모바일 `nav` 와 같은 모양(높이 64, 활성 pill `--brand-soft`)
class _ShellBottomNav extends StatelessWidget {
  final WebShellTab active;
  final ValueChanged<WebShellTab> onSelect;

  const _ShellBottomNav({required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey('shell-bottom-nav'),
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF), // white/95
        border: Border(top: BorderSide(color: WebColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (final tab in WebShellTab.values)
                Expanded(
                  child: _BottomTabButton(
                    tab: tab,
                    active: tab == active,
                    onTap: () => onSelect(tab),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomTabButton extends StatelessWidget {
  final WebShellTab tab;
  final bool active;
  final VoidCallback onTap;

  const _BottomTabButton({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      child: InkWell(
        key: ValueKey('shell-tab-${tab.name}'),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: WebDurations.switchToggle,
              height: 32,
              width: 56,
              decoration: BoxDecoration(
                color: active ? WebColors.brandSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(WebRadius.pill),
              ),
              child: Icon(
                tab.icon,
                size: 18,
                color: active ? WebColors.brandDeep : WebColors.mutedLight,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tab.label,
              style: WebTypography.tabLabel(
                color: active ? WebColors.brandDeep : WebColors.mutedLight,
                compact: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

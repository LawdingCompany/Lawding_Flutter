import 'package:flutter/material.dart';

import '../../../domain/calendar/policy_form.dart';
import '../../../shared/theme/web_tokens.dart';
import '../../../shared/widgets/web_number_field.dart';
import '../onboarding/widgets/hire_date_field.dart';
import '../onboarding/widgets/work_pattern_editor.dart';

/// 빠른 선택 칩 — 100명까지만. 100명이 넘으면 직접 입력
const List<int> _companyChips = [5, 10, 30, 50, 100];

const Map<int, String> _basisLabel = {1: '입사일 기준', 2: '회계연도 기준'};

/// 연차 정책 변경 팝업 수정 화면의 입력 항목 전체 (웹 `PolicyEditFields.tsx` 1:1).
///
/// · 연차 정책 — 입사일, 연차 산정 기준(회계연도 기준이면 시작월), 상시 근로자 수
/// · 근무 요일·시간·휴게시간·연차 사용 단위(`WorkPatternEditor`)
/// · 총 연차·사용한 연차 입력칸은 없다(대시보드의 「연차일수 재설정」에서 조정)
class PolicyEditFields extends StatelessWidget {
  final PolicyFormState form;

  /// 상시 근로자 수 입력칸 문자열
  final String companyInput;
  final ValueChanged<String> onCompanyInputChange;
  final void Function(PolicyFormState Function(PolicyFormState) updater)
  onChangeForm;

  /// 입사일 최대 선택일(오늘)
  final DateTime today;

  const PolicyEditFields({
    super.key,
    required this.form,
    required this.companyInput,
    required this.onCompanyInputChange,
    required this.onChangeForm,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 연차 정책 — 입사일·산정 기준·회계연도 시작월·상시 근로자 수
        Text(
          '연차 정책',
          style: WebTypography.text(
            size: 13.5,
            weight: 800,
            color: WebColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        // 입사일
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '입사일',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.inkSoft,
              ),
            ),
            const SizedBox(height: 8),
            HireDateField(
              value: form.hireDate,
              maxDate: today,
              height: 48,
              onChange: (d) => onChangeForm(
                (prev) => d == null
                    ? prev.copyWith(clearHireDate: true)
                    : prev.copyWith(hireDate: d),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // 산정 기준
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '연차 산정 기준',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.inkSoft,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final basis in const [1, 2]) ...[
                  if (basis == 2) const SizedBox(width: 8),
                  Expanded(
                    child: _BasisButton(
                      buttonKey: ValueKey('policy-basis-$basis'),
                      label: _basisLabel[basis]!,
                      selected: form.basis == basis,
                      onTap: () => onChangeForm(
                        (prev) => prev.copyWith(basis: basis),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (form.basis == 2) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(WebRadius.control),
                  border: Border.all(color: WebColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '회계연도 시작월',
                      style: WebTypography.text(
                        size: 12,
                        weight: 800,
                        color: WebColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var row = 0; row < 2; row++) ...[
                      if (row > 0) const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < 6; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: _MonthButton(
                                buttonKey: ValueKey(
                                  'policy-fiscal-month-${row * 6 + i + 1}',
                                ),
                                month: row * 6 + i + 1,
                                selected: form.fiscalMonth == row * 6 + i + 1,
                                onTap: () => onChangeForm(
                                  (prev) => prev.copyWith(
                                    fiscalMonth: row * 6 + i + 1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        // 상시 근로자 수
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '상시 근로자 수',
              style: WebTypography.text(
                size: 12.5,
                weight: 800,
                color: WebColors.inkSoft,
              ),
            ),
            const SizedBox(height: 8),
            WebNumberField(
              value: companyInput,
              onChange: onCompanyInputChange,
              placeholder: '예: 30',
              suffix: '명',
              height: 48,
              semanticLabel: '상시 근로자 수',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in _companyChips)
                  _CompanyChip(
                    buttonKey: ValueKey('policy-company-chip-$n'),
                    label: '$n명${n == 5 ? ' 미만' : ''}',
                    selected: companyInput == '$n',
                    onTap: () => onCompanyInputChange('$n'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '100명이 넘거나 목록에 없는 수는 위 입력칸에 직접 입력해 주세요.',
              style: WebTypography.text(
                size: 11.5,
                weight: 500,
                color: WebColors.muted,
                height: 1.45,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(height: 1, color: WebColors.divider),
        const SizedBox(height: 16),
        // 근무 요일·시간·휴게시간·연차 사용 단위
        WorkPatternEditor(
          form: form,
          onChanged: (next) => onChangeForm((_) => next),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: WebColors.field,
            borderRadius: BorderRadius.circular(WebRadius.control),
          ),
          child: Text(
            '확인을 누르면 변경되는 항목을 다시 보여 줘요. [변경]을 누르면 정책이 저장되고, 다음 화면에서 대시보드의 「연차일수 재설정」으로 총 연차와 사용한 연차를 입력해요.',
            style: WebTypography.text(
              size: 11.5,
              weight: 500,
              color: WebColors.muted,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _BasisButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BasisButton({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.control),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? WebColors.brandSoft : Colors.white,
            borderRadius: BorderRadius.circular(WebRadius.control),
            border: Border.all(
              color: selected ? WebColors.brandDeep : WebColors.line,
            ),
            boxShadow: selected
                ? const [BoxShadow(color: Color(0x1A0057B8), spreadRadius: 3)]
                : null,
          ),
          child: Text(
            label,
            style: WebTypography.text(
              size: 13.5,
              weight: 800,
              color: selected ? WebColors.brandDeep : WebColors.gray,
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthButton extends StatelessWidget {
  final Key buttonKey;
  final int month;
  final bool selected;
  final VoidCallback onTap;

  const _MonthButton({
    required this.buttonKey,
    required this.month,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.small),
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? WebColors.brandDeep : WebColors.chipBg,
            borderRadius: BorderRadius.circular(WebRadius.small),
          ),
          child: Text(
            '$month월',
            maxLines: 1,
            style: WebTypography.text(
              size: 12.5,
              weight: 800,
              color: selected ? Colors.white : WebColors.gray,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompanyChip extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _CompanyChip({
    required this.buttonKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(WebRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? WebColors.brandSoft : Colors.white,
            borderRadius: BorderRadius.circular(WebRadius.pill),
            border: Border.all(
              color: selected ? WebColors.brandDeep : WebColors.line,
            ),
          ),
          child: Text(
            label,
            style: WebTypography.text(
              size: 12,
              weight: 700,
              color: selected ? WebColors.brandDeep : WebColors.gray,
            ),
          ),
        ),
      ),
    );
  }
}

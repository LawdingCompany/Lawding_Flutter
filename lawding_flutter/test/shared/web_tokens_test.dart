import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lawding_flutter/shared/theme/web_tokens.dart';

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

void main() {
  group('WebColors — 웹 index.css 변수와 동일', () {
    test('브랜드·글자·면·선 토큰', () {
      expect(_hex(WebColors.brandDeep), '#0057B8');
      expect(_hex(WebColors.brandSky), '#0081E5');
      expect(_hex(WebColors.brandSoft), '#EBF5FF');
      expect(_hex(WebColors.brandLine), '#D7E9FF');
      expect(_hex(WebColors.brandAccent), '#0064FF');
      expect(_hex(WebColors.ink), '#191F28');
      expect(_hex(WebColors.muted), '#6B7684');
      expect(_hex(WebColors.line), '#E5E8EB');
      expect(_hex(WebColors.surface), '#FFFFFF');
      expect(_hex(WebColors.page), '#F6F8FB');
    });

    test('상태 색 — 확인 모달 danger·토스트·경고 배너', () {
      expect(_hex(WebColors.danger), '#E5484D');
      expect(_hex(WebColors.toastBg), '#191F28');
      expect(_hex(WebColors.toastSuccess), '#6EE7B7');
      expect(_hex(WebColors.toastError), '#FDA4AF');
      expect(_hex(WebColors.toastInfo), '#7DD3FC');
      expect(_hex(WebColors.amberBg), '#FFF8E8');
      expect(_hex(WebColors.amberBorder), '#FFE0A8');
      expect(_hex(WebColors.amberText), '#8A5300');
      expect(_hex(WebColors.switchOff), '#D5DAE1');
      expect(_hex(WebColors.selectedDate), '#E1EFFF');
      expect(_hex(WebColors.sunday), '#E5484D');
      expect(_hex(WebColors.saturday), '#3B82F6');
    });

    test('딤은 #0B1B33 45% 불투명도', () {
      expect(WebColors.barrier, const Color(0x730B1B33));
      expect(WebColors.barrier.a, closeTo(0.45, 0.01));
    });
  });

  group('WebRadius·그라데이션·타이포', () {
    test('radius — 카드·모달 28, 컨트롤 16, 칩 6', () {
      expect(WebRadius.card, 28);
      expect(WebRadius.modal, 28);
      expect(WebRadius.control, 16);
      expect(WebRadius.chip, 6);
    });

    test('CTA 그라데이션은 135° (#0057B8 → #0081E5)', () {
      expect(WebGradients.brand.begin, Alignment.topLeft);
      expect(WebGradients.brand.end, Alignment.bottomRight);
      expect(WebGradients.brand.colors, [
        WebColors.brandDeep,
        WebColors.brandSky,
      ]);
    });

    test('타이포 — 모달 제목 16/800, 확인 제목 17/800, 토스트 13/600', () {
      final modal = WebTypography.modalTitle();
      expect(modal.fontFamily, 'Pretendard');
      expect(modal.fontSize, 16);
      expect(modal.fontWeight, FontWeight.w800);
      expect(modal.color, WebColors.ink);

      final confirm = WebTypography.confirmTitle();
      expect(confirm.fontSize, 17);
      expect(confirm.fontWeight, FontWeight.w800);

      final toast = WebTypography.toast();
      expect(toast.fontSize, 13);
      expect(toast.fontWeight, FontWeight.w600);
      expect(toast.color, Colors.white);
    });
  });
}

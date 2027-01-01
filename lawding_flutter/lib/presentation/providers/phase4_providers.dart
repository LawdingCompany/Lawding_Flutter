import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/auth_session_repository_impl.dart';
import '../../data/user/leave_settlement_repository_impl.dart';
import '../../domain/repositories/auth_session_repository.dart';
import '../../domain/repositories/leave_settlement_repository.dart';
import 'providers.dart';

/// Phase 4(대시보드·도래 확인·설정)에서 새로 쓰는 저장소 프로바이더들.
/// 기존 codegen 프로바이더(`providers.g.dart`)는 건드리지 않도록 손으로 등록한다.

/// 퇴사 정산 비교(읽기 전용) — `GET /v1/users/leave-settlement`
final leaveSettlementRepositoryProvider = Provider<LeaveSettlementRepository>((
  ref,
) {
  return LeaveSettlementRepositoryImpl(ref.watch(authDioClientProvider));
});

/// 서버 로그아웃 — `POST /v1/auth/logout`
final authSessionRepositoryProvider = Provider<AuthSessionRepository>((ref) {
  return AuthSessionRepositoryImpl(ref.watch(authDioClientProvider));
});

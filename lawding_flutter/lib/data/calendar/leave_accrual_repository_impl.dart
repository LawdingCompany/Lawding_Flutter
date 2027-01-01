import '../../domain/core/result.dart';
import '../../domain/entities/leave_accrual.dart';
import '../../domain/entities/leave_balance_reset_request.dart';
import '../../domain/entities/leave_yearly_balance.dart';
import '../../domain/repositories/leave_accrual_repository.dart';
import '../network/dio_client.dart';
import '../network/network_error.dart';
import '../user/leave_yearly_balance_response.dart';
import 'leave_accrual_api.dart';
import 'leave_accrual_response.dart';

class LeaveAccrualRepositoryImpl implements LeaveAccrualRepository {
  final DioClient _client;

  LeaveAccrualRepositoryImpl(this._client);

  @override
  Future<Result<LeaveAccrualList, NetworkError>> fetchAccruals({
    bool excludePendingAnnual = true,
  }) async {
    try {
      final response = await _client.request(
        LeaveAccrualApi.getAccruals(excludePendingAnnual: excludePendingAnnual),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeaveAccrualListResponse.fromJson(
        body['data'] as Map<String, dynamic>,
      );
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> fetchLatestBalance({
    bool excludePendingAnnual = true,
  }) async {
    try {
      final response = await _client.request(
        LeaveAccrualApi.getLatestBalance(
          excludePendingAnnual: excludePendingAnnual,
        ),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeaveYearlyBalanceResponse.fromJson(
        body['data'] as Map<String, dynamic>,
      );
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> resetBalance(
    LeaveBalanceResetRequest request,
  ) async {
    try {
      final response = await _client.request(
        LeaveAccrualApi.resetBalance(request),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeaveYearlyBalanceResponse.fromJson(
        body['data'] as Map<String, dynamic>,
      );
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<PendingAccrualList, NetworkError>>
  fetchPendingAccruals() async {
    try {
      final response = await _client.request(
        LeaveAccrualApi.getPendingAccruals(),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = PendingAccrualListResponse.fromJson(
        body['data'] as Map<String, dynamic>,
      );
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<LeaveYearlyBalance, NetworkError>> confirmPendingAccrual({
    required int accrualId,
    required double actualDays,
  }) async {
    try {
      final response = await _client.request(
        LeaveAccrualApi.confirmPendingAccrual(
          accrualId: accrualId,
          actualDays: actualDays,
        ),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeaveYearlyBalanceResponse.fromJson(
        body['data'] as Map<String, dynamic>,
      );
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }
}

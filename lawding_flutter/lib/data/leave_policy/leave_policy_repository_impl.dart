import '../../domain/core/result.dart';
import '../../domain/entities/leave_policy.dart';
import '../../domain/entities/leave_policy_request.dart';
import '../../domain/repositories/leave_policy_repository.dart';
import '../network/api_endpoints.dart';
import '../network/api_headers.dart';
import '../network/api_request.dart';
import '../network/dio_client.dart';
import '../network/http_methods.dart';
import '../network/network_error.dart';
import 'leave_policy_response.dart';

class LeavePolicyRepositoryImpl implements LeavePolicyRepository {
  final DioClient _client;

  LeavePolicyRepositoryImpl(this._client);

  @override
  Future<Result<LeavePolicy, NetworkError>> fetch() async {
    try {
      final response = await _client.request(
        const ApiRequest(
          method: HttpMethod.get,
          path: ApiEndpoints.leavePolicy,
        ),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeavePolicyResponse.fromJson(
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
  Future<Result<void, NetworkError>> submit(LeavePolicyRequest request) async {
    try {
      await _client.request(ApiRequest(
        method: HttpMethod.post,
        path: ApiEndpoints.leavePolicy,
        body: request.toJson(),
      ));
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> delete() async {
    try {
      await _client.request(const ApiRequest(
        method: HttpMethod.delete,
        path: ApiEndpoints.leavePolicy,
      ));
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> update(
    LeavePolicyRequest request, {
    String? reauthToken,
  }) async {
    try {
      final headers = <String, dynamic>{
        // 새 앱 옵트인 — BE가 지원하면 웹과 같은 재인증·초기화 경로를 탄다(기존 앱은 이 헤더가 없음)
        if (ApiHeaders.policyResetFlowOptIn) ApiHeaders.policyResetFlow: 'true',
        if (reauthToken != null && reauthToken.isNotEmpty)
          ApiHeaders.reauthToken: reauthToken,
      };
      await _client.request(
        ApiRequest(
          method: HttpMethod.put,
          path: ApiEndpoints.leavePolicy,
          body: request.toJson(),
          headers: headers.isEmpty ? null : headers,
        ),
      );
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> updateMonthlyExpiry({
    required bool useFiscalYearExpiry,
  }) async {
    try {
      await _client.request(
        ApiRequest(
          method: HttpMethod.patch,
          path: ApiEndpoints.leavePolicyMonthlyExpiry,
          body: {'useFiscalYearExpiry': useFiscalYearExpiry},
        ),
      );
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }
}

import '../../domain/core/result.dart';
import '../../domain/entities/leave_settlement.dart';
import '../../domain/repositories/leave_settlement_repository.dart';
import '../network/api_endpoints.dart';
import '../network/api_request.dart';
import '../network/dio_client.dart';
import '../network/http_methods.dart';
import '../network/network_error.dart';
import 'leave_settlement_response.dart';

class LeaveSettlementRepositoryImpl implements LeaveSettlementRepository {
  final DioClient _client;

  LeaveSettlementRepositoryImpl(this._client);

  @override
  Future<Result<LeaveSettlement, NetworkError>> get({
    required String resignDate,
  }) async {
    try {
      final response = await _client.request(
        ApiRequest(
          method: HttpMethod.get,
          path: ApiEndpoints.leaveSettlement,
          queryParameters: {'resignDate': resignDate},
        ),
      );
      final body = response.data as Map<String, dynamic>;
      final dto = LeaveSettlementResponse.fromJson(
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

import '../../domain/core/result.dart';
import '../../domain/entities/user_me.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/user_repository.dart';
import '../network/api_endpoints.dart';
import '../network/api_request.dart';
import '../network/dio_client.dart';
import '../network/http_methods.dart';
import '../network/network_error.dart';
import 'user_me_response.dart';

class UserRepositoryImpl implements UserRepository {
  final DioClient _client;

  UserRepositoryImpl(this._client);

  @override
  Future<Result<UserMe, NetworkError>> getMe({
    bool excludePendingAnnual = true,
  }) async {
    try {
      final request = ApiRequest(
        method: HttpMethod.get,
        path: ApiEndpoints.userMe,
        queryParameters: excludePendingAnnual
            ? const {'excludePendingAnnual': 'true'}
            : null,
      );
      final response = await _client.request(request);
      final body = response.data as Map<String, dynamic>;
      final dto = UserMeResponse.fromJson(body['data'] as Map<String, dynamic>);
      return Success(dto.toDomain());
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<UserProfile?, NetworkError>> updateProfile({
    required String nickname,
  }) async {
    try {
      final request = ApiRequest(
        method: HttpMethod.patch,
        path: ApiEndpoints.userProfile,
        body: {'nickname': nickname},
      );
      final response = await _client.request(request);
      final body = response.data;
      if (body is Map<String, dynamic>) {
        final data = body['data'];
        if (data is Map<String, dynamic>) {
          return Success(
            UserProfile(
              id: (data['id'] as num?)?.toInt() ?? 0,
              username: data['username'] as String? ?? '',
              email: data['email'] as String? ?? '',
              provider: data['provider'] as String? ?? '',
              nickname: data['nickname'] as String? ?? nickname,
              onboardingCompleted:
                  data['onboardingCompleted'] as bool? ?? true,
              deleted: data['deleted'] as bool? ?? false,
            ),
          );
        }
      }
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> deleteAccount() async {
    try {
      const request = ApiRequest(
        method: HttpMethod.delete,
        path: ApiEndpoints.userProfile,
      );
      await _client.request(request);
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }

  @override
  Future<Result<void, NetworkError>> updateRemainingLeaveMinutes({
    required int remainingLeaveMinutes,
  }) async {
    try {
      final request = ApiRequest(
        method: HttpMethod.patch,
        path: ApiEndpoints.leaveYearlyBalanceRemainingMinutes,
        body: {'remainingLeaveMinutes': remainingLeaveMinutes},
      );
      await _client.request(request);
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }
}

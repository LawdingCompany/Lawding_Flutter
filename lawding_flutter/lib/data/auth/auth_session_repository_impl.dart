import '../../domain/core/result.dart';
import '../../domain/repositories/auth_session_repository.dart';
import '../network/dio_client.dart';
import '../network/network_error.dart';
import 'auth_api.dart';

class AuthSessionRepositoryImpl implements AuthSessionRepository {
  final DioClient _client;

  AuthSessionRepositoryImpl(this._client);

  @override
  Future<Result<void, NetworkError>> logout() async {
    try {
      await _client.request(AuthApi.logout);
      return const Success(null);
    } on NetworkError catch (error) {
      return Failure(error);
    } catch (e) {
      return Failure(ServerError(message: e.toString()));
    }
  }
}

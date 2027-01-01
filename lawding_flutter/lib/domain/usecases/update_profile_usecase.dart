import '../core/result.dart';
import '../entities/user_profile.dart';
import '../repositories/user_repository.dart';
import '../../data/network/network_error.dart';

class UpdateProfileUseCase {
  final UserRepository _repository;

  UpdateProfileUseCase(this._repository);

  Future<Result<UserProfile?, NetworkError>> execute({
    required String nickname,
  }) {
    return _repository.updateProfile(nickname: nickname);
  }
}

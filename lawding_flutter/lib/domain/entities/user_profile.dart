class UserProfile {
  final int id;
  final String username;
  final String email;
  final String provider;
  final String nickname;
  final bool onboardingCompleted;
  final bool deleted;

  const UserProfile({
    required this.id,
    required this.username,
    required this.email,
    required this.provider,
    required this.nickname,
    required this.onboardingCompleted,
    required this.deleted,
  });

  UserProfile copyWith({
    int? id,
    String? username,
    String? email,
    String? provider,
    String? nickname,
    bool? onboardingCompleted,
    bool? deleted,
  }) {
    return UserProfile(
      id: id ?? this.id,
      username: username ?? this.username,
      email: email ?? this.email,
      provider: provider ?? this.provider,
      nickname: nickname ?? this.nickname,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      deleted: deleted ?? this.deleted,
    );
  }
}

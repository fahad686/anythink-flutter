import 'package:meta/meta.dart';

/// A signed-in session. Refresh tokens are single use, so always keep the
/// newest session and discard older ones.
@immutable
final class AnythinkSession {
  const AnythinkSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  /// Reads the token endpoint's response, which gives a lifetime in seconds.
  factory AnythinkSession.fromTokenResponse(
    Map<String, Object?> json, {
    required DateTime now,
  }) => AnythinkSession(
    accessToken: json['access_token']! as String,
    refreshToken: json['refresh_token']! as String,
    expiresAt: now.toUtc().add(
      Duration(seconds: (json['expires_in']! as num).toInt()),
    ),
  );

  /// Reads a session written by [toJson].
  factory AnythinkSession.fromJson(Map<String, Object?> json) =>
      AnythinkSession(
        accessToken: json['access_token']! as String,
        refreshToken: json['refresh_token']! as String,
        expiresAt: DateTime.parse(json['expires_at']! as String),
      );

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  Map<String, Object?> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  // Tokens are left out so that a logged session does not leak them.
  @override
  String toString() => 'AnythinkSession(expiresAt: $expiresAt)';
}

/// The signed-in user, from `GET /users/me`.
@immutable
final class AnythinkUser {
  const AnythinkUser({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    this.roleName,
    this.permissions = const {},
  });

  factory AnythinkUser.fromJson(Map<String, Object?> json) => AnythinkUser(
    id: (json['id']! as num).toInt(),
    email: json['email'] as String? ?? '',
    firstName: json['first_name'] as String? ?? '',
    lastName: json['last_name'] as String? ?? '',
    roleName: json['role_name'] as String?,
    permissions: {
      for (final permission in json['permissions'] as List? ?? const [])
        if (permission case {'name': final String name, 'is_active': true})
          name,
    },
  );

  final int id;
  final String email;
  final String firstName;
  final String lastName;
  final String? roleName;

  /// Active permission names, such as `notes:read`.
  final Set<String> permissions;

  /// Whether the user's role allows [permission]. Use it to show or hide
  /// controls. The server still makes the real decision.
  bool can(String permission) => permissions.contains(permission);
}

/// One page of records.
@immutable
final class AnythinkPage<T> {
  const AnythinkPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalItems,
    required this.totalPages,
    required this.hasNextPage,
  });

  factory AnythinkPage.fromJson(
    Map<String, Object?> json,
    T Function(Map<String, Object?> json) fromJson,
  ) => AnythinkPage(
    items: [
      for (final item in json['items']! as List)
        fromJson(item as Map<String, Object?>),
    ],
    page: (json['page']! as num).toInt(),
    pageSize: (json['page_size']! as num).toInt(),
    totalItems: (json['total_items']! as num).toInt(),
    totalPages: (json['total_pages']! as num).toInt(),
    hasNextPage: json['has_next_page']! as bool,
  );

  final List<T> items;
  final int page;
  final int pageSize;
  final int totalItems;
  final int totalPages;
  final bool hasNextPage;
}

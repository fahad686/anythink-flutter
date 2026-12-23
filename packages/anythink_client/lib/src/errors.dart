import 'dart:convert';

import 'package:http/http.dart' as http;

/// Anything that can go wrong while talking to Anythink.
sealed class AnythinkException implements Exception {
  const AnythinkException(this.message);

  /// A readable description. For API errors this is the API's own message.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The request never got a response, for example because the device is offline.
final class AnythinkNetworkException extends AnythinkException {
  const AnythinkNetworkException(super.message, {this.cause});

  final Object? cause;
}

/// There is no session, or it could not be renewed. Send the user to sign in.
final class AnythinkSessionExpiredException extends AnythinkException {
  const AnythinkSessionExpiredException([
    super.message = 'Your session has ended. Sign in again.',
  ]);
}

/// The API answered with an error status.
final class AnythinkApiException extends AnythinkException {
  const AnythinkApiException(
    super.message, {
    required this.statusCode,
    this.fieldErrors = const {},
    this.traceId,
    this.retryAfter,
  });

  /// Reads an error response. Anythink sends plain text, JSON or an empty body
  /// depending on where the error came from, so all three are handled.
  factory AnythinkApiException.fromResponse(http.Response response) {
    final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    Object? json;
    try {
      json = body.isEmpty ? null : jsonDecode(body);
    } on FormatException {
      json = null;
    }

    if (json is! Map<String, Object?>) {
      final text = json is String ? json : body;
      return AnythinkApiException(
        text.isEmpty ? _defaultMessage(response.statusCode) : text,
        statusCode: response.statusCode,
      );
    }

    final fieldErrors = <String, List<String>>{
      if (json['errors'] case final Map<String, Object?> errors)
        for (final MapEntry(:key, :value) in errors.entries)
          key: [if (value is List) ...value.map((e) => '$e') else '$value'],
    };
    final retryAfter = json['retry_after'];

    return AnythinkApiException(
      fieldErrors.isNotEmpty
          ? fieldErrors.values.expand((messages) => messages).join('\n')
          : '${json['detail'] ?? json['title'] ?? _defaultMessage(response.statusCode)}',
      statusCode: response.statusCode,
      fieldErrors: fieldErrors,
      traceId: json['traceId'] as String?,
      retryAfter: retryAfter is num
          ? Duration(milliseconds: (retryAfter * 1000).ceil())
          : null,
    );
  }

  final int statusCode;

  /// Validation messages by field name, as the API spells it (`Password`).
  final Map<String, List<String>> fieldErrors;

  /// Quote this to Anythink support to trace the failing request.
  final String? traceId;

  /// How long to wait before trying again, on a `429`.
  final Duration? retryAfter;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isRateLimited => statusCode == 429;

  static String _defaultMessage(int status) => switch (status) {
    401 => 'Unauthorized',
    403 => 'You do not have permission to do this.',
    404 => 'Not found',
    429 => 'Too many requests',
    _ => 'Request failed with status $status',
  };
}

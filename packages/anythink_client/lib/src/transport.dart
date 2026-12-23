import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'errors.dart';

/// Sends one JSON request and turns failures into [AnythinkException]s.
final class Transport {
  Transport({
    required this.httpClient,
    required this.baseUrl,
    required this.projectId,
    required this.timeout,
  });

  final http.Client httpClient;
  final Uri baseUrl;
  final int projectId;
  final Duration timeout;

  Future<http.Response> send(
    String method,
    List<String> path, {
    Map<String, String> query = const {},
    Object? body,
    String? accessToken,
  }) async {
    final uri = baseUrl.replace(
      pathSegments: [
        ...baseUrl.pathSegments.where((segment) => segment.isNotEmpty),
        'org',
        '$projectId',
        ...path,
      ],
      queryParameters: query.isEmpty ? null : query,
    );
    final request = http.Request(method, uri)
      ..headers['Accept'] = 'application/json';
    if (accessToken != null) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await httpClient
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException catch (error) {
      throw AnythinkNetworkException(
        'Anythink did not answer in time.',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw AnythinkNetworkException('Could not reach Anythink.', cause: error);
    }

    if (response.statusCode < 200 || response.statusCode > 299) {
      throw AnythinkApiException.fromResponse(response);
    }
    return response;
  }
}

Map<String, Object?> decodeObject(http.Response response) =>
    jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;

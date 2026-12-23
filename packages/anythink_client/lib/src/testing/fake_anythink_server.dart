import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Answers like an Anythink project, from memory.
///
/// It follows the public documentation for the parts this package uses:
/// single-use refresh tokens, row-level security by owner, paging, sorting,
/// equality and contains filters, `204` on update, and mixed error bodies. It
/// is a test double, not a copy of the real service.
final class FakeAnythinkServer {
  FakeAnythinkServer({this.latency = Duration.zero});

  final Duration latency;

  /// Every request received, as `METHOD /path`, without the project prefix.
  final List<String> log = [];

  /// Set to make the next requests fail as if the device were offline.
  bool offline = false;

  final _users = <String, Map<String, Object?>>{};
  final _accessTokens = <String, int>{};
  final _refreshTokens = <String, int>{};
  final _records = <String, Map<int, Map<String, Object?>>>{};
  final _owners = <String, int>{};
  int _tokenCounter = 0;
  int _recordCounter = 0;

  http.Client get client => MockClient(_handle);

  /// Makes every issued access token invalid, as if 30 minutes had passed.
  void expireAccessTokens() => _accessTokens.clear();

  void revokeRefreshTokens() => _refreshTokens.clear();

  Future<http.Response> _handle(http.Request request) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (offline) throw http.ClientException('offline', request.url);

    final path = request.url.pathSegments.skip(2).toList();
    log.add('${request.method} /${path.join('/')}');
    final body = request.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(request.body) as Map<String, Object?>;

    if (path.first == 'auth') return _auth(path.last, body);

    final bearer = request.headers['Authorization']?.replaceFirst(
      'Bearer ',
      '',
    );
    final userId = _accessTokens[bearer];
    if (userId == null) {
      return _json(401, {'title': 'Unauthorized', 'traceId': 'trace-401'});
    }
    return switch (path) {
      ['users', 'me'] => _json(
        200,
        Map.of(_users.values.firstWhere((user) => user['id'] == userId))
          ..remove('password'),
      ),
      ['entities', final entity, 'items'] =>
        request.method == 'POST'
            ? _create(entity, userId, body)
            : _list(entity, userId, request.url.queryParameters),
      ['entities', final entity, 'items', final id] => _record(
        request.method,
        entity,
        int.parse(id),
        userId,
        body,
      ),
      _ => _json(404, {'title': 'Not Found'}),
    };
  }

  http.Response _auth(String action, Map<String, Object?> body) {
    switch (action) {
      case 'register':
        final password = body['password']! as String;
        if (password.length < 8) {
          return _json(400, {
            'title': 'One or more validation errors occurred.',
            'errors': {
              'Password': ['Password must be at least 8 characters long'],
            },
          });
        }
        _users[body['email']! as String] = {
          'id': _users.length + 1,
          ...body,
          'role_name': 'Standard User',
          'permissions': <Object?>[],
        };
        return http.Response('Registration successful', 200);
      case 'token':
        final user = _users[body['email']];
        if (user == null || user['password'] != body['password']) {
          return http.Response('Invalid email or password', 401);
        }
        return _issue(user['id']! as int);
      case 'refresh':
        final userId = _refreshTokens.remove(body['token']);
        return userId == null
            ? http.Response('Invalid refresh token', 401)
            : _issue(userId);
      case 'logout':
        _refreshTokens.remove(body['token']);
        return http.Response('', 200);
      default:
        return http.Response('', 204);
    }
  }

  http.Response _issue(int userId) {
    final n = ++_tokenCounter;
    _accessTokens['access-$n'] = userId;
    _refreshTokens['refresh-$n'] = userId;
    return _json(200, {
      'access_token': 'access-$n',
      'refresh_token': 'refresh-$n',
      'expires_in': 1800,
    });
  }

  http.Response _create(String entity, int userId, Map<String, Object?> body) {
    final id = ++_recordCounter;
    final now = _timestamp(id);
    final record = {
      'locked': false,
      'id': id,
      'created_at': now,
      'updated_at': now,
      ...body,
    };
    _records.putIfAbsent(entity, () => {})[id] = record;
    _owners['$entity/$id'] = userId;
    return _json(201, record);
  }

  http.Response _record(
    String method,
    String entity,
    int id,
    int userId,
    Map<String, Object?> body,
  ) {
    final record = _records[entity]?[id];
    if (record == null || _owners['$entity/$id'] != userId) {
      // The live API answers 204 here and deletes nothing.
      if (method == 'DELETE') return http.Response('', 204);
      return _json(404, {'title': 'Not Found', 'traceId': 'trace-404'});
    }
    switch (method) {
      case 'PUT':
        record
          ..addAll(body)
          ..['updated_at'] = _timestamp(++_recordCounter);
        return http.Response('', 204);
      case 'DELETE':
        _records[entity]!.remove(id);
        return http.Response('', 204);
      default:
        return _json(200, record);
    }
  }

  http.Response _list(String entity, int userId, Map<String, String> query) {
    const reserved = {'page', 'pageSize', 'sortBy', 'sortDirection', 'fields'};
    final sortBy = query['sortBy'] ?? 'id';
    final direction = query['sortDirection'] == 'desc' ? -1 : 1;

    final matches =
        [
          for (final record in (_records[entity] ?? const {}).values)
            if (_owners['$entity/${record['id']}'] == userId &&
                query.entries
                    .where((e) => !reserved.contains(e.key))
                    .every((e) => _matches(record[e.key], e.value)))
              record,
        ]..sort(
          (a, b) =>
              direction *
              Comparable.compare(
                a[sortBy]! as Comparable<Object?>,
                b[sortBy]! as Comparable<Object?>,
              ),
        );

    final page = int.parse(query['page'] ?? '1');
    final size = int.parse(query['pageSize'] ?? '25');
    final pages = (matches.length / size).ceil();
    return _json(200, {
      'items': matches.skip((page - 1) * size).take(size).toList(),
      'page': page,
      'page_size': size,
      'total_items': matches.length,
      'total_pages': pages,
      'has_next_page': page < pages,
      'has_previous_page': page > 1,
    });
  }

  bool _matches(Object? value, String expression) => expression
      .split(',')
      .every(
        (condition) => condition.startsWith('C:')
            ? '$value'.toLowerCase().contains(
                condition.substring(2).toLowerCase(),
              )
            : '$value' == condition,
      );

  // Increasing, so that sorting by time is stable in tests.
  String _timestamp(int tick) =>
      DateTime.utc(2026, 12, 1).add(Duration(minutes: tick)).toIso8601String();

  http.Response _json(int status, Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

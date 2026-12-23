import 'dart:async';

import 'package:anythink_client/anythink_client.dart';
import 'package:anythink_client/testing.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  late FakeAnythinkServer server;
  late InMemorySessionStore store;
  late DateTime now;
  late AnythinkClient client;

  AnythinkClient newClient() => AnythinkClient(
    projectId: 1,
    httpClient: server.client,
    sessionStore: store,
    now: () => now,
  );

  Future<void> signUp(AnythinkClient client, String email) async {
    await client.auth.register(
      firstName: 'Test',
      lastName: 'User',
      email: email,
      password: 'Str0ng!pass',
    );
    await client.auth.signIn(email: email, password: 'Str0ng!pass');
  }

  AnythinkEntity<Map<String, Object?>> notes(AnythinkClient client) =>
      client.entity('notes', fromJson: (json) => json);

  int refreshes() =>
      server.log.where((entry) => entry == 'POST /auth/v1/refresh').length;

  setUp(() {
    server = FakeAnythinkServer();
    store = InMemorySessionStore();
    now = DateTime.utc(2026, 12, 23, 12);
    client = newClient();
  });

  group('session', () {
    test('sign-in stores the session and a new client restores it', () async {
      await signUp(client, 'a@example.com');
      final second = newClient();
      await second.auth.restore();
      expect((await second.auth.currentUser()).email, 'a@example.com');
    });

    test('an expired token is refreshed before the request', () async {
      await signUp(client, 'a@example.com');
      now = now.add(const Duration(minutes: 30));
      await notes(client).list();
      expect(refreshes(), 1);
      expect(server.log.last, 'GET /entities/notes/items');
    });

    test('a 401 refreshes once and replays the request', () async {
      await signUp(client, 'a@example.com');
      server.expireAccessTokens();
      final created = await notes(client).create({'title': 'Kept'});
      expect(created['title'], 'Kept');
      expect(refreshes(), 1);
    });

    test('requests that fail together share one refresh', () async {
      await signUp(client, 'a@example.com');
      server.expireAccessTokens();
      await Future.wait([for (var i = 0; i < 10; i++) notes(client).list()]);
      expect(refreshes(), 1);
      expect(client.auth.isSignedIn, isTrue);
    });

    test('a rejected refresh token ends the session', () async {
      await signUp(client, 'a@example.com');
      final ended = expectLater(client.auth.changes, emits(isNull));
      server
        ..expireAccessTokens()
        ..revokeRefreshTokens();
      await expectLater(
        notes(client).list(),
        throwsA(isA<AnythinkSessionExpiredException>()),
      );
      await ended;
      expect(await store.read(), isNull);
    });

    test('being offline during a refresh keeps the session', () async {
      await signUp(client, 'a@example.com');
      now = now.add(const Duration(hours: 1));
      server.offline = true;
      await expectLater(
        notes(client).list(),
        throwsA(isA<AnythinkNetworkException>()),
      );
      server.offline = false;
      await notes(client).list();
      expect(client.auth.isSignedIn, isTrue);
    });

    test(
      'signing out during a refresh does not bring the session back',
      () async {
        await signUp(client, 'a@example.com');
        final refresh = expectLater(
          client.auth.refresh(),
          throwsA(isA<AnythinkSessionExpiredException>()),
        );
        await client.auth.signOut();
        await refresh;
        expect(client.auth.isSignedIn, isFalse);
        expect(await store.read(), isNull);
      },
    );

    test('sign-out works offline', () async {
      await signUp(client, 'a@example.com');
      server.offline = true;
      await client.auth.signOut();
      expect(await store.read(), isNull);
    });
  });

  group('records', () {
    setUp(() => signUp(client, 'a@example.com'));

    test('create, read, update and delete', () async {
      final id =
          (await notes(client).create({'title': 'One', 'body': 'x'}))['id']!
              as int;
      await notes(client).update(id, {'title': 'Two'});
      final read = await notes(client).get(id);
      expect(read['title'], 'Two');
      expect(read['body'], 'x');
      await notes(client).delete(id);
      await expectLater(
        notes(client).get(id),
        throwsA(
          isA<AnythinkApiException>()
              .having((e) => e.isNotFound, 'isNotFound', isTrue)
              .having((e) => e.traceId, 'traceId', 'trace-404'),
        ),
      );
    });

    test('all() walks every page in order', () async {
      for (var i = 0; i < 5; i++) {
        await notes(client).create({'title': 'n$i'});
      }
      final titles = await notes(
        client,
      ).all(pageSize: 2).map((note) => note['title']).toList();
      expect(titles, ['n0', 'n1', 'n2', 'n3', 'n4']);
    });

    test('one user cannot see another user\'s records', () async {
      await notes(client).create({'title': 'Private'});
      store = InMemorySessionStore();
      final other = newClient();
      await signUp(other, 'b@example.com');
      expect((await notes(other).list()).totalItems, 0);
      await notes(other).delete(1);
      expect((await notes(client).list()).totalItems, 1);
    });
  });

  group('requests', () {
    test('build the documented URL, headers and query', () async {
      late http.Request sent;
      final client = AnythinkClient(
        projectId: 42,
        sessionStore: InMemorySessionStore(
          AnythinkSession(
            accessToken: 'token',
            refreshToken: 'refresh',
            expiresAt: DateTime.utc(2100),
          ),
        ),
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            '{"items":[],"page":2,"page_size":10,"total_items":0,'
            '"total_pages":0,"has_next_page":false}',
            200,
          );
        }),
      );
      await client.auth.restore();
      await notes(client).list(
        where: [
          Filter.gte('total', 6),
          Filter.lt('total', 30),
          Filter.contains('title', 'a & b'),
        ],
        page: 2,
        pageSize: 10,
        sortBy: 'total',
        descending: true,
      );
      expect(sent.url.host, 'api.my.anythink.cloud');
      expect(sent.url.path, '/org/42/entities/notes/items');
      expect(sent.url.queryParameters, {
        'total': 'GTE:6,LT:30',
        'title': 'C:a & b',
        'page': '2',
        'pageSize': '10',
        'sortBy': 'total',
        'sortDirection': 'desc',
      });
      expect(sent.headers['Authorization'], 'Bearer token');
    });

    test('a slow server times out as a network error', () async {
      final client = AnythinkClient(
        projectId: 1,
        timeout: const Duration(milliseconds: 10),
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );
      await expectLater(
        client.auth.signIn(email: 'a', password: 'b'),
        throwsA(isA<AnythinkNetworkException>()),
      );
    });
  });

  group('errors', () {
    AnythinkApiException parse(String body, int status) =>
        AnythinkApiException.fromResponse(http.Response(body, status));

    test('plain text, empty and JSON bodies all give a message', () {
      expect(
        parse('Invalid email or password', 401).message,
        'Invalid email or password',
      );
      expect(parse('', 403).message, contains('permission'));
      expect(parse('{"title":"Not Found","traceId":"t"}', 404).traceId, 't');
    });

    test('validation errors are kept by field', () {
      final error = parse(
        '{"errors":{"Password":["Too short","No digit"]}}',
        400,
      );
      expect(error.fieldErrors, {
        'Password': ['Too short', 'No digit'],
      });
      expect(error.message, 'Too short\nNo digit');
    });

    test('a 429 says how long to wait', () {
      final error = parse('{"retry_after":3}', 429);
      expect(error.isRateLimited, isTrue);
      expect(error.retryAfter, const Duration(seconds: 3));
    });
  });

  group('filters', () {
    test('use the documented operators', () {
      expect(Filter.equals('f', 'x').expression, 'x');
      expect(Filter.notEquals('f', 'x').expression, '!x');
      expect(Filter.startsWith('f', 'x').expression, 'SW:x');
      expect(Filter.isIn('f', ['a', 'b']).expression, 'IN:a,b');
      expect(
        Filter.gt('f', DateTime.utc(2026, 1, 2, 3, 4, 5, 6)).expression,
        'GT:2026-01-02T03:04:05Z',
      );
    });

    test('only comparisons can share a field', () {
      expect(
        () => Filter.toQuery([
          Filter.contains('f', 'a'),
          Filter.contains('f', 'b'),
        ]),
        throwsArgumentError,
      );
    });

    test('reject a comma, which would split into two conditions', () {
      expect(() => Filter.contains('f', 'a,b'), throwsArgumentError);
    });
  });

  test('a session does not print its tokens', () {
    final session = AnythinkSession(
      accessToken: 'secret-a',
      refreshToken: 'secret-r',
      expiresAt: DateTime.utc(2027),
    );
    expect('$session', isNot(contains('secret')));
  });
}

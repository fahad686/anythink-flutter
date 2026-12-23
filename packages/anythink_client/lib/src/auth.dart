import 'dart:async';

import 'package:http/http.dart' as http;

import 'errors.dart';
import 'models.dart';
import 'session_store.dart';
import 'transport.dart';

/// Signs users in and keeps their session alive.
final class AnythinkAuth {
  /// Made by `AnythinkClient`. Use `client.auth`.
  AnythinkAuth.internal(this._transport, this._store, this._now);

  /// Renew this long before expiry, so a token does not lapse in transit.
  static const _refreshMargin = Duration(seconds: 30);

  final Transport _transport;
  final SessionStore _store;
  final DateTime Function() _now;
  final _changes = StreamController<AnythinkSession?>.broadcast();

  AnythinkSession? _session;
  Future<AnythinkSession>? _refreshing;

  /// The current session, or null when signed out.
  AnythinkSession? get session => _session;

  bool get isSignedIn => _session != null;

  /// Emits on sign-in, on each refresh, and null when the session ends.
  Stream<AnythinkSession?> get changes => _changes.stream;

  /// Loads the stored session. Call it once when the app starts.
  Future<AnythinkSession?> restore() async {
    final stored = await _store.read();
    if (stored != null) {
      _session = stored;
      _changes.add(stored);
    }
    return stored;
  }

  /// Creates an account. It does not sign the user in: call [signIn] next, or
  /// after they confirm their email if the project requires that.
  Future<void> register({
    required String firstName,
    required String lastName,
    required String email,
    required String password,
  }) => _transport.send(
    'POST',
    ['auth', 'v1', 'register'],
    body: {
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'password': password,
    },
  );

  Future<AnythinkSession> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _transport.send(
      'POST',
      ['auth', 'v1', 'token'],
      body: {'email': email, 'password': password},
    );
    final session = _parse(response);
    await setSession(session);
    return session;
  }

  /// Adopts tokens from elsewhere, such as native Apple or Google sign-in.
  Future<void> setSession(AnythinkSession session) async {
    _session = session;
    await _store.write(session);
    _changes.add(session);
  }

  /// Signs out on this device, then revokes the refresh token on the server.
  ///
  /// The local session goes first, so this works offline too.
  Future<void> signOut() async {
    final session = _session;
    await _end();
    if (session != null) await _revoke(session);
  }

  /// Always succeeds, whether or not the address has an account.
  Future<void> sendPasswordReset(String email) => _transport.send(
    'POST',
    ['auth', 'v1', 'send-password-reset'],
    query: {'email': email},
  );

  Future<void> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) => _transport.send(
    'POST',
    ['auth', 'v1', 'confirm-password-reset'],
    body: {'email': email, 'token': code, 'password': newPassword},
  );

  Future<AnythinkUser> currentUser() async => AnythinkUser.fromJson(
    decodeObject(await sendAuthorized('GET', ['users', 'me'])),
  );

  /// Exchanges the refresh token for a new session.
  ///
  /// Refresh tokens are single use, so callers that arrive together share one
  /// request. Otherwise the second would send a revoked token and sign the
  /// user out.
  Future<AnythinkSession> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<AnythinkSession> _refresh() async {
    final current = _session;
    if (current == null) throw const AnythinkSessionExpiredException();

    final AnythinkSession renewed;
    try {
      renewed = _parse(
        await _transport.send(
          'POST',
          ['auth', 'v1', 'refresh'],
          body: {'token': current.refreshToken},
        ),
      );
    } on AnythinkApiException catch (error) {
      // Only a rejected token ends the session. After a server error, or while
      // offline, the same refresh token may still work on the next try.
      if (!error.isUnauthorized) rethrow;
      if (identical(_session, current)) await _end();
      throw const AnythinkSessionExpiredException();
    }

    if (!identical(_session, current)) {
      // The user signed out, or signed in again, while this was in flight.
      await _revoke(renewed);
      final replacement = _session;
      if (replacement == null) throw const AnythinkSessionExpiredException();
      return replacement;
    }
    await setSession(renewed);
    return renewed;
  }

  /// Sends a request as the signed-in user. An expired token is renewed first,
  /// and a `401` is retried once with a new token.
  Future<http.Response> sendAuthorized(
    String method,
    List<String> path, {
    Map<String, String> query = const {},
    Object? body,
  }) async {
    Future<http.Response> attempt(AnythinkSession session) => _transport.send(
      method,
      path,
      query: query,
      body: body,
      accessToken: session.accessToken,
    );

    var session = _session;
    if (session == null) throw const AnythinkSessionExpiredException();
    if (!_now().toUtc().isBefore(session.expiresAt.subtract(_refreshMargin))) {
      session = await refresh();
    }

    try {
      return await attempt(session);
    } on AnythinkApiException catch (error) {
      if (!error.isUnauthorized) rethrow;
      // Another request may have renewed the session in the meantime.
      final latest = _session;
      final next = latest != null && !identical(latest, session)
          ? latest
          : await refresh();
      return attempt(next);
    }
  }

  AnythinkSession _parse(http.Response response) =>
      AnythinkSession.fromTokenResponse(decodeObject(response), now: _now());

  Future<void> _end() async {
    _session = null;
    await _store.clear();
    _changes.add(null);
  }

  Future<void> _revoke(AnythinkSession session) async {
    try {
      await _transport.send(
        'POST',
        ['auth', 'v1', 'logout'],
        body: {'token': session.refreshToken},
      );
    } on AnythinkException {
      // Best effort. The token expires by itself after 30 days.
    }
  }

  Future<void> dispose() => _changes.close();
}

import 'models.dart';

/// Where the session is kept between app launches.
///
/// Implement this over the platform's secure storage. A refresh token opens a
/// session for 30 days, so do not put it in plain preferences.
abstract interface class SessionStore {
  Future<AnythinkSession?> read();
  Future<void> write(AnythinkSession session);
  Future<void> clear();
}

/// Keeps the session in memory only. The user signs in again on each launch.
final class InMemorySessionStore implements SessionStore {
  InMemorySessionStore([this._session]);

  AnythinkSession? _session;

  @override
  Future<AnythinkSession?> read() async => _session;

  @override
  Future<void> write(AnythinkSession session) async => _session = session;

  @override
  Future<void> clear() async => _session = null;
}

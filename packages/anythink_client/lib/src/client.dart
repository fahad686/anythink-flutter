import 'package:http/http.dart' as http;

import 'auth.dart';
import 'entity.dart';
import 'session_store.dart';
import 'transport.dart';

/// The entry point to one Anythink project.
///
/// Make one for the whole app. Each client holds one user's session.
final class AnythinkClient {
  factory AnythinkClient({
    required int projectId,
    Uri? baseUrl,
    SessionStore? sessionStore,
    http.Client? httpClient,
    Duration timeout = const Duration(seconds: 20),
    DateTime Function() now = DateTime.now,
  }) {
    final client = httpClient ?? http.Client();
    final transport = Transport(
      httpClient: client,
      baseUrl: baseUrl ?? Uri.https('api.my.anythink.cloud'),
      projectId: projectId,
      timeout: timeout,
    );
    return AnythinkClient._(
      client,
      AnythinkAuth.internal(
        transport,
        sessionStore ?? InMemorySessionStore(),
        now,
      ),
    );
  }

  AnythinkClient._(this._httpClient, this.auth);

  final http.Client _httpClient;

  final AnythinkAuth auth;

  /// Typed access to the records of the entity called [name].
  AnythinkEntity<T> entity<T>(
    String name, {
    required T Function(Map<String, Object?> json) fromJson,
  }) => AnythinkEntity.internal(auth, name, fromJson);

  /// Closes the connection. The client cannot be used afterwards.
  Future<void> close() async {
    _httpClient.close();
    await auth.dispose();
  }
}

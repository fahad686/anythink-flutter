import 'package:anythink_client/anythink_client.dart';
import 'package:anythink_client/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'data/providers.dart';
import 'data/secure_session_store.dart';
import 'ui/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final client = Config.isOffline
      ? AnythinkClient(
          projectId: 1,
          httpClient: FakeAnythinkServer(
            latency: const Duration(milliseconds: 250),
          ).client,
        )
      : AnythinkClient(
          projectId: Config.projectId,
          baseUrl: Uri.parse(Config.apiUrl),
          sessionStore: const SecureSessionStore(),
        );

  runApp(
    ProviderScope(
      overrides: [clientProvider.overrideWithValue(client)],
      child: const NotesApp(isOffline: Config.isOffline),
    ),
  );
}

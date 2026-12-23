# anythink_client

An unofficial Dart client for the [Anythink](https://anythink.cloud) REST API.
It runs anywhere Dart does, and its only runtime dependencies are `http` and
`meta`.

```dart
final client = AnythinkClient(projectId: 12345678);
await client.auth.signIn(email: email, password: password);

final notes = client.entity('notes', fromJson: Note.fromJson);
final page = await notes.list(
  where: [Filter.contains('title', 'milk')],
  sortBy: 'updated_at',
  descending: true,
);
```

## What it handles for you

- **Sessions that stay alive.** A token close to expiry is renewed before the
  request. A `401` is retried once with a new token.
- **Single-use refresh tokens.** Anythink revokes a refresh token when it is
  used. Requests that fail together share one refresh, so a burst of calls does
  not sign the user out.
- **Offline is not signed out.** Only a rejected refresh token ends the session.
  A network or server error leaves it in place for the next try.
- **Sign-out wins.** A refresh that finishes after sign-out is thrown away and
  its token is revoked.
- **Typed errors.** Error bodies can be text, JSON or empty. All become one
  `AnythinkApiException` with the status, field errors, `traceId` and
  `retryAfter`.
- **Checked filters.** `Filter` writes the query syntax. A comma in a value
  throws, because the API would read it as a second condition.

## Keep the session between launches

Implement `SessionStore` over secure storage. The demo app does it with
`flutter_secure_storage` in
[`secure_session_store.dart`](../../notes_demo/lib/data/secure_session_store.dart).

## Test without a network

```dart
import 'package:anythink_client/testing.dart';

final server = FakeAnythinkServer();
final client = AnythinkClient(projectId: 1, httpClient: server.client);
server.expireAccessTokens(); // The next request has to refresh.
```

## Not covered yet

Native Apple and Google token exchange (`setSession` accepts the result), file
uploads, push registration, search, payments, and OpenAPI code generation.

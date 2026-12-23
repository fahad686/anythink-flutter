# Anythink for Flutter: an unofficial client and demo

[Anythink](https://anythink.cloud) has a React SDK for sign-in, and its docs
say that a Flutter app should call the REST API directly. This repository
shows what a Dart package for that could look like, with an app that uses it.

| Folder | What it is |
| --- | --- |
| [`packages/anythink_client`](packages/anythink_client) | A pure Dart package: sign-in, sessions and typed records |
| [`notes_demo`](notes_demo) | A Flutter notes app built on the package |

This is an independent project. It is not made or endorsed by Anythink.

## See it run

<img src="docs/demo.gif" alt="Creating an account, writing three notes, pinning one and searching" width="300">

[Watch it as a video](docs/demo.mp4) (29 seconds). It shows the web build on
the in-memory server described below.

| Sign in | Create an account | Write a note |
| --- | --- | --- |
| <img src="docs/sign-in.png" alt="The sign-in screen" width="240"> | <img src="docs/register.png" alt="The form for a new account" width="240"> | <img src="docs/editor.png" alt="The note editor" width="240"> |

| Notes, with one pinned | Search |
| --- | --- |
| <img src="docs/notes.png" alt="The notes list, with one pinned note" width="240"> | <img src="docs/search.png" alt="Search results for the word read" width="240"> |

## Try it without an account

```bash
cd notes_demo
flutter run
```

With no project ID, the app talks to an in-memory server. Create any account in
the app to look around. Nothing is saved.

## Run it on your own Anythink project

1. Create a project at [my.anythink.cloud](https://my.anythink.cloud).
2. In **Settings › Data Model**, add an entity called `notes` with
   **Enable Row-Level Security** ticked, and these fields:

   | Name | Type | Options |
   | --- | --- | --- |
   | `title` | Small text | Required, Name field |
   | `body` | Large text | |
   | `pinned` | Boolean | |

3. In **Settings › Roles and Permissions**, open **Standard User** and tick
   Read, Create, Update and Delete for `notes`.
4. In **Settings › Users**, tick **Anyone can sign up** as **Standard User**.
   To sign in straight after registering, clear the email confirmation option.
5. Run the app with your project ID, and the API URL shown on the project page:

   ```bash
   flutter run \
     --dart-define=ANYTHINK_PROJECT_ID=12345678 \
     --dart-define=ANYTHINK_API_URL=https://api.my.anythink.cloud
   ```

The `notes` entity from step 2, in the Anythink dashboard:

<img src="docs/data-model.png" alt="The notes entity with its six fields and row-level security enabled" width="700">

The **Standard User** role from step 3:

<img src="docs/permissions.png" alt="The Standard User role with read, create, update and delete ticked for notes" width="700">

The project ID is not a secret. The app holds no API key: each request runs as
the signed-in user, and row-level security limits them to their own notes.

## Tests

```bash
(cd packages/anythink_client && dart test)
(cd notes_demo && flutter test)
```

The tests run against `FakeAnythinkServer`, which follows the public API docs.
They do not call the real service. To check the package against your own project,
set up as above, run:

```bash
cd packages/anythink_client
dart run tool/live_check.dart PROJECT_ID API_URL
```

This registers two throwaway users, which stay in the project.

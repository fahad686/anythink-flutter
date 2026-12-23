import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import 'notes_screen.dart';
import 'sign_in_screen.dart';

class NotesApp extends ConsumerWidget {
  const NotesApp({super.key, this.isOffline = false});

  final bool isOffline;

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F6F5C),
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kept in one navigator per state, so signing out also closes the editor.
    final signedIn = ref.watch(signedInProvider);
    return MaterialApp(
      key: ValueKey(signedIn.value),
      title: 'Notes',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: switch (signedIn) {
        AsyncData(value: true) => const NotesScreen(),
        AsyncData() => SignInScreen(isOffline: isOffline),
        AsyncError() => SignInScreen(isOffline: isOffline),
        _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
      },
    );
  }
}

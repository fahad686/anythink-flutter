import 'package:anythink_client/anythink_client.dart';
import 'package:material_ui/material_ui.dart';

/// Runs [action] and shows any API error in a snack bar.
/// Returns whether it succeeded.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on AnythinkException catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
    return false;
  }
}

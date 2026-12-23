import 'package:anythink_client/anythink_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.isOffline = false});

  final bool isOffline;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registering = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(clientProvider).auth;
    final email = _email.text.trim();
    try {
      if (_registering) {
        await auth.register(
          firstName: _firstName.text.trim(),
          lastName: _lastName.text.trim(),
          email: email,
          password: _password.text,
        );
        // The account exists now, so a failed sign-in must not register again.
        if (mounted) setState(() => _registering = false);
      }
      await auth.signIn(email: email, password: _password.text);
    } on AnythinkException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  String? _checkPassword(String? value) {
    if (value == null || value.isEmpty) return 'Required';
    if (!_registering) return null;
    final strong =
        value.length >= 8 &&
        value.contains(RegExp('[a-z]')) &&
        value.contains(RegExp('[A-Z]')) &&
        value.contains(RegExp('[0-9]')) &&
        value.contains(RegExp('[^A-Za-z0-9]'));
    return strong
        ? null
        : 'Use 8 or more characters with upper and lower case, '
              'a digit and a symbol';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Text(
                        _registering ? 'Create your account' : 'Sign in',
                        style: theme.textTheme.headlineMedium,
                      ),
                      if (widget.isOffline)
                        const Text(
                          'Offline demo. Create any account to try the app. '
                          'Nothing is saved when it closes.',
                        ),
                      if (_registering) ...[
                        TextFormField(
                          controller: _firstName,
                          decoration: const InputDecoration(
                            labelText: 'First name',
                          ),
                          autofillHints: const [AutofillHints.givenName],
                          textInputAction: TextInputAction.next,
                          validator: _required,
                        ),
                        TextFormField(
                          controller: _lastName,
                          decoration: const InputDecoration(
                            labelText: 'Last name',
                          ),
                          autofillHints: const [AutofillHints.familyName],
                          textInputAction: TextInputAction.next,
                          validator: _required,
                        ),
                      ],
                      TextFormField(
                        controller: _email,
                        decoration: const InputDecoration(labelText: 'Email'),
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        validator: _required,
                      ),
                      TextFormField(
                        controller: _password,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          errorMaxLines: 3,
                        ),
                        obscureText: true,
                        autofillHints: [
                          _registering
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        onFieldSubmitted: (_) => _submit(),
                        validator: _checkPassword,
                      ),
                      if (_error case final error?)
                        Text(
                          error,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _registering ? 'Create account' : 'Sign in',
                        ),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _registering = !_registering;
                                _error = null;
                              }),
                        child: Text(
                          _registering
                              ? 'I already have an account'
                              : 'Create an account',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

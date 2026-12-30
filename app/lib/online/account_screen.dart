import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../app_bar_buttons.dart';
import 'account.dart';

/// Opens the account page, to sign in or ([create]) to make an account;
/// true once signed in, false if left.
Future<bool> showAccountScreen(
  BuildContext context,
  OnlineAccount account, {
  required bool create,
}) => Navigator.of(context)
    .push(
      MaterialPageRoute<bool>(
        builder: (_) => AccountScreen(account: account, create: create),
      ),
    )
    .then((signedIn) => signedIn ?? false);

/// The account page: sign in, or create an account with an invite code. It
/// goes from one to the other, keeping what was typed; a refusal shows
/// under the fields.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.account, required this.create});

  final OnlineAccount account;
  final bool create;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late bool _create = widget.create;
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();
  bool _showPassword = false;
  String? _problem;
  bool _busy = false;

  /// The shortest password of a new account; the server asks the same.
  static const _minPassword = 8;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final email = _email.text.trim();
    try {
      if (_create) {
        await widget.account.signUp(email, _password.text, _invite.text.trim());
      } else {
        await widget.account.signIn(email, _password.text);
      }
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _problem = _explain(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _explain(Object e) => switch (e) {
    AuthException(code: 'user_already_exists' || 'email_exists') =>
      'There is already an account with this email: sign in instead.',
    AuthException(statusCode: '429') =>
      'Too many tries: wait a few minutes, then try again.',
    // Not an answer (e.g. offline): the exception's own words help nobody.
    AuthException(:final message, statusCode: _?) => message,
    _ => "Can't reach the server. Check your connection and try again.",
  };

  static String? _checkEmail(String? text) =>
      RegExp(r'^\S+@\S+\.\S+$').hasMatch(text!.trim())
      ? null
      : 'Type your email address';

  String? _checkPassword(String? text) => text!.isEmpty
      ? 'Type your password'
      : _create && text.length < _minPassword
      ? 'At least $_minPassword characters'
      : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenProvinces'),
        actions: const [ThemeButton(), AboutButton(), SizedBox(width: 8)],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _create ? 'Create an account' : 'Sign in',
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _create
                          ? 'To play online with others. For now, you need an '
                                'invite code from someone who runs the game.'
                          : 'To play your online matches.',
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _email,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      autofocus: true,
                      validator: _checkEmail,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _password,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: _create
                            ? "Keep it safe: a lost password can't be reset "
                                  'yet.'
                            : null,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          tooltip: _showPassword
                              ? 'Hide the password'
                              : 'Show the password',
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                      obscureText: !_showPassword,
                      autofillHints: [
                        _create
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      textInputAction: _create
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onFieldSubmitted: _create ? null : (_) => _send(),
                      validator: _checkPassword,
                    ),
                    if (_create) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _invite,
                        decoration: const InputDecoration(
                          labelText: 'Invite code',
                          hintText: 'XXXX-XXXX',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _send(),
                        validator: (text) => text!.trim().isEmpty
                            ? 'Type your invite code'
                            : null,
                      ),
                    ],
                    if (_problem case final problem?) ...[
                      const SizedBox(height: 16),
                      Text(
                        problem,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : _send,
                      child: Text(_create ? 'Create my account' : 'Sign in'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _create = !_create;
                              _problem = null;
                            }),
                      child: Text(
                        _create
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
    );
  }
}

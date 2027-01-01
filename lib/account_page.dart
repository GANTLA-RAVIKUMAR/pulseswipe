// Sign up and log in: username and password, or Google. No email, phone
// number or one-time code is asked for.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'localization.dart';
import 'login_page.dart';
import 'services/analytics_service.dart';
import 'services/auth_service.dart';
import 'services/username_rules.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.language, this.signUp = true});

  final String language;

  /// Whether to start on sign up rather than log in.
  final bool signUp;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late bool _signUp = widget.signUp;
  bool _showPassword = false;
  bool _busy = false;
  String? _usernameError;
  String? _passwordError;
  String? _problem;

  AppStrings get _strings => AppStrings(widget.language);

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _switch(bool signUp) => setState(() {
    _signUp = signUp;
    _usernameError = _passwordError = _problem = null;
  });

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await action();
    } on AccountError catch (e) {
      if (!mounted) return;
      final text = _strings.t(e.code);
      setState(() {
        _busy = false;
        if (e.code.startsWith('username')) {
          _usernameError = text;
        } else if (e.code.startsWith('password')) {
          _passwordError = text;
        } else {
          _problem = text;
        }
      });
      return;
    } catch (e) {
      debugPrint('Account: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = _strings.t('try_later');
      });
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _submit() async {
    final username = _username.text.trim().replaceFirst('@', '');
    final password = _password.text;
    setState(() {
      _usernameError = _signUp && validateUsername(username) != null
          ? _strings.t('username_bad')
          : username.isEmpty
          ? _strings.t('username_bad')
          : null;
      _passwordError = _signUp && password.length < 8
          ? _strings.t('password_short')
          : password.isEmpty
          ? _strings.t('wrong_login')
          : null;
    });
    if (_usernameError != null || _passwordError != null) return;
    FocusScope.of(context).unfocus();
    await _run(() async {
      if (_signUp) {
        await PulseAuth.signUp(
          name: _name.text.trim(),
          username: username,
          password: password,
        );
        Analytics.signedUp('username');
      } else {
        await PulseAuth.logIn(username: username, password: password);
      }
      // Lets the browser or phone offer to remember the password.
      TextInput.finishAutofillContext();
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = _strings;
    final sub = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AutofillGroup(
              // Not a lazy list: every box stays in place while scrolling.
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      strings.t(_signUp ? 'create_account' : 'log_in'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 28,
                        height: strings.code == 'en' ? 1.25 : 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_signUp) ...[
                      TextField(
                        controller: _name,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        inputFormatters: [LengthLimitingTextInputFormatter(60)],
                        decoration: InputDecoration(
                          labelText: strings.t('your_name'),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: _username,
                      enabled: !_busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      autofillHints: [
                        _signUp
                            ? AutofillHints.newUsername
                            : AutofillHints.username,
                      ],
                      decoration: InputDecoration(
                        labelText: strings.usernameLabel,
                        errorText: _usernameError,
                        errorMaxLines: 3,
                      ),
                      onChanged: (_) => setState(() => _usernameError = null),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        _signUp
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      decoration: InputDecoration(
                        labelText: strings.t('password'),
                        errorText: _passwordError,
                        errorMaxLines: 3,
                        suffixIcon: IconButton(
                          tooltip: _showPassword
                              ? 'Hide password'
                              : 'Show password',
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: sub,
                          ),
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                      onChanged: (_) => setState(() => _passwordError = null),
                      onSubmitted: (_) => _submit(),
                    ),
                    if (_signUp) ...[
                      const SizedBox(height: 10),
                      Text(
                        strings.t('password_note'),
                        style: theme.textTheme.bodySmall,
                      ),
                      PrivacyLink(language: widget.language),
                    ],
                    if (_problem != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _problem!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              strings.t(_signUp ? 'create_account' : 'log_in'),
                            ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : () => _switch(!_signUp),
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                        minimumSize: const Size(48, 48),
                      ),
                      child: Text(
                        strings.t(_signUp ? 'have_account' : 'new_here'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: Divider(color: theme.dividerColor)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            strings.t('or'),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        Expanded(child: Divider(color: theme.dividerColor)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    GoogleButton(
                      label: strings.continueGoogle,
                      onPressed: _busy
                          ? null
                          : () => _run(PulseAuth.signInWithGoogle),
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

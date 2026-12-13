// Google-only login UI.
//
// PulseSwipe accounts are Google-only: a "Continue with Google" button
// (Supabase OAuth). Sharing news never requires an account — this page
// is reached from Profile → Continue with Google.

import 'package:flutter/material.dart';

import 'services/auth_service.dart';
import 'theme.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      await PulseAuth.signInWithGoogle();
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset('assets/branding/logo.png', height: 72),
                ),
                const SizedBox(height: 16),
                Text(
                  'Welcome to Instanews',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Login with Google to post news and follow your favourite categories.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PulseColors.mutedForeground),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _signInWithGoogle(context),
                    icon: const Icon(Icons.g_mobiledata_rounded),
                    label: const Text('Continue with Google'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Google sign-in is the only login. You can share any post to anyone without an account — no restrictions.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: PulseColors.mutedForeground,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Profile-page auth block: signed-in state with sign-out, or the
/// Continue-with-Google entry point.
class AuthSection extends StatefulWidget {
  const AuthSection({super.key});

  @override
  State<AuthSection> createState() => _AuthSectionState();
}

class _AuthSectionState extends State<AuthSection> {
  @override
  Widget build(BuildContext context) {
    final email = PulseAuth.email;
    if (email != null) {
      final initial = email.isNotEmpty ? email[0].toUpperCase() : '?';
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: PulseColors.primary,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Signed in with Google',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PulseColors.mutedForeground,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () async {
                  await PulseAuth.signOut();
                  if (mounted) setState(() {});
                },
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'You are browsing as guest',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            const Text(
              'Google sign-in is the only login. Sharing works without an account.',
              style: TextStyle(
                fontSize: 12.5,
                color: PulseColors.mutedForeground,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(builder: (_) => const LoginPage()),
                );
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.g_mobiledata_rounded),
              label: const Text('Continue with Google'),
            ),
          ],
        ),
      ),
    );
  }
}

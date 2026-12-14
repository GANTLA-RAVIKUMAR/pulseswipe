// Google-only login UI.
//
// PulseSwipe accounts are Google-only: a "Continue with Google" button
// (Supabase OAuth). Sharing news never requires an account — this page
// is reached from Profile → Continue with Google.

import 'package:flutter/material.dart';

import 'services/auth_service.dart';
import 'services/install_service.dart';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher_string.dart';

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

/// PWA install card (Profile page): shows the browser install prompt
/// when available, or an installed confirmation.
class InstallCard extends StatelessWidget {
  const InstallCard({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: InstallService.instance,
      builder: (context, _) {
        final service = InstallService.instance;
        if (service.isInstalled) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: PulseColors.primary),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Instanews is installed',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'You are using the installed app. No browser bars — just the news.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: PulseColors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.install_mobile_rounded,
                  color: PulseColors.primary,
                  size: 32,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Install Instanews app',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        service.canInstall
                            ? 'Add Instanews to your home screen for a full-screen experience.'
                            : 'Open instanews.live in Chrome/Edge, then use the browser Install option.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PulseColors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: service.canInstall
                      ? () async {
                          await service.promptInstall();
                        }
                      : null,
                  child: const Text('Install'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Invite-friends card (Me page): copy the app link or invite via WhatsApp.
class InviteCard extends StatelessWidget {
  const InviteCard({super.key});

  static const String _inviteLink = 'https://instanews.live';

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(
              Icons.person_add_alt_1_rounded,
              color: PulseColors.primary,
              size: 32,
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Invite friends',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Share Instanews with your friends.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: PulseColors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copy invite link',
              icon: const Icon(Icons.link_rounded),
              onPressed: () async {
                await Clipboard.setData(const ClipboardData(text: _inviteLink));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Invite link copied')),
                  );
                }
              },
            ),
            TextButton.icon(
              onPressed: () async {
                final text = Uri.encodeComponent(
                  'Join me on Instanews — short AI news, swiped in seconds: $_inviteLink',
                );
                await launchUrlString(
                  'https://wa.me/?text=$text',
                  mode: LaunchMode.externalApplication,
                );
              },
              icon: const Icon(Icons.chat_rounded, color: Colors.green),
              label: const Text('WhatsApp'),
            ),
          ],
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

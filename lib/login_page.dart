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

import 'localization.dart';
import 'theme.dart';

/// The multicolour Google "G" logo, drawn with canvas arcs.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    // Bundled Icons8 rendering of the official Google G (unmodified,
    // with attribution on the login page). The canvas painter remains
    // only as a fallback if the asset cannot load.
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/branding/google_logo.jpg',
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            CustomPaint(size: Size.square(size), painter: _GoogleLogoPainter()),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  double _rad(double degrees) => degrees * 3.141592653589793 / 180;

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.butt;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 * 0.86;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final stroke = radius * 0.36;
    const blue = Color(0xFF4285F4);
    const green = Color(0xFF34A853);
    const yellow = Color(0xFFFBBC05);
    const red = Color(0xFFEA4335);
    // Clockwise colour segments (blue right, green bottom, yellow left,
    // red top) with small gaps, plus the blue horizontal bar.
    canvas.drawArc(rect, _rad(-50), _rad(82), false, _stroke(blue, stroke));
    canvas.drawArc(rect, _rad(38), _rad(104), false, _stroke(green, stroke));
    canvas.drawArc(rect, _rad(148), _rad(74), false, _stroke(yellow, stroke));
    canvas.drawArc(rect, _rad(228), _rad(76), false, _stroke(red, stroke));
    canvas.drawLine(
      center,
      Offset(center.dx + radius * 0.95, center.dy),
      _stroke(blue, stroke * 0.92)..strokeCap = StrokeCap.square,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Official Google-button styling (white surface): the bundled logo JPG has
/// a white background.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: const GoogleLogo(size: 20),
    label: Text(label),
    style: FilledButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF1F1F1F),
      elevation: 1,
      side: const BorderSide(color: Color(0xFFDADCE0)),
      padding: const EdgeInsets.symmetric(vertical: 14),
    ),
  );
}

/// Shown in place of a page that needs an account.
class SignInPrompt extends StatelessWidget {
  const SignInPrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.language,
  });

  final IconData icon;
  final String title;
  final String text;
  final String language;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(icon, size: 44, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              GoogleButton(
                label: AppStrings(language).continueGoogle,
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await PulseAuth.signInWithGoogle();
                  } catch (e) {
                    debugPrint('Google sign-in failed: $e');
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Google sign-in failed. Please try again.',
                        ),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LoginPage extends StatelessWidget {
  const LoginPage({super.key, this.language = 'English'});

  final String language;

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      await PulseAuth.signInWithGoogle();
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Google sign-in failed: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Google sign-in failed. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(language);
    final sub =
        Theme.of(context).textTheme.bodySmall?.color ??
        PulseColors.mutedForeground;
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
                  strings.welcomeTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  strings.loginSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: sub),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: GoogleButton(
                    label: strings.continueGoogle,
                    onPressed: () => _signInWithGoogle(context),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  strings.loginNote,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: sub),
                ),
                const SizedBox(height: 6),
                Text(
                  'Google logo by Icons8',
                  style: TextStyle(fontSize: 10, color: sub),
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

/// Compact horizontal icon row (Me page): Google account, Install and
/// Invite as bare icons with tooltips — replaces the three stacked
/// cards. Tapping Google opens the login page (or the account sheet
/// when signed in); Invite opens a small sheet with copy/WhatsApp.
class ProfileQuickActions extends StatefulWidget {
  const ProfileQuickActions({super.key, this.language = 'English'});

  final String language;

  @override
  State<ProfileQuickActions> createState() => _ProfileQuickActionsState();
}

class _ProfileQuickActionsState extends State<ProfileQuickActions> {
  static const String _inviteLink = 'https://instanews.live';

  Future<void> _openLogin() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LoginPage(language: widget.language),
      ),
    );
    if (mounted) setState(() {});
  }

  void _showAccountSheet(String email) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: PulseColors.primary,
                  child: Text(
                    email.isNotEmpty ? email[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(AppStrings(widget.language).signedInGoogle),
                subtitle: Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: Text(AppStrings(widget.language).signOut),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await PulseAuth.signOut();
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _showInviteSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  AppStrings(widget.language).inviteFriends,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: Text(AppStrings(widget.language).copyInviteLink),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await Clipboard.setData(
                    const ClipboardData(text: _inviteLink),
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          AppStrings(widget.language).inviteLinkCopied,
                        ),
                      ),
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.chat_rounded, color: Colors.green),
                title: const Text('WhatsApp'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  final text = Uri.encodeComponent(
                    'Join me on Instanews — short AI news, swiped in seconds: $_inviteLink',
                  );
                  await launchUrlString(
                    'https://wa.me/?text=$text',
                    mode: LaunchMode.externalApplication,
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = PulseAuth.email;
    final strings = AppStrings(widget.language);
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge!.color!;
    final sub = theme.textTheme.bodySmall!.color!;
    final border = theme.dividerColor;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _actionItem(
                tooltip: email == null
                    ? strings.continueGoogle
                    : strings.account,
                icon: email == null
                    ? const GoogleLogo(size: 20)
                    : CircleAvatar(
                        radius: 10,
                        backgroundColor: PulseColors.primary,
                        child: Text(
                          email.isNotEmpty ? email[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                label: email == null ? 'Google' : strings.account,
                labelColor: ink,
                onTap: email == null
                    ? _openLogin
                    : () => _showAccountSheet(email),
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 10,
              endIndent: 10,
              color: border,
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: InstallService.instance,
                builder: (context, _) {
                  final service = InstallService.instance;
                  final enabled = !service.isInstalled && service.canInstall;
                  return _actionItem(
                    tooltip: service.isInstalled
                        ? strings.installed
                        : strings.installApp,
                    icon: Icon(
                      service.isInstalled
                          ? Icons.check_circle_rounded
                          : Icons.install_mobile_rounded,
                      color: service.isInstalled
                          ? Colors.green
                          : (enabled ? ink : sub),
                      size: 20,
                    ),
                    label: service.isInstalled
                        ? strings.installed
                        : strings.installApp,
                    labelColor: service.isInstalled
                        ? Colors.green
                        : (enabled ? ink : sub),
                    onTap: service.isInstalled
                        ? null
                        : () async {
                            if (enabled) {
                              await service.promptInstall();
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Use the Install or Add to Home Screen '
                                  'option in your browser menu.',
                                ),
                              ),
                            );
                          },
                  );
                },
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 10,
              endIndent: 10,
              color: border,
            ),
            Expanded(
              child: _actionItem(
                tooltip: strings.inviteFriends,
                icon: Icon(
                  Icons.person_add_alt_1_rounded,
                  color: ink,
                  size: 20,
                ),
                label: strings.inviteFriends,
                labelColor: ink,
                onTap: _showInviteSheet,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionItem({
    required String tooltip,
    required Widget icon,
    required String label,
    required Color labelColor,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                ),
              ),
            ],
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
              icon: const GoogleLogo(size: 20),
              label: const Text('Continue with Google'),
            ),
          ],
        ),
      ),
    );
  }
}

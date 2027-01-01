// Sign-in buttons and prompts, and the account and invite actions of the
// Profile page. The sign-up and log-in form is in account_page.dart.

import 'package:flutter/material.dart';

import 'services/auth_service.dart';
import 'services/install_service.dart';
import 'services/username_rules.dart';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'account_page.dart';
import 'localization.dart';
import 'theme.dart';

/// The multicolour Google "G" logo, drawn with canvas arcs.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    // Google's own file from its sign-in branding guidelines, unmodified.
    return Image.asset(
      'assets/branding/google_g.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}

/// Opens the privacy page.
class PrivacyLink extends StatelessWidget {
  const PrivacyLink({super.key, required this.language});

  final String language;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => launchUrlString(
        'https://instanews.live/privacy.html',
        mode: LaunchMode.externalApplication,
      ),
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        padding: EdgeInsets.zero,
      ),
      child: Text(AppStrings(language).t('privacy')),
    ),
  );
}

/// Official Google-button styling (white surface).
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

Future<void> openAccountPage(
  BuildContext context,
  String language, {
  bool signUp = true,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => AccountPage(language: language, signUp: signUp),
  ),
);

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
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => openAccountPage(context, language),
                child: Text(AppStrings(language).t('sign_up_or_log_in')),
              ),
            ],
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
                          'InstaNews is installed',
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
                        'Install InstaNews app',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        service.canInstall
                            ? 'Add InstaNews to your home screen for a full-screen experience.'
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
                    'Share InstaNews with your friends.',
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
                  'Join me on InstaNews — short AI news, swiped in seconds: $_inviteLink',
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
    await openAccountPage(context, widget.language, signUp: false);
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
                    email.isNotEmpty ? avatarInitial(email) : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  PulseAuth.isUsernameAccount
                      ? AppStrings(widget.language).account
                      : AppStrings(widget.language).signedInGoogle,
                ),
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
                    'Join me on InstaNews — short AI news, swiped in seconds: $_inviteLink',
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
    final email = PulseAuth.accountLabel;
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
                    ? strings.t('sign_up_or_log_in')
                    : strings.account,
                icon: email == null
                    ? Icon(Icons.login_rounded, color: ink, size: 20)
                    : CircleAvatar(
                        radius: 10,
                        backgroundColor: PulseColors.primary,
                        child: Text(
                          email.isNotEmpty ? avatarInitial(email) : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                label: email == null ? strings.t('log_in') : strings.account,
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

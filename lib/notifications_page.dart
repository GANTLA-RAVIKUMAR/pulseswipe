// Real-time in-app notification center (DMs, comments, new stories, reactions).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'chat_pages.dart';
import 'localization.dart';
import 'models.dart';
import 'services/push_service.dart';
import 'services/news_repository.dart';
import 'services/supabase_client.dart';
import 'theme.dart';

IconData _notificationIcon(NotificationKind kind) => switch (kind) {
  NotificationKind.dm => Icons.chat_bubble_rounded,
  NotificationKind.comment => Icons.mode_comment_rounded,
  NotificationKind.news => Icons.newspaper_rounded,
  NotificationKind.reaction => Icons.local_fire_department_rounded,
};

Color _notificationColor(NotificationKind kind) => switch (kind) {
  NotificationKind.dm => PulseColors.accent,
  NotificationKind.comment => Colors.teal,
  NotificationKind.news => PulseColors.primary,
  NotificationKind.reaction => Colors.deepOrange,
};

/// Real-time notification inbox (the Notifications tab of the Chats page),
/// synced from Supabase + local read state.
class NotificationsView extends StatelessWidget {
  const NotificationsView({super.key, required this.state});

  final AppState state;

  Future<void> _refresh() async {
    final client = PulseSupabase.client;
    if (client == null) return;
    try {
      final remote = await SupabaseNewsRepository(client).fetchNotifications();
      state.loadRemoteNotifications(remote);
    } catch (e) {
      debugPrint('Notification refresh failed: $e');
    }
  }

  Future<void> _openNotification(
    BuildContext context,
    AppNotification item,
  ) async {
    state.markNotificationRead(item.id);
    final targetId = item.targetId;
    if (targetId == null || targetId.isEmpty) return;

    if (item.kind == NotificationKind.dm ||
        item.kind == NotificationKind.reaction) {
      final contact = state.contactById(targetId);
      if (contact != null) {
        state.markContactRead(contact.id);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatThreadPage(state: state, contact: contact),
          ),
        );
      }
      return;
    }

    if (item.kind == NotificationKind.comment ||
        item.kind == NotificationKind.news) {
      var card = state.cardById(targetId);
      final client = PulseSupabase.client;
      if (card == null && client != null) {
        // Older than what the feed has loaded.
        try {
          state.addCards(
            await SupabaseNewsRepository(client).fetchByIds([targetId]),
          );
          card = state.cardById(targetId);
        } catch (e) {
          debugPrint('Notification story fetch failed: $e');
        }
        if (!context.mounted) return;
      }
      final story = card;
      if (story != null) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NewsDetailPage(state: state, card: story),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This story is no longer available')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final items = state.activity;
        final strings = AppStrings(state.language);
        final theme = Theme.of(context);
        final ink = theme.textTheme.bodyLarge?.color;
        final sub = theme.textTheme.bodySmall?.color;

        return Column(
          children: [
            NewsAlertsTile(language: state.language),
            if (state.unreadActivityCount > 0)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: state.markAllNotificationsRead,
                  child: Text(strings.t('mark_all_read')),
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: items.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(32, 96, 32, 32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 56,
                                  color: sub ?? PulseColors.mutedForeground,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  strings.t('all_caught_up'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Live alerts for incoming messages, comments, and '
                                  'new stories appear here in real time.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: sub ?? PulseColors.mutedForeground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final accent = _notificationColor(item.kind);
                          final unreadBg = accent.withValues(alpha: 0.08);
                          return Material(
                            color: item.isRead ? Colors.transparent : unreadBg,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: accent,
                                child: Icon(
                                  _notificationIcon(item.kind),
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              title: TranslatedText(
                                item.title,
                                language: item.kind == NotificationKind.news
                                    ? state.language
                                    : 'English',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: item.isRead
                                      ? FontWeight.w500
                                      : FontWeight.bold,
                                  color: ink,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (item.body.isNotEmpty)
                                    TranslatedText(
                                      item.body,
                                      // Messages from people stay as written.
                                      language:
                                          item.kind == NotificationKind.news
                                          ? state.language
                                          : 'English',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: sub),
                                    ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      if ((item.actorHandle ?? '').isNotEmpty)
                                        item.actorHandle!,
                                      item.displayTime,
                                    ].join(' • '),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: sub,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: item.isRead
                                  ? null
                                  : Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                              onTap: () => _openNotification(context, item),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Switch for phone notifications; hidden where the browser has none.
class NewsAlertsTile extends StatefulWidget {
  const NewsAlertsTile({super.key, this.language = 'English'});

  final String language;

  @override
  State<NewsAlertsTile> createState() => _NewsAlertsTileState();
}

class _NewsAlertsTileState extends State<NewsAlertsTile> {
  PushStatus? _status;

  /// Where the reader put the switch, while the phone and the server follow.
  bool? _wanted;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final status = await PushService.status();
      if (mounted && _wanted == null) setState(() => _status = status);
    } catch (e) {
      debugPrint('News alerts: $e');
    }
  }

  /// Moves the switch at once and does the slow part behind it. A tap in the
  /// meantime only changes what is wanted; the running loop sees to it.
  Future<void> _switch(bool on) async {
    HapticFeedback.selectionClick();
    final running = _wanted != null;
    setState(() => _wanted = on);
    if (running) return;
    var done = false;
    while (!done) {
      final target = _wanted!;
      PushStatus? result;
      try {
        result = await (target ? PushService.enable() : PushService.disable());
      } catch (e) {
        debugPrint('News alerts: $e');
      }
      if (!mounted) return;
      done = _wanted == target || result == null;
      if (!done) continue;
      setState(() {
        _status = result ?? _status;
        _wanted = null;
      });
      if (result == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not change news alerts. Please try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = switch (_wanted) {
      true => PushStatus.on,
      false => PushStatus.off,
      null => _status,
    };
    if (status == null || status == PushStatus.unsupported) {
      return const SizedBox.shrink();
    }
    final canSwitch = status == PushStatus.on || status == PushStatus.off;
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_active_outlined),
          title: TranslatedText(
            'News alerts on this phone',
            language: widget.language,
          ),
          subtitle: TranslatedText(switch (status) {
            PushStatus.install =>
              'Add InstaNews to your home screen first, then turn this on.',
            PushStatus.denied =>
              'Blocked. Allow notifications for InstaNews in your browser '
                  'settings.',
            PushStatus.on =>
              'Big stories reach you even when the app is closed.',
            _ => 'Get big stories even when the app is closed.',
          }, language: widget.language),
          value: status == PushStatus.on,
          onChanged: canSwitch ? _switch : null,
        ),
        const Divider(height: 1),
      ],
    );
  }
}

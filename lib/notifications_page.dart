// Real-time in-app notification center (DMs, comments, new stories, reactions).

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'chat_pages.dart';
import 'models.dart';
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

/// Bell icon with a live unread dot/count badge that opens [NotificationsPage].
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.state,
    this.color,
    this.onOpenFeed,
  });

  final AppState state;
  final Color? color;
  final VoidCallback? onOpenFeed;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final count = state.unreadNotificationCount;
        return IconButton(
          tooltip: count > 0
              ? 'Notifications ($count unread)'
              : 'Notifications',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NotificationsPage(
                state: state,
                onOpenFeed: onOpenFeed,
              ),
            ),
          ),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: Icon(
              count > 0
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              color: color,
            ),
          ),
        );
      },
    );
  }
}

/// Real-time notification inbox synced from Supabase + local read state.
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({
    super.key,
    required this.state,
    this.onOpenFeed,
  });

  final AppState state;
  final VoidCallback? onOpenFeed;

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

  void _openNotification(BuildContext context, AppNotification item) {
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
      final card = state.cardById(targetId);
      if (card != null) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NewsDetailPage(state: state, card: card),
          ),
        );
      } else if (onOpenFeed != null) {
        Navigator.of(context).pop();
        onOpenFeed!();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final items = state.notifications;
        final unreadCount = state.unreadNotificationCount;
        final theme = Theme.of(context);
        final ink = theme.textTheme.bodyLarge?.color;
        final sub = theme.textTheme.bodySmall?.color;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              if (unreadCount > 0)
                TextButton(
                  onPressed: state.markAllNotificationsRead,
                  child: const Text('Mark all read'),
                ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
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
                                  'You are all caught up',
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
                              title: Text(
                                item.title,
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
                                    Text(
                                      item.body,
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
          ),
        );
      },
    );
  }
}

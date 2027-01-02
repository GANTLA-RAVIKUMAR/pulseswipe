// Instagram-style DMs (PRD section C): contact list, chat threads with
// rich shared news cards, emoji reactions, and reply-to-a-card.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'feed_page.dart';
import 'localization.dart';
import 'login_page.dart';
import 'models.dart';
import 'notifications_page.dart';
import 'services/auth_service.dart';
import 'theme.dart';
import 'user_profile_page.dart';

// ---------------------------------------------------------------------------
// DM list
// ---------------------------------------------------------------------------

/// The Chats page: a Messages tab and a Notifications tab.
class DmListPage extends StatefulWidget {
  const DmListPage({super.key, required this.state});

  final AppState state;

  @override
  State<DmListPage> createState() => _DmListPageState();
}

class _DmListPageState extends State<DmListPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  AppState get state => widget.state;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _contactTile(BuildContext context, DemoContact contact) {
    final unread = state.unreadFor(contact);
    final muted = state.isMuted(contact.id);
    final preview = state.lastPreviewFor(contact);
    final time = state.lastTimeFor(contact);
    final subtitleParts = [
      if (preview.isNotEmpty) ...[
        contact.handle,
        preview,
        ?time,
      ] else
        contact.handle,
    ];
    return ListTile(
      leading: ContactAvatar(
        name: contact.name,
        handle: contact.handle,
        colorSeed: contact.colorSeed,
        radius: 26,
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              contact.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
          if (muted) ...[
            const SizedBox(width: 4),
            const Tooltip(
              message: 'Muted',
              child: Icon(
                Icons.notifications_off_outlined,
                size: 15,
                color: PulseColors.mutedForeground,
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        subtitleParts.join(' • '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: unread > 0
          ? CircleAvatar(
              radius: 11,
              backgroundColor: muted ? PulseColors.mutedForeground : Colors.red,
              child: Text(
                '$unread',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : null,
      onTap: () {
        state.markContactRead(contact.id);
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChatThreadPage(state: state, contact: contact),
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _tab(String label, int unread) => Tab(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (unread > 0) ...[
          const SizedBox(width: 6),
          Badge(label: Text(unread > 99 ? '99+' : '$unread')),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.textTheme.bodyLarge?.color ?? PulseColors.foreground;
    final sub = theme.textTheme.bodySmall?.color ?? PulseColors.mutedForeground;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final people = state.peopleFor(_query);
        final strings = AppStrings(state.language);
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            appBar: AppBar(
              title: Text(strings.navChats),
              bottom: TabBar(
                labelColor: ink,
                unselectedLabelColor: sub,
                indicatorColor: ink,
                dividerColor: theme.dividerColor,
                tabs: [
                  _tab(strings.messagesTitle, state.totalUnread),
                  _tab(strings.t('notifications'), state.unreadActivityCount),
                ],
              ),
            ),
            body: TabBarView(
              // Sideways swipes move between the app's main pages.
              physics: const NeverScrollableScrollPhysics(),
              children: [
                if (PulseAuth.isAvailable && !PulseAuth.isSignedIn)
                  SignInPrompt(
                    icon: Icons.lock_outline_rounded,
                    title: strings.t('signin_chat'),
                    text: strings.t('signin_chat_sub'),
                    language: state.language,
                  )
                else
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: ListView(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                            child: TextField(
                              controller: _searchController,
                              decoration: InputDecoration(
                                hintText: strings.t('search_people'),
                                prefixIcon: const Icon(Icons.search_rounded),
                                suffixIcon: _query.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Clear search',
                                        icon: const Icon(Icons.clear_rounded),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _query = '');
                                        },
                                      ),
                              ),
                              onChanged: (value) {
                                setState(() => _query = value);
                                state.searchPeople(value);
                              },
                            ),
                          ),
                          for (final person in people)
                            _contactTile(context, person),
                          if (people.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                _query.trim().isEmpty
                                    ? strings.t('no_chats')
                                    : strings.nothingFoundFor(_query.trim()),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: sub),
                              ),
                            ),
                          if (_query.trim().isEmpty) ...[
                            if (state.suggestedPeople.isNotEmpty)
                              _sectionTitle(strings.t('suggested_people')),
                            for (final person in state.suggestedPeople)
                              _contactTile(context, person),
                            _sectionTitle(strings.t('suggested_reporters')),
                            for (final reporter in state.suggestedReporters)
                              ListTile(
                                leading: ContactAvatar(
                                  name: reporter.name,
                                  handle: reporter.handle,
                                  colorSeed: reporter.handle.length,
                                  radius: 22,
                                ),
                                title: Text(
                                  reporter.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  reporter.favoriteCategories
                                      .map(strings.categoryLabel)
                                      .join(', '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: FollowButton(
                                  state: state,
                                  handle: reporter.handle,
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => UserProfilePage(
                                      handle: reporter.handle,
                                      state: state,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: NotificationsView(state: state),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// One DM thread
// ---------------------------------------------------------------------------

class ChatThreadPage extends StatefulWidget {
  const ChatThreadPage({super.key, required this.state, required this.contact});

  final AppState state;
  final DemoContact contact;

  @override
  State<ChatThreadPage> createState() => _ChatThreadPageState();
}

class _ChatThreadPageState extends State<ChatThreadPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String? _replyToNewsId;

  AppState get state => widget.state;

  @override
  void initState() {
    super.initState();
    state.setActiveContact(widget.contact.id);
    state.markContactRead(widget.contact.id);
    // An alert would cover the message box.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  @override
  void dispose() {
    if (state.activeContactId == widget.contact.id) {
      state.setActiveContact(null);
    }
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    final text = _controller.text;
    if (text.trim().isEmpty && _replyToNewsId == null) return;
    state.sendDmText(widget.contact.id, text, replyToNewsId: _replyToNewsId);
    _controller.clear();
    setState(() => _replyToNewsId = null);
    _scrollToBottom();
  }

  void _toggleReaction(DmMessage message, String emoji) {
    state.toggleDmReaction(widget.contact.id, message, emoji);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        final theme = Theme.of(context);
        final ink = theme.textTheme.bodyLarge?.color ?? PulseColors.foreground;
        final sub =
            theme.textTheme.bodySmall?.color ?? PulseColors.mutedForeground;
        final messages = state.threadFor(widget.contact.id);
        return Scaffold(
          appBar: AppBar(
            title: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UserProfilePage(
                    handle: widget.contact.handle,
                    state: state,
                  ),
                ),
              ),
              child: Row(
                children: [
                  ContactAvatar(
                    name: widget.contact.name,
                    handle: widget.contact.handle,
                    colorSeed: widget.contact.colorSeed,
                    radius: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.contact.name,
                          style: const TextStyle(fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.contact.handle,
                          style: TextStyle(fontSize: 12, color: sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              IconButton(
                tooltip: state.isMuted(widget.contact.id)
                    ? 'Turn notifications on'
                    : 'Turn off notifications',
                icon: Icon(
                  state.isMuted(widget.contact.id)
                      ? Icons.notifications_off_outlined
                      : Icons.notifications_none_rounded,
                ),
                onPressed: () {
                  final wasMuted = state.isMuted(widget.contact.id);
                  state.toggleMute(widget.contact.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        wasMuted
                            ? 'Notifications on for ${widget.contact.handle}'
                            : 'Notifications off for ${widget.contact.handle}',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  Expanded(
                    child: messages.isEmpty
                        ? Center(
                            child: Text(
                              'No messages yet.\nShare a news card from the feed!',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: sub),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(12),
                            itemCount: messages.length,
                            itemBuilder: (context, index) =>
                                _buildMessage(messages[index], ink, sub),
                          ),
                  ),
                  if (_replyToNewsId != null)
                    Container(
                      width: double.infinity,
                      color: theme.colorScheme.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.reply_rounded,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Replying to a shared news card',
                              style: TextStyle(color: ink),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () =>
                                setState(() => _replyToNewsId = null),
                          ),
                        ],
                      ),
                    ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(2000),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Message',
                                hintText: 'Type a message…',
                              ),
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.send_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            onPressed: _send,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessage(DmMessage message, Color ink, Color sub) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final align = message.fromMe
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final bubbleColor = message.fromMe
        ? PulseColors.accent
        : (isDark ? PulseColors.surfaceDark : PulseColors.muted);
    final textColor = message.fromMe ? Colors.white : ink;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: align,
        children: [
          if (message.text != null && message.text!.isNotEmpty)
            Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.75,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                message.text!,
                style: TextStyle(color: textColor, height: 1.3),
              ),
            ),
          if (message.newsId != null) ...[
            if (message.text != null && message.text!.isNotEmpty)
              const SizedBox(height: 6),
            _NewsMiniCard(
              state: state,
              newsId: message.newsId!,
              onReply: () => setState(() => _replyToNewsId = message.newsId),
            ),
          ],
          // Emoji reactions (PRD: 🔥 😂 😮)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final emoji in const ['🔥', '😂', '😮'])
                  InkWell(
                    onTap: () => _toggleReaction(message, emoji),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        '$emoji ${message.reactions[emoji] ?? 0}',
                        style: TextStyle(
                          fontSize: 13,
                          color: state.hasReacted(message.id, emoji)
                              ? Theme.of(context).colorScheme.primary
                              : sub,
                          fontWeight: state.hasReacted(message.id, emoji)
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Rich shared-news mini-card as it appears inside a DM thread.
class _NewsMiniCard extends StatelessWidget {
  const _NewsMiniCard({
    required this.state,
    required this.newsId,
    required this.onReply,
  });

  final AppState state;
  final String newsId;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final card = state.cardById(newsId);
    if (card == null) {
      return const Text('News card unavailable');
    }
    final color = categoryColor(card.category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NewsDetailPage(state: state, card: card),
            ),
          ),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 260,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(14),
                      bottomLeft: Radius.circular(14),
                    ),
                  ),
                  child: Icon(
                    categoryIcon(card.category),
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.category.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                        const SizedBox(height: 3),
                        TranslatedText(
                          card.headline,
                          language: state.language,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        TextButton.icon(
          onPressed: onReply,
          icon: const Icon(Icons.reply_rounded, size: 14),
          label: const Text(
            'Reply to this card',
            style: TextStyle(fontSize: 12),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Full news card opened from a DM mini-card
// ---------------------------------------------------------------------------

class NewsDetailPage extends StatefulWidget {
  const NewsDetailPage({super.key, required this.state, required this.card});

  final AppState state;
  final NewsCard card;

  @override
  State<NewsDetailPage> createState() => _NewsDetailPageState();
}

class _NewsDetailPageState extends State<NewsDetailPage> {
  final ValueNotifier<bool> _photoOnly = ValueNotifier(false);

  @override
  void dispose() {
    _photoOnly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('News')),
      body: NewsCardView(
        card: widget.card,
        state: widget.state,
        photoOnly: _photoOnly,
      ),
    );
  }
}

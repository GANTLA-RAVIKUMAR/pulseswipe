// Instagram-style DMs (PRD section C): contact list, chat threads with
// rich shared news cards, emoji reactions, and reply-to-a-card.

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'demo_data.dart';
import 'demo_data_generated.dart';
import 'feed_page.dart';
import 'localization.dart';
import 'models.dart';
import 'theme.dart';
import 'user_profile_page.dart';

// ---------------------------------------------------------------------------
// DM list
// ---------------------------------------------------------------------------

class DmListPage extends StatelessWidget {
  const DmListPage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(AppStrings(state.language).messagesTitle)),
          body: ListView(
            children: [
              for (final contact in seedContacts) ...[
                ListTile(
                  leading: ContactAvatar(
                    name: contact.name,
                    colorSeed: contact.colorSeed,
                    radius: 26,
                  ),
                  title: Text(
                    contact.name,
                    style: TextStyle(
                      fontWeight: state.unreadFor(contact) > 0
                          ? FontWeight.bold
                          : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    [
                      contact.handle,
                      state.lastPreviewFor(contact),
                      if (state.lastTimeFor(contact) != null)
                        state.lastTimeFor(contact)!,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: state.unreadFor(contact) > 0
                      ? CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.red,
                          child: Text(
                            '${state.unreadFor(contact)}',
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
                        builder: (_) =>
                            ChatThreadPage(state: state, contact: contact),
                      ),
                    );
                  },
                ),
              ],
              const Divider(height: 1),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Suggested people',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: PulseColors.foreground,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '100 dummy users with favourite categories — tap to message, or find them in Share search.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PulseColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              for (final user in seedDummyUsers)
                ListTile(
                  leading: ContactAvatar(
                    name: user.name,
                    colorSeed: user.handle.length,
                    radius: 26,
                  ),
                  title: Text(
                    user.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${user.handle} • ${user.city} • ${user.favoriteLabels}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    final contact = user.toContact();
                    state.markContactRead(contact.id);
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ChatThreadPage(state: state, contact: contact),
                      ),
                    );
                  },
                ),
            ],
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
  final Set<String> _reacted = {};
  String? _replyToNewsId;

  AppState get state => widget.state;

  @override
  void dispose() {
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
    final key = '${message.id}|$emoji';
    setState(() {
      if (_reacted.contains(key)) {
        _reacted.remove(key);
        final count = (message.reactions[emoji] ?? 1) - 1;
        if (count <= 0) {
          message.reactions.remove(emoji);
        } else {
          message.reactions[emoji] = count;
        }
      } else {
        _reacted.add(key);
        message.reactions[emoji] = (message.reactions[emoji] ?? 0) + 1;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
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
                          style: const TextStyle(
                            fontSize: 12,
                            color: PulseColors.mutedForeground,
                          ),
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
          body: Column(
            children: [
              Expanded(
                child: messages.isEmpty
                    ? const Center(
                        child: Text(
                          'No messages yet.\nShare a news card from the feed!',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: (context, index) =>
                            _buildMessage(messages[index]),
                      ),
              ),
              if (_replyToNewsId != null)
                Container(
                  width: double.infinity,
                  color: PulseColors.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.reply_rounded,
                        size: 16,
                        color: PulseColors.accent,
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text('Replying to a shared news card'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setState(() => _replyToNewsId = null),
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
                          decoration: const InputDecoration(
                            labelText: 'Message',
                            hintText: 'Type a message…',
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.send_rounded,
                          color: PulseColors.accent,
                        ),
                        onPressed: _send,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMessage(DmMessage message) {
    final align = message.fromMe
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final bubbleColor = message.fromMe ? PulseColors.accent : PulseColors.muted;
    final textColor = message.fromMe ? Colors.white : Colors.black87;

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
                          color: _reacted.contains('${message.id}|$emoji')
                              ? PulseColors.accent
                              : PulseColors.mutedForeground,
                          fontWeight: _reacted.contains('${message.id}|$emoji')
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.black12),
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

class NewsDetailPage extends StatelessWidget {
  const NewsDetailPage({super.key, required this.state, required this.card});

  final AppState state;
  final NewsCard card;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('News')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: NewsCardView(card: card, state: state),
        ),
      ),
    );
  }
}

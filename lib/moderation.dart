// Long-press menus: reporting posts and comments of others, changing and
// deleting one's own.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'feed_page.dart' show showShareSheet;
import 'localization.dart';
import 'models.dart';

/// Long press on a story: share or delete an own post, report any other.
void showPostMenu(BuildContext context, AppState state, NewsCard card) {
  HapticFeedback.mediumImpact();
  if (state.isOwnPost(card)) {
    unawaited(_showOwnPostMenu(context, state, card));
  } else {
    unawaited(
      _showReportSheet(
        context,
        state,
        title: 'report_post',
        send: (reason, details) => state.report(
          type: 'post',
          id: card.id,
          reason: reason,
          details: details,
        ),
      ),
    );
  }
}

Future<void> _showOwnPostMenu(
  BuildContext context,
  AppState state,
  NewsCard card,
) {
  final strings = AppStrings(state.language);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final danger = Theme.of(sheetContext).colorScheme.error;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.send_rounded),
              title: Text(strings.t('share')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                showShareSheet(context, state, card);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: danger),
              title: Text(strings.t('delete'), style: TextStyle(color: danger)),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_confirmDeletePost(context, state, card));
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Long press on a comment: edit or delete an own one, report any other.
void showCommentMenu(
  BuildContext context,
  AppState state,
  NewsCard card,
  CardComment comment,
) {
  HapticFeedback.mediumImpact();
  if (!state.isOwnComment(comment)) {
    unawaited(
      _showReportSheet(
        context,
        state,
        title: 'report_comment',
        send: (reason, details) => state.report(
          type: 'comment',
          id: comment.id,
          reason: reason,
          details: details,
        ),
      ),
    );
    return;
  }
  final strings = AppStrings(state.language);
  unawaited(
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(strings.t('edit_comment')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_editComment(context, state, card, comment));
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: Text(
                strings.t('delete_comment'),
                style: TextStyle(
                  color: Theme.of(sheetContext).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(
                  _try(
                    context,
                    strings,
                    () => state.deleteComment(card, comment),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

/// Runs [change]; a failure is told in a dialog, which also shows above an
/// open sheet.
Future<bool> _try(
  BuildContext context,
  AppStrings strings,
  Future<void> Function() change,
) async {
  try {
    await change();
    return true;
  } catch (e) {
    debugPrint('Change failed: $e');
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(strings.t('try_later')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.t('ok')),
            ),
          ],
        ),
      );
    }
    return false;
  }
}

Future<void> _confirmDeletePost(
  BuildContext context,
  AppState state,
  NewsCard card,
) async {
  final strings = AppStrings(state.language);
  final sure = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(strings.t('delete_post')),
      content: Text('${card.headline}\n\n${strings.t('delete_post_note')}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(strings.t('cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(dialogContext).colorScheme.error,
          ),
          child: Text(strings.t('delete')),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  if (await _try(context, strings, () => state.deletePost(card))) {
    messenger.showSnackBar(
      SnackBar(persist: false, content: Text(strings.t('post_deleted'))),
    );
  }
}

Future<void> _editComment(
  BuildContext context,
  AppState state,
  NewsCard card,
  CardComment comment,
) => showDialog<void>(
  context: context,
  builder: (_) => _EditComment(state: state, card: card, comment: comment),
);

class _EditComment extends StatefulWidget {
  const _EditComment({
    required this.state,
    required this.card,
    required this.comment,
  });

  final AppState state;
  final NewsCard card;
  final CardComment comment;

  @override
  State<_EditComment> createState() => _EditCommentState();
}

class _EditCommentState extends State<_EditComment> {
  late final _text = TextEditingController(text: widget.comment.text);
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text == widget.comment.text) return Navigator.of(context).pop();
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.state.editComment(widget.card, widget.comment, text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Comment edit failed: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.state.language);
    return AlertDialog(
      title: Text(strings.t('edit_comment')),
      content: TextField(
        controller: _text,
        autofocus: true,
        minLines: 1,
        maxLines: 6,
        maxLength: 500,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          errorText: _failed ? strings.t('try_later') : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.t('cancel')),
        ),
        FilledButton(
          onPressed: _busy || _text.text.trim().isEmpty ? null : _save,
          child: Text(strings.t('save')),
        ),
      ],
    );
  }
}

// -- Reporting ----------------------------------------------------------------

Future<void> _showReportSheet(
  BuildContext context,
  AppState state, {
  required String title,
  required Future<void> Function(String reason, String details) send,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ReportSheet(
    strings: AppStrings(state.language),
    title: title,
    send: send,
  ),
);

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.strings,
    required this.title,
    required this.send,
  });

  final AppStrings strings;
  final String title;
  final Future<void> Function(String reason, String details) send;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _details = TextEditingController();
  String? _reason;
  bool _busy = false;
  bool _failed = false;
  bool _sent = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  /// A reason is enough; so are words without one.
  bool get _ready =>
      _details.text.trim().isNotEmpty ||
      (_reason != null && _reason != 'other');

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.send(_reason ?? 'other', _details.text.trim());
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      debugPrint('Report failed: $e');
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = widget.strings;
    if (_sent) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                size: 48,
                color: Color(0xFF15803D),
              ),
              const SizedBox(height: 12),
              Text(
                strings.t('report_thanks'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(strings.t('ok')),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final reasons = [
      'false',
      if (widget.title == 'report_post') 'photo',
      'abuse',
      'adult',
      'spam',
      if (widget.title == 'report_post') 'copyright',
      'other',
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  strings.t(widget.title),
                  style: theme.textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 4),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (value) => setState(() => _reason = value),
                child: Column(
                  children: [
                    for (final reason in reasons)
                      RadioListTile<String>(
                        value: reason,
                        enabled: !_busy,
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        title: Text(
                          strings.t('report_$reason'),
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _details,
                      enabled: !_busy,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 500,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: strings.t('report_details'),
                        alignLabelWithHint: true,
                      ),
                    ),
                    if (_failed) ...[
                      Text(
                        strings.t('try_later'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      const SizedBox(height: 8),
                    ],
                    FilledButton(
                      onPressed: _busy || !_ready ? null : _submit,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(strings.t('report_send')),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

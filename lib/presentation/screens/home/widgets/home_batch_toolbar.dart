import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/build_context_x.dart';
import '../../../../data/models/email_model.dart';
import '../../../../data/models/mailbox_model.dart';
import '../../../providers/inbox_provider.dart';

class HomeBatchToolbar extends ConsumerWidget {
  const HomeBatchToolbar({
    super.key,
    required this.selectedEmails,
    required this.mailboxes,
  });

  final List<EmailModel> selectedEmails;
  final List<MailboxModel> mailboxes;
  MailboxModel? _findArchiveMailbox(List<MailboxModel> mailboxes) {
    for (final mailbox in mailboxes) {
      if (mailbox.type == 'archive') {
        return mailbox;
      }
    }
    for (final mailbox in mailboxes) {
      if (mailbox.path.toLowerCase().contains('archive')) {
        return mailbox;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 统一收件箱的多选可能包含多个账户，不能将某一账户的目标路径套用到其他账户。
    final destinations = mailboxes
        .where(
          (box) => selectedEmails.every(
            (m) => m.accountId == box.accountId && m.mailbox != box.path,
          ),
        )
        .toList();
    final archiveTarget = _findArchiveMailbox(destinations);
    return SafeArea(
      top: false,
      child: Material(
        elevation: 12,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: SizedBox(
          height: 72,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                onPressed: () async {
                  final error = await ref
                      .read(inboxProvider.notifier)
                      .markReadBatch(selectedEmails, true);
                  if (!context.mounted) {
                    return;
                  }
                  _showResult(context, error, context.l10n.markRead);
                },
                icon: const Icon(Icons.mark_email_read_outlined),
                tooltip: context.l10n.markRead,
              ),
              IconButton(
                onPressed: () async {
                  final error = await ref
                      .read(inboxProvider.notifier)
                      .markReadBatch(selectedEmails, false);
                  if (!context.mounted) {
                    return;
                  }
                  _showResult(context, error, context.l10n.markUnread);
                },
                icon: const Icon(Icons.mark_email_unread_outlined),
                tooltip: context.l10n.markUnread,
              ),
              IconButton(
                onPressed: () async {
                  final shouldStar = selectedEmails.any(
                    (email) => !email.isStarred,
                  );
                  final error = await ref
                      .read(inboxProvider.notifier)
                      .markStarredBatch(selectedEmails, shouldStar);
                  if (!context.mounted) {
                    return;
                  }
                  _showResult(
                    context,
                    error,
                    shouldStar ? context.l10n.star : context.l10n.unstar,
                  );
                },
                icon: Icon(
                  selectedEmails.every((email) => email.isStarred)
                      ? Icons.star_outline_rounded
                      : Icons.star_rounded,
                ),
                tooltip: selectedEmails.every((email) => email.isStarred)
                    ? context.l10n.unstar
                    : context.l10n.star,
              ),
              IconButton(
                onPressed: archiveTarget == null
                    ? null
                    : () async {
                        final error = await ref
                            .read(inboxProvider.notifier)
                            .moveBatch(selectedEmails, archiveTarget);
                        if (!context.mounted) {
                          return;
                        }
                        _showResult(context, error, context.l10n.archive);
                      },
                icon: const Icon(Icons.archive_outlined),
                tooltip: context.l10n.archive,
              ),
              IconButton(
                onPressed: destinations.isEmpty
                    ? null
                    : () async {
                        final target = await showModalBottomSheet<MailboxModel>(
                          context: context,
                          builder: (_) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: destinations
                                  .map(
                                    (mailbox) => ListTile(
                                      leading: const Icon(
                                        Icons.drive_file_move_outline,
                                      ),
                                      title: Text(mailbox.name),
                                      onTap: () =>
                                          Navigator.of(context).pop(mailbox),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        );
                        if (!context.mounted || target == null) {
                          return;
                        }
                        final error = await ref
                            .read(inboxProvider.notifier)
                            .moveBatch(selectedEmails, target);
                        if (!context.mounted) {
                          return;
                        }
                        _showResult(context, error, context.l10n.batchMove);
                      },
                icon: const Icon(Icons.drive_file_move_outline),
                tooltip: context.l10n.batchMove,
              ),
              IconButton(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: Text(context.l10n.delete),
                      content: Text(context.l10n.batchDeleteConfirm),
                      actions: [
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                          child: Text(context.l10n.cancel),
                        ),
                        FilledButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                          child: Text(context.l10n.delete),
                        ),
                      ],
                    ),
                  );
                  if (!context.mounted || confirmed != true) {
                    return;
                  }
                  final error = await ref
                      .read(inboxProvider.notifier)
                      .deleteBatch(selectedEmails);
                  if (!context.mounted) {
                    return;
                  }
                  _showResult(context, error, context.l10n.delete);
                },
                icon: const Icon(Icons.delete_outline),
                tooltip: context.l10n.delete,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showResult(BuildContext context, String? error, String successLabel) {
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(error ?? successLabel)));
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/build_context_x.dart';
import '../../../../data/models/email_model.dart';
import '../../../../data/models/mailbox_model.dart';
import '../../../providers/inbox_provider.dart';

class HomeMailActionsSheet extends ConsumerWidget {
  const HomeMailActionsSheet({super.key, required this.email});

  final EmailModel email;

  /// 操作失败时也要关闭菜单并说明原因，不能让用户误以为已经生效。
  Future<void> _apply(BuildContext context, Future<String?> action) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await action;
    if (context.mounted) Navigator.of(context).pop();
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mailboxes =
        ref.watch(mailboxProvider).value ?? const <MailboxModel>[];
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.mark_email_read_outlined),
            title: Text(
              email.isRead ? context.l10n.markUnread : context.l10n.markRead,
            ),
            onTap: () => _apply(
              context,
              ref.read(inboxProvider.notifier).markReadBatch([
                email,
              ], !email.isRead),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(context.l10n.delete),
            onTap: () => _apply(
              context,
              ref.read(inboxProvider.notifier).deleteBatch([email]),
            ),
          ),
          ...mailboxes
              .where(
                (mailbox) =>
                    mailbox.accountId == email.accountId &&
                    mailbox.path != email.mailbox,
              )
              .map(
                (mailbox) => ListTile(
                  leading: const Icon(Icons.drive_file_move_outline),
                  title: Text('${context.l10n.batchMove}: ${mailbox.name}'),
                  onTap: () => _apply(
                    context,
                    ref.read(inboxProvider.notifier).moveBatch([
                      email,
                    ], mailbox),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/extensions/build_context_x.dart';
import '../../../../data/models/account_model.dart';
import '../../../../data/models/mailbox_model.dart';
import '../../../providers/account_provider.dart';
import '../../../providers/inbox_provider.dart';

class HomeSidebar extends ConsumerWidget {
  const HomeSidebar({
    super.key,
    required this.accountsAsync,
    required this.mailboxesAsync,
  });

  final AsyncValue<List<AccountModel>> accountsAsync;
  final AsyncValue<List<MailboxModel>> mailboxesAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountId = ref.watch(selectedAccountIdProvider);
    final path = ref.watch(selectedMailboxProvider) ?? 'INBOX';
    final accounts = {
      for (final account in accountsAsync.value ?? const <AccountModel>[])
        account.id: account,
    };

    void select(int? id, {String? folder}) {
      openMailbox(ref, id, path: folder);
      Scaffold.of(context).closeDrawer();
    }

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        ListTile(
          leading: const Icon(Icons.all_inbox_rounded),
          title: Text(context.l10n.allInboxes),
          selected: accountId == null,
          onTap: () => select(null),
        ),
        for (final account in accounts.values)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(account.color),
              child: Text(account.displayName.characters.take(1).toString()),
            ),
            title: Text(
              account.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              account.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            selected: accountId == account.id,
            onTap: () => select(account.id),
          ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            context.l10n.folders,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        mailboxesAsync.when(
          data: (mailboxes) => Column(
            children: [
              for (final mailbox in mailboxes)
                if (accounts.containsKey(mailbox.accountId) &&
                    (accountId == null || accountId == mailbox.accountId))
                  ListTile(
                    leading: const Icon(Icons.folder_open_rounded),
                    title: Text(mailbox.name),
                    subtitle: accountId == null
                        ? Text(
                            accounts[mailbox.accountId]!.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    selected:
                        accountId == mailbox.accountId && path == mailbox.path,
                    onTap: () =>
                        select(mailbox.accountId, folder: mailbox.path),
                    trailing: mailbox.unreadCount > 0
                        ? Text(mailbox.unreadCount.toString())
                        : null,
                  ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (error, _) => Text(context.l10n.loadingFailed('$error')),
        ),
      ],
    );
  }
}

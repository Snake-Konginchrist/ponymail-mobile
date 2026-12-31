import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/extensions/build_context_x.dart';
import '../../../data/models/email_model.dart';
import '../../../data/models/mailbox_model.dart';
import '../../providers/account_provider.dart';
import '../../providers/inbox_provider.dart';
import 'widgets/home_account_switcher.dart';
import 'widgets/home_batch_toolbar.dart';
import 'widgets/home_inbox_list.dart';
import 'widgets/home_sidebar.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountProvider);
    final currentAccount = ref.watch(currentAccountProvider);
    final inbox = ref.watch(inboxProvider);
    final folders = ref.watch(mailboxProvider);
    final path = ref.watch(selectedMailboxProvider);
    final selected = ref.watch(selectedEmailsProvider);
    final selection = ref.read(selectedEmailsProvider.notifier);
    final visible = inbox.value ?? const <EmailModel>[];
    final allSelected =
        visible.isNotEmpty &&
        visible.every((email) => selected.containsKey(email.id));
    final mailboxes = folders.value ?? const <MailboxModel>[];
    final title = path == null
        ? currentAccount?.displayName ?? context.l10n.allInboxes
        : mailboxes.where((m) => m.path == path).firstOrNull?.name ?? path;
    final sidebar = HomeSidebar(
      accountsAsync: accounts,
      mailboxesAsync: folders,
    );
    final list = Expanded(child: HomeInboxList(inboxAsync: inbox));
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 600;

        return Scaffold(
          drawer: wide ? null : Drawer(child: SafeArea(child: sidebar)),
          appBar: AppBar(
            leading: selected.isNotEmpty
                ? IconButton(
                    onPressed: selection.clear,
                    icon: const Icon(Icons.close),
                    tooltip: context.l10n.clearSelection,
                  )
                : null,
            title: Text(
              selected.isEmpty
                  ? title
                  : context.l10n.selectedCount(selected.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (selected.isNotEmpty)
                IconButton(
                  onPressed: allSelected
                      ? selection.clear
                      : () => selection.replaceAll(visible),
                  icon: Icon(
                    allSelected ? Icons.remove_done_outlined : Icons.select_all,
                  ),
                  tooltip: allSelected
                      ? context.l10n.clearSelection
                      : context.l10n.selectAll,
                )
              else ...[
                IconButton(
                  onPressed: () => context.push('/search'),
                  icon: const Icon(Icons.search_rounded),
                  tooltip: context.l10n.search,
                ),
                IconButton(
                  onPressed: () => context.push('/compose'),
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: context.l10n.compose,
                ),
                IconButton(
                  onPressed: () => context.push('/settings'),
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: context.l10n.settings,
                ),
              ],
            ],
          ),
          body: SafeArea(
            top: false,
            child: wide
                ? Row(
                    children: [
                      SizedBox(
                        width: (constraints.maxWidth * .35).clamp(224.0, 280.0),
                        child: sidebar,
                      ),
                      const VerticalDivider(width: 1),
                      list,
                    ],
                  )
                : Column(
                    children: [
                      SizedBox(
                        height: 76,
                        child: HomeAccountSwitcher(accountsAsync: accounts),
                      ),
                      list,
                    ],
                  ),
          ),
          bottomNavigationBar: selected.isEmpty
              ? null
              : HomeBatchToolbar(
                  selectedEmails: selected.values.toList()
                    ..sort((a, b) => b.date.compareTo(a.date)),
                  mailboxes: mailboxes,
                ),
        );
      },
    );
  }
}

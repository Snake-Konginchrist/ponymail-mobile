part of 'inbox_provider.dart';

class SelectedMailboxNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(selectedAccountIdProvider);
    return null;
  }

  void select(String? path) => state = path;
}

void openMailbox(WidgetRef ref, int? accountId, {String? path}) {
  ref.read(accountProvider.notifier).selectAccount(accountId);
  ref.read(selectedMailboxProvider.notifier).select(path);
}

class SelectedEmailsNotifier extends Notifier<Map<int, EmailModel>> {
  @override
  Map<int, EmailModel> build() {
    ref.watch(selectedAccountIdProvider);
    ref.watch(selectedMailboxProvider);
    ref.listen(inboxProvider, (_, inbox) {
      if (state.isEmpty || inbox is! AsyncData<List<EmailModel>>) return;
      replaceAll(inbox.value.where((email) => state.containsKey(email.id)));
    });
    return {};
  }

  void toggle(EmailModel email) {
    final next = {...state};
    if (next.containsKey(email.id)) {
      next.remove(email.id);
    } else {
      next[email.id] = email;
    }
    state = next;
  }

  void clear() => state = <int, EmailModel>{};

  void replaceAll(Iterable<EmailModel> emails) {
    state = {for (final email in emails) email.id: email};
  }
}

final selectedMailboxProvider =
    NotifierProvider<SelectedMailboxNotifier, String?>(
      SelectedMailboxNotifier.new,
    );

final selectedEmailsProvider =
    NotifierProvider<SelectedEmailsNotifier, Map<int, EmailModel>>(
      SelectedEmailsNotifier.new,
    );

import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/result.dart';
import '../../data/models/attachment_model.dart';
import '../../data/models/email_model.dart';
import '../../data/models/mailbox_model.dart';
import '../../data/models/search_result_model.dart';
import '../../data/repositories/mail_repository.dart';
import 'account_provider.dart';
import 'app_providers.dart';

part 'inbox_selection.dart';

// 失败信息随本轮邮件发布，切换账户时不会残留上一轮提示。
class IncompleteInbox extends UnmodifiableListView<EmailModel> {
  IncompleteInbox(super.source, this.failedCount);
  final int failedCount;
}

class InboxNotifier extends AsyncNotifier<List<EmailModel>> {
  bool _refreshing = false;
  bool _refreshAgain = false;

  @override
  Future<List<EmailModel>> build() async {
    final repository = ref.watch(mailRepositoryProvider);
    final currentAccount = ref.watch(currentAccountProvider);
    final accounts = ref.watch(accountProvider).value ?? const [];
    final path = ref.watch(selectedMailboxProvider) ?? 'INBOX';
    if (currentAccount == null) {
      if (accounts.isEmpty) return const [];
      String? error;
      var failures = 0;
      for (final account in accounts) {
        final sync = await repository.syncInbox(account);
        if (sync.isSuccess) continue;
        failures++;
        error = sync.failure?.message;
      }
      final cached = (await repository.getInboxEmails()).data ?? const [];
      // 全部账户都同步失败且没有缓存时，不能显示成“没有邮件”。
      if (cached.isEmpty && failures == accounts.length) {
        throw Exception(error);
      }
      return failures == 0 ? cached : IncompleteInbox(cached, failures);
    }
    final sync = await repository.syncInbox(currentAccount, mailboxPath: path);
    if (sync.data != null) return sync.data!;
    final cached = await repository.getInboxEmails(
      accountId: currentAccount.id,
      mailboxPath: path,
    );
    if (cached.data?.isNotEmpty == true) return cached.data!;
    throw Exception(sync.failure?.message);
  }

  Future<void> refreshInbox() async {
    // 由 Riverpod 管理构建，切换账户或文件夹时旧请求自动失效。
    ref.invalidateSelf();
    try {
      await future;
    } catch (_) {
      // 列表通过 AsyncError 展示构建错误。
    }
  }

  /// 收到新邮件时在后台更新，不清空正在浏览的列表。连续到达的邮件合并处理。
  Future<void> refreshQuietly() async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      do {
        _refreshAgain = false;
        final account = ref.read(currentAccountProvider)?.id;
        final path = ref.read(selectedMailboxProvider);
        final next = await AsyncValue.guard(build);
        if (!ref.mounted) return;
        // 期间切换了账户或文件夹时，以新页面自己的同步结果为准。
        final same =
            ref.read(currentAccountProvider)?.id == account &&
            ref.read(selectedMailboxProvider) == path;
        if (same && next.hasValue) state = next;
      } while (_refreshAgain);
    } finally {
      _refreshing = false;
    }
  }

  /// 逐封处理，遇到失败立即停止并返回原因。成功的部分已生效，因此总要刷新。
  Future<String?> _applyBatch(
    List<EmailModel> emails,
    Future<Result<void>> Function(MailRepository repository, EmailModel email)
    action,
  ) async {
    String? error;
    try {
      final repository = ref.read(mailRepositoryProvider);
      for (final email in emails) {
        final result = await action(repository, email);
        if (result.isSuccess) continue;
        error = result.failure?.message ?? '邮件操作失败';
        break;
      }
      await refreshInbox();
    } catch (e) {
      error = '邮件操作失败: $e';
    }
    return error;
  }

  Future<String?> markReadBatch(List<EmailModel> emails, bool read) =>
      _applyBatch(
        emails,
        (repository, email) => repository.markRead(email, read),
      );

  Future<String?> markStarredBatch(List<EmailModel> emails, bool starred) =>
      _applyBatch(
        emails,
        (repository, email) => repository.markStarred(email, starred),
      );

  Future<String?> deleteBatch(List<EmailModel> emails) async {
    final error = await _applyBatch(
      emails,
      (repository, email) => repository.deleteEmail(email),
    );
    if (error == null) ref.read(selectedEmailsProvider.notifier).clear();
    return error;
  }

  Future<String?> moveBatch(
    List<EmailModel> emails,
    MailboxModel target,
  ) async {
    final error = await _applyBatch(
      emails,
      (repository, email) => repository.moveEmail(email, target),
    );
    if (error == null) ref.read(selectedEmailsProvider.notifier).clear();
    return error;
  }
}

final inboxProvider = AsyncNotifierProvider<InboxNotifier, List<EmailModel>>(
  InboxNotifier.new,
);

// 退出详情页即释放，否则在列表里改过的状态再次打开时仍是旧的。
final emailDetailProvider = FutureProvider.autoDispose.family<EmailModel, int>((
  ref,
  emailId,
) async {
  final repository = ref.watch(mailRepositoryProvider);
  final result = await repository.getEmailDetail(emailId);
  if (!result.isSuccess || result.data == null) {
    throw Exception(result.failure?.message ?? 'unknown error');
  }
  return result.data!;
});

final _realtimeSyncProvider = FutureProvider<void>((ref) async {
  final repository = ref.watch(mailRepositoryProvider);
  final current = ref.watch(currentAccountProvider);
  final accounts = ref.watch(accountProvider).value ?? const [];
  final enabled = await ref.watch(
    appPreferencesProvider.selectAsync((value) => value.idlePushEnabled),
  );
  if (!ref.mounted) return;
  if (!enabled) {
    await Future.wait(accounts.map(repository.stopRealtimeSync));
    return;
  }
  for (final account in current == null ? accounts : [current]) {
    await repository.startRealtimeSync(
      account,
      onNewMail: () {
        // 切换账户后旧监听仍会保存邮件，但不再刷新当前列表。
        if (!ref.mounted) return;
        unawaited(ref.read(inboxProvider.notifier).refreshQuietly());
      },
    );
  }
});

final mailboxProvider = FutureProvider<List<MailboxModel>>((ref) async {
  final repository = ref.watch(mailRepositoryProvider);
  final accountId = ref.watch(selectedAccountIdProvider);
  ref.watch(_realtimeSyncProvider.future);
  // 先展示缓存的文件夹。每次列表更新后重新读取，未读数才能跟着变化。
  ref.watch(inboxProvider);
  final result = await repository.getMailboxes(accountId: accountId);
  return result.data ?? const <MailboxModel>[];
});

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String value) => state = value;
}

final searchQueryProvider =
    NotifierProvider.autoDispose<SearchQueryNotifier, String>(
      SearchQueryNotifier.new,
    );

final searchResultProvider = FutureProvider.autoDispose<SearchResultModel>((
  ref,
) async {
  final repository = ref.watch(mailRepositoryProvider);
  final query = ref.watch(searchQueryProvider);
  if (query.trim().isEmpty) {
    return const SearchResultModel(localResults: [], remoteResults: []);
  }
  final account = ref.watch(currentAccountProvider);
  // 等输入停顿后再查询服务器，避免每个字符都排队执行一次远程搜索。
  await Future<void>.delayed(const Duration(milliseconds: 350));
  if (!ref.mounted) {
    return const SearchResultModel(localResults: [], remoteResults: []);
  }
  final result = await repository.searchEmails(query.trim(), account: account);
  if (!result.isSuccess || result.data == null) {
    throw Exception(result.failure?.message ?? 'search failed');
  }
  return result.data!;
});

final attachmentsProvider = FutureProvider.autoDispose
    .family<List<AttachmentModel>, EmailModel>((ref, email) async {
      final repository = ref.watch(mailRepositoryProvider);
      final result = await repository.getAttachments(email);
      if (!result.isSuccess) {
        throw Exception(result.failure?.message ?? '读取附件失败');
      }
      return result.data ?? const <AttachmentModel>[];
    });

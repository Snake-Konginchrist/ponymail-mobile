import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/core/utils/result.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/models/app_preferences.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/models/mailbox_model.dart';
import 'package:ponymail/data/repositories/account_repository.dart';
import 'package:ponymail/data/repositories/mail_repository.dart';
import 'package:ponymail/data/services/app_preferences_service.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';
import 'package:ponymail/presentation/providers/account_provider.dart';
import 'package:ponymail/presentation/providers/app_providers.dart';
import 'package:ponymail/presentation/providers/inbox_provider.dart';
import 'package:enough_mail/enough_mail.dart' show MimeMessage;

import 'mail_test_server.dart';

EmailModel _mail(int id) => MailMessageMapper()
    .toEmailModel(
      MimeMessage.parseFromText('Subject: mail$id\r\n\r\nBody')..uid = id,
      accountId: 1,
      mailboxPath: 'INBOX',
    )
    .copyWith(id: id);

class _Repository implements MailRepository {
  final mails = <EmailModel>[_mail(1)];
  final stopped = <int>[];
  final started = <int>[];
  void Function()? notify;
  bool fail = false;
  int? failedId;
  List<EmailModel> cache = [];
  Completer<Result<List<EmailModel>>>? pending;
  final startedRefresh = Completer<void>();

  @override
  Future<Result<List<EmailModel>>> syncInbox(
    AccountModel account, {
    String mailboxPath = 'INBOX',
  }) async {
    if (account.id == 1 && pending != null) {
      startedRefresh.complete();
      return pending!.future;
    }
    return fail || account.id == failedId
        ? Result.err('同步邮箱失败')
        : Result.ok([...mails]);
  }

  @override
  Future<Result<List<EmailModel>>> getInboxEmails({
    int? accountId,
    String mailboxPath = 'INBOX',
  }) async => Result.ok(cache);

  @override
  Future<Result<List<MailboxModel>>> getMailboxes({int? accountId}) async =>
      Result.ok([
        MailboxModel(
          id: 1,
          accountId: 1,
          name: 'INBOX',
          path: 'INBOX',
          type: 'inbox',
          unreadCount: mails.length,
        ),
      ]);

  @override
  Future<Result<void>> startRealtimeSync(
    AccountModel account, {
    void Function()? onNewMail,
  }) async {
    started.add(account.id);
    notify = onNewMail;
    return Result.ok(null);
  }

  @override
  Future<void> stopRealtimeSync(AccountModel account) async =>
      stopped.add(account.id);

  @override
  Future<Result<void>> deleteEmail(EmailModel email) async =>
      Result.err('邮件操作失败');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AccountList implements AccountRepository {
  @override
  Future<Result<List<AccountModel>>> getAccounts() async =>
      Result.ok([testAccount().copyWith(id: 1)]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Preferences extends AppPreferencesService {
  AppPreferences value = const AppPreferences();

  @override
  Future<AppPreferences> load() async => value;

  @override
  Future<AppPreferences> save(AppPreferences next) async => value = next;
}

void main() {
  late _Repository repository;
  late ProviderContainer container;

  setUp(() {
    repository = _Repository();
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        mailRepositoryProvider.overrideWithValue(repository),
        appPreferencesServiceProvider.overrideWithValue(_Preferences()),
        accountProvider.overrideWithBuild(
          (ref, notifier) async => [
            for (final id in [1, 2]) testAccount().copyWith(id: id),
          ],
        ),
        selectedAccountIdProvider.overrideWithBuild((ref, notifier) => 1),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  test('新邮件到达后列表和未读数自动更新，期间不出现加载状态', () async {
    final states = <AsyncValue<List<EmailModel>>>[];
    container.listen(mailboxProvider, (_, _) {});
    container.listen(inboxProvider, (_, next) => states.add(next));
    await settle();
    expect(repository.started, contains(1));
    expect(container.read(inboxProvider).value, hasLength(1));

    states.clear();
    repository.mails.addAll([_mail(2), _mail(3)]);
    repository.notify!();
    repository.notify!();
    await settle();
    expect(container.read(inboxProvider).value, hasLength(3));
    expect(states, everyElement(isA<AsyncData<List<EmailModel>>>()));
    expect(container.read(mailboxProvider).value!.single.unreadCount, 3);

    // 后台刷新失败时保留原来的列表。
    repository.fail = true;
    repository.notify!();
    await settle();
    expect(container.read(inboxProvider).value, hasLength(3));
  });

  test('关闭实时同步后停止监听，重新打开后恢复', () async {
    container.listen(mailboxProvider, (_, _) {});
    await settle();
    final preferences = container.read(appPreferencesProvider.notifier);
    repository.started.clear();
    await preferences.savePreferences(
      const AppPreferences(idlePushEnabled: false),
    );
    await settle();
    expect(repository.stopped, contains(1));
    expect(repository.started, isEmpty);
    await preferences.savePreferences(const AppPreferences());
    await settle();
    expect(repository.started, [1]);
  });

  test('操作失败时返回原因，全部账户同步失败时不显示为空收件箱', () async {
    container.listen(inboxProvider, (_, _) {});
    await settle();
    final inbox = container.read(inboxProvider.notifier);
    expect(await inbox.deleteBatch([_mail(1)]), '邮件操作失败');

    repository.fail = true;
    container.read(selectedAccountIdProvider.notifier).select(null);
    await settle();
    expect(container.read(inboxProvider).hasError, isTrue);
  });

  test('统一收件箱部分失败时保留邮件，空列表仍有提示，重试成功清除提示', () async {
    await container.read(accountProvider.future);
    container.read(selectedAccountIdProvider.notifier).select(null);
    repository.failedId = 2;
    repository.cache = [_mail(1)];
    final data = await container.read(inboxProvider.future);
    expect((data as IncompleteInbox).failedCount, 1);
    expect(data.single.id, 1);
    final inbox = container.read(inboxProvider.notifier);
    repository.cache = [];
    await inbox.refreshInbox();
    expect(container.read(inboxProvider).requireValue, isA<IncompleteInbox>());
    repository.failedId = null;
    await inbox.refreshInbox();
    expect(
      container.read(inboxProvider).requireValue,
      isNot(isA<IncompleteInbox>()),
    );
  });

  test('手动刷新后切换账户，迟到的旧结果不能覆盖新列表', () async {
    await container.read(accountProvider.future);
    container.listen(inboxProvider, (_, _) {});
    await container.read(inboxProvider.future);
    repository.pending = Completer();
    final refresh = container.read(inboxProvider.notifier).refreshInbox();
    await repository.startedRefresh.future;
    repository.mails[0] = _mail(2);
    container.read(selectedAccountIdProvider.notifier).select(2);
    expect((await container.read(inboxProvider.future)).single.id, 2);
    repository.pending!.complete(Result.ok([_mail(1)]));
    await refresh;
    await container.pump();
    expect(container.read(inboxProvider).requireValue.single.id, 2);
  });

  test('刷新账户列表时停留在全部收件箱', () async {
    final accounts = ProviderContainer(
      overrides: [accountRepositoryProvider.overrideWithValue(_AccountList())],
    );
    addTearDown(accounts.dispose);
    await accounts.read(accountProvider.future);
    expect(accounts.read(selectedAccountIdProvider), 1);
    accounts.read(selectedAccountIdProvider.notifier).select(null);
    await accounts.read(accountProvider.notifier).refresh();
    expect(accounts.read(selectedAccountIdProvider), isNull);
  });
}

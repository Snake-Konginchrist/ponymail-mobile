import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:enough_mail/enough_mail.dart';

import '../models/account_model.dart';
import '../models/attachment_model.dart';
import '../models/compose_request.dart';
import '../models/email_model.dart';
import '../models/mailbox_model.dart';
import '../models/search_result_model.dart';
import 'mail_account_config.dart';
import 'mail_message_mapper.dart';
import 'notification_service.dart';
import 'unseen_status_parser.dart';

part 'mail_runtime_service_actions.dart';
part 'mail_runtime_service_session.dart';

typedef NewMailCallback = Future<int> Function(EmailModel email);

/// [from] 与 [before] 界定本次完整取回的 UID 范围，供缓存核对已删除的邮件。
/// 取回不完整时两者为空，不能据此清理缓存。
typedef MailboxPage = ({List<EmailModel> emails, int? from, int? before});

class MailRuntimeService {
  MailRuntimeService(this._mapper, this._notificationService);

  final MailMessageMapper _mapper;
  final NotificationService _notificationService;
  final Map<int, Future<MailClient>> _clients = {};
  final Map<int, StreamSubscription<MailLoadEvent>> _subscriptions = {};
  final Map<int, Future<void>> _tails = {};
  final Map<int, int> _generations = {};

  Future<MailClient> connect(AccountModel account, String password) async {
    final pending = _clients.putIfAbsent(
      account.id,
      () => _open(account, password),
    );
    try {
      final client = await pending;
      if (_clients[account.id] != pending) {
        throw StateError('Account closed');
      }
      return client;
    } catch (_) {
      if (_clients[account.id] == pending) _clients.remove(account.id);
      throw StateError('Mail connection failed');
    }
  }

  Future<MailClient> _open(AccountModel account, String password) async {
    final client = MailClient(
      buildMailAccount(account, password),
      isLogEnabled: false,
    );
    try {
      await client.connect().timeout(const Duration(seconds: 30));
      return client;
    } catch (_) {
      await _close(client);
      rethrow;
    }
  }

  Future<void> _close(MailClient client) async {
    try {
      await client.disconnect().timeout(const Duration(seconds: 5));
    } catch (_) {
      // 连接已移出缓存，不透传可能包含凭据的异常。
    }
  }

  Future<void> disconnectAccount(int id) async {
    // 排队中的操作仍持有旧服务器和旧密码，断开后不能再用它们重新登录。
    _generations[id] = (_generations[id] ?? 0) + 1;
    final pending = _clients.remove(id);
    final subscription = _subscriptions.remove(id);
    try {
      await subscription?.cancel();
    } catch (_) {
      // 即使事件流已结束，仍要关闭收发连接。
    }
    if (pending == null) return;
    try {
      await _close(await pending);
    } catch (_) {
      // 连接失败时已由 _open 负责关闭。
    }
  }

  /// [known] 是上次的未读数，个别文件夹查询失败时沿用，不谎报为全部已读。
  Future<List<MailboxModel>> syncMailboxes(
    AccountModel account,
    String password, {
    Map<String, int> known = const {},
  }) => _exclusive(account, password, (client) async {
    final mailboxes = await client.listMailboxes();
    final unread = await _unreadCounts(client, mailboxes);
    return [
      for (final box in mailboxes)
        _mapper.toMailboxModel(
          box,
          account.id,
          unreadCount: unread[box.path] ?? known[box.path] ?? 0,
        ),
    ];
  });

  Future<MailboxPage> syncMailbox(
    AccountModel account,
    String password, {
    String mailboxPath = 'INBOX',
    int pageSize = 50,
  }) => _inFolder(account, password, mailboxPath, (client, box) async {
    // SDK 会随新邮件通知修改这个对象，先记下打开文件夹时的状态。
    final exists = box.messagesExists;
    final uidNext = box.uidNext;
    final messages = exists == 0
        ? const <MimeMessage>[]
        : await client.fetchMessages(count: pageSize);
    final uids = messages.map((message) => message.uid).whereType<int>();
    final complete =
        uids.length == messages.length &&
        messages.length >= min(exists, pageSize);
    final before = uidNext ?? (uids.isEmpty ? null : uids.reduce(max) + 1);
    return (
      emails: [
        for (final message in messages)
          _mapper.toEmailModel(
            message,
            accountId: account.id,
            mailboxPath: mailboxPath,
          ),
      ],
      from: !complete
          ? null
          : exists <= pageSize
          ? 1
          : uids.reduce(min),
      before: complete ? before : null,
    );
  });

  Future<SearchResultModel> searchMessages(
    AccountModel account,
    String password,
    String queryText, {
    String mailboxPath = 'INBOX',
  }) => _inFolder(account, password, mailboxPath, (client, _) async {
    final result = await client.searchMessages(
      MailSearch(queryText, SearchQueryType.fromOrSubject),
    );
    return SearchResultModel(
      localResults: const [],
      remoteResults: [
        for (final message in result.messages)
          _mapper.toEmailModel(
            message,
            accountId: account.id,
            mailboxPath: mailboxPath,
          ),
      ],
    );
  });

  Future<void> startRealtimeSync(
    AccountModel account,
    String password, {
    required NewMailCallback onNewMail,
  }) => _exclusive(account, password, (client) async {
    await _subscriptions.remove(account.id)?.cancel();
    if (!client.isConnected || !_clients.containsKey(account.id)) return;
    if (client.selectedMailbox == null) await client.selectInbox();
    _subscriptions[account.id] = client.eventBus.on<MailLoadEvent>().listen((
      event,
    ) async {
      try {
        final email = _mapper.toEmailModel(
          event.message,
          accountId: account.id,
          mailboxPath: event.mailClient.selectedMailbox?.path ?? 'INBOX',
        );
        final id = await onNewMail(email);
        await _notificationService.showNewMail(
          id: id,
          title: email.fromName.isEmpty ? email.fromEmail : email.fromName,
          body: email.subject,
        );
      } catch (_) {
        // 单封邮件处理失败不能中断监听，下次同步时会重新读取。
      }
    });
    if (!client.isPolling()) await client.startPolling(_pollInterval);
  });

  Future<void> stopRealtimeSync(int id) => _queued(id, () async {
    await _subscriptions.remove(id)?.cancel();
    final pending = _clients[id];
    if (pending == null) return;
    try {
      await (await pending).stopPollingIfNeeded();
    } catch (_) {
      // 连接已经失效时，监听也随之停止。
    }
  });
}

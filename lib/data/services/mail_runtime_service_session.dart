part of 'mail_runtime_service.dart';

const _pollInterval = Duration(minutes: 15);

extension _MailRuntimeSession on MailRuntimeService {
  /// 一个账户只有一条 IMAP 连接，“打开文件夹”和随后的读写必须连续执行。
  /// 否则并发的搜索或同步会切走文件夹，后续 UID 指令就可能误删另一封邮件。
  Future<T> _exclusive<T>(
    AccountModel account,
    String password,
    Future<T> Function(MailClient client) action,
  ) =>
      _queued(account.id, () async => action(await connect(account, password)));

  Future<T> _queued<T>(int id, Future<T> Function() action) async {
    final generation = _generations[id];
    final previous = _tails[id];
    final done = Completer<void>();
    _tails[id] = done.future;
    try {
      if (previous != null) await previous;
      if (_generations[id] != generation) throw StateError('Account closed');
      return await action();
    } finally {
      done.complete();
      if (identical(_tails[id], done.future)) _tails.remove(id);
    }
  }

  Future<T> _inFolder<T>(
    AccountModel account,
    String password,
    String path,
    Future<T> Function(MailClient client, Mailbox box) action,
  ) => _exclusive(account, password, (client) async {
    final box = await client.selectMailboxByPath(path);
    try {
      return await action(client, box);
    } finally {
      // 新邮件监听只对当前打开的文件夹有效，用完其他文件夹要回到收件箱。
      if (!box.isInbox && client.isPolling()) {
        try {
          await client.selectInbox();
        } catch (_) {
          // 不影响已经完成的操作，下次同步会重新打开收件箱。
        }
      }
    }
  });

  /// LIST 不返回未读数，需要逐个文件夹查询 STATUS。
  Future<Map<String, int>> _unreadCounts(
    MailClient client,
    List<Mailbox> boxes,
  ) async {
    final imap = client.lowLevelIncomingMailClient;
    if (imap is! ImapClient) return const {};
    // 直接使用底层连接时，SDK 不会替我们暂停 IDLE。
    final polling = client.isPolling();
    if (polling) await client.stopPolling();
    final counts = <String, int>{};
    try {
      for (final box in boxes) {
        if (box.isNotSelectable) continue;
        try {
          final count = await imap.sendCommand(
            unseenStatusCommand(box.encodedPath),
            UnseenStatusParser(),
          );
          counts[box.path] = count;
        } on ImapException {
          // 服务器拒绝查询某个文件夹时，继续查询其余文件夹。
          if (!imap.isConnected) break;
        } catch (_) {
          break;
        }
      }
    } finally {
      if (polling) await client.startPolling(_pollInterval);
    }
    return counts;
  }
}

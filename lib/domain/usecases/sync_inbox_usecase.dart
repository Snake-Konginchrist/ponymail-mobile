import '../../core/utils/result.dart';
import '../../data/database/database.dart';
import '../../data/datasources/remote/imap_service.dart';
import '../../data/models/account_model.dart';
import '../../data/services/mail_message_mapper.dart';

class SyncInboxUseCase {
  SyncInboxUseCase(this._imapService, this._database, this._mapper);

  final ImapService _imapService;
  final AppDatabase _database;
  final MailMessageMapper _mapper;

  Future<Result<int>> execute(AccountModel account, String password) async {
    final conn = await _imapService.connect(account, password);
    if (!conn.isSuccess) return Result.err(conn.failure!.message);

    try {
      final client = conn.data!;
      try {
        final mailbox = await client.selectInbox();
        final count = mailbox.messagesExists.clamp(0, 50);
        if (count == 0) return Result.ok(0);

        final messages = await client.fetchMessages(count: count);
        await _database.upsertEmails([
          for (final message in messages)
            _mapper.toEmailModel(
              message,
              accountId: account.id,
              mailboxPath: 'INBOX',
            ),
        ]);
        return Result.ok(messages.length);
      } finally {
        await client.disconnect();
      }
    } catch (_) {
      return Result.err('收件箱同步失败');
    }
  }
}

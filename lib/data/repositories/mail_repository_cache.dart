part of 'mail_repository_impl.dart';

mixin _MailRepositoryCache implements MailRepository {
  AppDatabase get _database;
  AttachmentCacheService get _attachmentCacheService;

  @override
  Future<Result<List<EmailModel>>> getInboxEmails({
    int? accountId,
    String mailboxPath = 'INBOX',
  }) async {
    try {
      final emails = await _database.getInboxEmails(
        accountId: accountId,
        mailboxPath: mailboxPath,
      );
      return Result.ok(emails);
    } catch (e) {
      return Result.err('读取收件箱失败: $e');
    }
  }

  @override
  Future<Result<List<MailboxModel>>> getMailboxes({int? accountId}) async {
    try {
      final values = await _database.getMailboxModels(accountId: accountId);
      return Result.ok(values);
    } catch (e) {
      return Result.err('读取文件夹失败: $e');
    }
  }

  @override
  Future<Result<CacheSummary>> getAttachmentCacheSummary() async {
    try {
      return Result.ok(await _attachmentCacheService.summarize());
    } catch (e) {
      return Result.err('读取附件缓存失败: $e');
    }
  }

  @override
  Future<Result<void>> clearAttachmentCache() async {
    try {
      await _attachmentCacheService.clear();
      await _database.clearAttachmentCacheMetadata();
      return Result.ok(null);
    } catch (e) {
      return Result.err('清理附件缓存失败: $e');
    }
  }
}

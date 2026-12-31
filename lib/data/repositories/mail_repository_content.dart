part of 'mail_repository_impl.dart';

/// 邮件正文和附件按需下载。列表只保证有邮件头，打开时才补齐内容。
mixin _MailRepositoryContent implements MailRepository {
  AppDatabase get _database;
  AccountRepository get _accountRepository;
  MailRuntimeService get _runtimeService;
  AttachmentCacheService get _attachmentCacheService;

  Future<Result<T>> _withAccountForEmail<T>(
    EmailModel email,
    Future<Result<T>> Function(AccountModel account, String password) action,
  ) async {
    try {
      final accounts = await _database.getAccountModels();
      final account = accounts.firstWhere((item) => item.id == email.accountId);
      final passwordResult = await _accountRepository.getPassword(account);
      if (!passwordResult.isSuccess || passwordResult.data == null) {
        return Result.err(passwordResult.failure!.message);
      }
      return await action(account, passwordResult.data!);
    } catch (_) {
      return Result.err('邮件操作失败');
    }
  }

  @override
  Future<Result<EmailModel>> getEmailDetail(int emailId) async {
    final EmailModel? email;
    try {
      email = await _database.getEmailById(emailId);
    } catch (e) {
      return Result.err('读取邮件详情失败: $e');
    }
    if (email == null) return Result.err('邮件不存在');
    final cached = email;
    if (cached.bodyPlain.isNotEmpty ||
        cached.bodyHtml.isNotEmpty ||
        cached.remoteUid == null) {
      return Result.ok(cached);
    }
    return _withAccountForEmail(cached, (account, password) async {
      final full = await _runtimeService.fetchMessage(
        account,
        password,
        cached,
      );
      if (full == null) return Result.err('邮件已被移动或删除，请刷新');
      return Result.ok((await _database.upsertEmails([full])).single);
    });
  }

  @override
  Future<Result<List<AttachmentModel>>> getAttachments(EmailModel email) async {
    return _withAccountForEmail(email, (account, password) async {
      final cached = await _database.getAttachmentsForEmail(email.id);
      if (cached.isNotEmpty) {
        return Result.ok(cached);
      }
      final attachments = await _runtimeService.fetchAttachments(
        account,
        password,
        email,
      );
      await _database.replaceAttachmentsForEmail(email.id, attachments);
      return Result.ok(await _database.getAttachmentsForEmail(email.id));
    });
  }

  @override
  Future<Result<String?>> downloadAttachment(
    EmailModel email,
    AttachmentModel attachment,
  ) async {
    return _withAccountForEmail(email, (account, password) async {
      if (attachment.localPath.isNotEmpty) {
        final file = File(attachment.localPath);
        if (await file.exists()) {
          return Result.ok(file.path);
        }
      }
      // 本地记录按邮件内的顺序写入，位置与服务器上的附件一一对应。
      final siblings = await _database.getAttachmentsForEmail(email.id);
      final index = siblings.indexWhere((item) => item.id == attachment.id);
      if (index < 0) return Result.err('附件不存在，请重新打开邮件');
      final path = await _runtimeService.downloadAttachment(
        account,
        password,
        email,
        index: index,
        savePath: await _attachmentCacheService.buildPath(
          '${attachment.id}_${attachment.filename}',
        ),
      );
      if (path == null) return Result.err('附件下载失败');
      await _database.upsertAttachment(attachment.copyWith(localPath: path));
      return Result.ok(path);
    });
  }
}

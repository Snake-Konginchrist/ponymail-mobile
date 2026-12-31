part of 'mail_runtime_service.dart';

extension MailRuntimeServiceActions on MailRuntimeService {
  MessageSequence _sequence(EmailModel email) {
    final uid = email.remoteUid;
    if (uid == null || uid < 1) {
      throw StateError('Missing IMAP UID for this mailbox');
    }
    return MessageSequence.fromIds([uid], isUid: true);
  }

  Future<void> markRead(
    AccountModel account,
    String password,
    EmailModel email,
    bool read,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    final sequence = _sequence(email);
    if (read) {
      await client.markSeen(sequence);
    } else {
      await client.markUnseen(sequence);
    }
  });

  Future<void> markStarred(
    AccountModel account,
    String password,
    EmailModel email,
    bool starred,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    final sequence = _sequence(email);
    if (starred) {
      await client.markFlagged(sequence);
    } else {
      await client.markUnflagged(sequence);
    }
  });

  Future<void> deleteMessage(
    AccountModel account,
    String password,
    EmailModel email,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    await client.deleteMessages(_sequence(email));
  });

  Future<int?> moveMessage(
    AccountModel account,
    String password,
    EmailModel email,
    MailboxModel target,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    final boxes = await client.listMailboxes();
    final mailbox = boxes.firstWhere((item) => item.path == target.path);
    final result = await client.moveMessages(_sequence(email), mailbox);
    final targetIds = result.targetSequence;
    if (targetIds == null || !targetIds.isUidSequence) return null;
    return targetIds.toList().singleOrNull;
  });

  Future<void> sendMessage(
    AccountModel account,
    String password,
    ComposeRequest request, {
    EmailModel? replyTo,
  }) async {
    final client = await connect(account, password);
    final builder = _mapper.toMessageBuilder(
      account,
      request,
      replyTo: replyTo,
    );
    for (final path in request.attachmentPaths) {
      final file = File(path);
      await builder.addFile(file, MediaType.guessFromFileName(path));
    }
    final unicode = await client.supports8BitEncoding();
    final encoding = builder.setRecommendedTextEncoding(
      supports8BitMessages: unicode,
    );
    final message = builder.buildMimeMessage();
    await client.sendMessage(
      message,
      appendToSent: false,
      supportUnicode: unicode,
      use8BitEncoding: encoding == TransferEncoding.eightBit,
      recipients: _mapper.toRecipients(request),
    );
    if (request.bcc.isNotEmpty) {
      // 只有自己保存的副本记录密送名单，此时投递已经完成。
      message.setHeader('Bcc', request.bcc.map((a) => a.email).join(', '));
    }
    await _saveToSent(client, message);
  }

  /// 邮件此时已经寄出。保存副本失败不能报成发送失败，否则用户重试或定时队列
  /// 自动重发都会让对方收到重复的邮件。
  Future<void> _saveToSent(MailClient client, MimeMessage message) async {
    try {
      if (client.mailboxes == null) await client.listMailboxes();
      await client.appendMessageToFlag(
        message,
        MailboxFlag.sent,
        flags: [MessageFlags.seen],
      );
    } catch (_) {
      // 服务器没有“已发送”文件夹或拒绝保存时，仅缺少本人的副本。
    }
  }

  Future<MimeMessage?> _fullMessage(MailClient client, EmailModel email) async {
    if (email.remoteUid != null) {
      final messages = await client.fetchMessageSequence(
        _sequence(email),
        fetchPreference: FetchPreference.full,
      );
      return messages.singleOrNull;
    }
    if (email.messageId.isEmpty) return null;
    final result = await client.searchMessages(
      MailSearch(email.messageId, SearchQueryType.allTextHeaders),
    );
    final match = result.messages
        .where(
          (message) =>
              message.decodeHeaderValue('message-id')?.trim() ==
              email.messageId,
        )
        .singleOrNull;
    if (match == null) return null;
    return client.fetchMessageContents(match);
  }

  /// 搜索结果和新邮件通知只带邮件头，打开时再取回完整内容。
  Future<EmailModel?> fetchMessage(
    AccountModel account,
    String password,
    EmailModel email,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    final full = await _fullMessage(client, email);
    if (full == null) return null;
    return _mapper.toEmailModel(
      full,
      accountId: account.id,
      mailboxPath: email.mailbox,
    );
  });

  Future<List<AttachmentModel>> fetchAttachments(
    AccountModel account,
    String password,
    EmailModel email,
  ) => _inFolder(account, password, email.mailbox, (client, _) async {
    final full = await _fullMessage(client, email);
    if (full == null) return const [];
    return _mapper.toAttachmentModels(full, emailId: email.id);
  });

  /// [index] 是附件在邮件中的位置。文件名可能重复或缺失，不能用来定位附件。
  Future<String?> downloadAttachment(
    AccountModel account,
    String password,
    EmailModel email, {
    required int index,
    required String savePath,
  }) => _inFolder(account, password, email.mailbox, (client, _) async {
    final full = await _fullMessage(client, email);
    if (full == null) return null;
    final target = full.findContentInfo().elementAtOrNull(index);
    if (target == null) return null;
    final mimePart = await client.fetchMessagePart(full, target.fetchId);
    final bytes = mimePart.decodeContentBinary();
    if (bytes == null) return null;
    final file = File(savePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  });
}

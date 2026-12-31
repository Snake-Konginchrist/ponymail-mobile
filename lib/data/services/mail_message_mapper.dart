import 'package:enough_mail/enough_mail.dart';

import '../../core/utils/compose_body.dart';
import '../models/account_model.dart';
import '../models/attachment_model.dart';
import '../models/compose_request.dart';
import '../models/email_model.dart';
import '../models/mailbox_model.dart';

class MailMessageMapper {
  static final _messageId = RegExp(r'<[^<>\s]+>');

  /// 密送地址只交给投递信封。SDK 仅删除 Bcc 头的第一行，名单过长折行时，
  /// 其余地址会随正文发给所有人，因此绝不能写入邮件头。
  MessageBuilder toMessageBuilder(
    AccountModel account,
    ComposeRequest request, {
    EmailModel? replyTo,
  }) {
    final body = renderComposeBody(
      request.bodyPlain,
      signature: account.signature,
    );
    final MessageBuilder builder;
    if (request.attachmentPaths.isEmpty) {
      builder = MessageBuilder.prepareMultipartAlternativeMessage(
        plainText: body.plain,
        htmlText: body.html,
      );
    } else {
      // 附件必须与正文并列。直接放进 alternative 会被当成正文的另一个版本。
      builder = MessageBuilder.prepareMultipartMixedMessage()
        ..addMultipartAlternative(plainText: body.plain, htmlText: body.html);
    }
    builder
      ..from = [MailAddress(account.displayName, account.email)]
      ..to = _toMailAddresses(request.to)
      ..cc = _toMailAddresses(request.cc)
      ..subject = request.subject;
    if (replyTo != null) _addThread(builder, replyTo);
    return builder;
  }

  List<MailAddress> toRecipients(ComposeRequest request) =>
      _toMailAddresses([...request.to, ...request.cc, ...request.bcc]);

  List<MailAddress> _toMailAddresses(List<EmailAddressModel> values) => [
    for (final address in values) MailAddress(address.name, address.email),
  ];

  /// 缺少这两个邮件头时，对方的邮箱无法把回信归到原来的会话。
  void _addThread(MessageBuilder builder, EmailModel parent) {
    final id = _messageId.firstMatch(parent.messageId)?.group(0);
    if (id == null) return;
    final chain = [
      for (final match in _messageId.allMatches(parent.threadId))
        if (match.group(0) != id) match.group(0)!,
    ];
    // 会话过长时保留开头和最近的几封，避免邮件头超过服务器限制。
    final kept = chain.length > 10
        ? [chain.first, ...chain.skip(chain.length - 9)]
        : chain;
    builder
      ..setHeader('In-Reply-To', id)
      ..setHeader('References', [...kept, id].join(' '));
  }

  EmailModel toEmailModel(
    MimeMessage message, {
    required int accountId,
    required String mailboxPath,
  }) {
    final plain = message.decodeTextPlainPart() ?? '';
    final html = message.decodeTextHtmlPart() ?? '';
    return EmailModel(
      // 由缓存分配本地 ID，不使用 IMAP 返回顺序。
      id: 0,
      accountId: accountId,
      remoteUid: message.uid,
      messageId: message.decodeHeaderValue('message-id')?.trim() ?? '',
      mailbox: mailboxPath,
      subject: message.decodeSubject() ?? '(无主题)',
      fromName: message.from?.firstOrNull?.personalName ?? '',
      fromEmail: message.from?.firstOrNull?.email ?? '',
      replyTo: message.replyTo?.firstOrNull?.email ?? '',
      to: _mapAddresses(message.to),
      cc: _mapAddresses(message.cc),
      bcc: const [],
      date: message.decodeDate() ?? DateTime.now(),
      preview: _preview(plain, html),
      bodyPlain: plain,
      bodyHtml: html,
      isRead: message.isSeen,
      isStarred: message.isFlagged,
      isDeleted: message.isDeleted,
      isDraft: false,
      labels: _labelsFor(message),
      threadId: message.decodeHeaderValue('references') ?? '',
      hasAttachments: message.hasAttachments(),
    );
  }

  List<AttachmentModel> toAttachmentModels(
    MimeMessage message, {
    required int emailId,
  }) {
    final parts = message.findContentInfo();
    return parts.asMap().entries.map((entry) {
      final info = entry.value;
      return AttachmentModel(
        id: 0,
        emailId: emailId,
        filename: info.fileName ?? 'attachment-${entry.key}',
        mimeType: info.mediaType?.text ?? 'application/octet-stream',
        size: info.size ?? 0,
        localPath: '',
      );
    }).toList();
  }

  MailboxModel toMailboxModel(
    Mailbox mailbox,
    int accountId, {
    required int unreadCount,
  }) {
    return MailboxModel(
      id: 0,
      accountId: accountId,
      name: mailbox.name,
      path: mailbox.path,
      type: _mailboxType(mailbox),
      unreadCount: unreadCount,
    );
  }

  List<EmailAddressModel> _mapAddresses(List<MailAddress>? addresses) {
    return (addresses ?? const <MailAddress>[])
        .map(
          (address) => EmailAddressModel(
            name: address.personalName ?? '',
            email: address.email,
          ),
        )
        .toList();
  }

  String _preview(String plain, String html) {
    final text = plain.isNotEmpty
        ? plain
        : html.replaceAll(RegExp('<[^>]*>'), ' ');
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.length > 120 ? normalized.substring(0, 120) : normalized;
  }

  List<String> _labelsFor(MimeMessage message) {
    final sender = message.from?.firstOrNull?.email.toLowerCase() ?? '';
    if (message.decodeHeaderValue('list-unsubscribe') != null) {
      return const ['subscription'];
    }
    if (sender.contains('noreply') || sender.contains('no-reply')) {
      return const ['notification'];
    }
    if (sender.contains('facebook') || sender.contains('twitter')) {
      return const ['social'];
    }
    return const ['primary'];
  }

  String _mailboxType(Mailbox mailbox) {
    if (mailbox.isInbox) return 'inbox';
    if (mailbox.isSent) return 'sent';
    if (mailbox.isTrash) return 'trash';
    if (mailbox.isArchive) return 'archive';
    if (mailbox.isDrafts) return 'drafts';
    if (mailbox.isJunk) return 'junk';
    return 'custom';
  }
}

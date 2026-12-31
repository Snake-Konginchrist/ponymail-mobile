import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/models/compose_request.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/services/mail_account_config.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';

void main() {
  test('keeps login, sender and recipient addresses distinct from names', () {
    final account = AccountModel(
      id: 1,
      displayName: 'Sender',
      email: 'sender@example.org',
      imapHost: 'imap.example.org',
      imapPort: 993,
      imapSsl: true,
      smtpHost: 'smtp.example.org',
      smtpPort: 465,
      smtpSsl: true,
      passwordKey: 'key',
      color: 0,
      signature: '',
      createdAt: DateTime.utc(2025),
    );
    const request = ComposeRequest(
      accountId: 1,
      to: [
        EmailAddressModel(name: 'Receiver', email: 'to@example.net'),
        EmailAddressModel(name: '', email: 'unnamed@example.net'),
      ],
      cc: [EmailAddressModel(name: 'Copy', email: 'cc@example.net')],
      bcc: [EmailAddressModel(name: 'Blind', email: 'bcc@example.net')],
      subject: 'Subject',
      bodyPlain: 'Body',
      bodyHtml: '<p>Body</p>',
      attachmentPaths: [],
    );
    final config = buildMailAccount(account, '');
    for (final server in [config.incoming, config.outgoing]) {
      expect(
        (server.authentication as PlainAuthentication).userName,
        account.email,
      );
    }
    final builder = MailMessageMapper().toMessageBuilder(account, request);
    void check(MailAddress address, String name, String email) {
      expect(address.personalName, name);
      expect(address.email, email);
    }

    check(config.fromAddress, 'Sender', 'sender@example.org');
    check(builder.from!.single, 'Sender', 'sender@example.org');
    check(builder.to!.first, 'Receiver', 'to@example.net');
    check(builder.to!.last, '', 'unnamed@example.net');
    check(builder.cc!.single, 'Copy', 'cc@example.net');
    // 密送地址只用于投递，不写入对方能看到的邮件头。
    expect(builder.bcc, isNull);
    final recipients = MailMessageMapper().toRecipients(request);
    expect(recipients, hasLength(4));
    check(recipients.last, 'Blind', 'bcc@example.net');
  });
}

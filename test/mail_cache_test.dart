import 'dart:io';

import 'package:drift/native.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/database/database.dart';
import 'package:ponymail/data/models/attachment_model.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/models/mailbox_model.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';

MailboxModel _box(int account, String path) => MailboxModel(
  id: 0,
  accountId: account,
  name: path,
  path: path,
  type: 'custom',
  unreadCount: 0,
);

EmailModel _email(
  int account,
  String folder,
  int? uid, {
  String messageId = 'shared',
}) {
  final message = MimeMessage.parseFromText(
    'From: Sender <sender@example.org>\r\n'
    'To: Recipient <recipient@example.org>\r\n'
    'Message-ID: <$messageId@example.org>\r\n'
    'Subject: $folder\r\n\r\nBody',
  )..uid = uid;
  return MailMessageMapper().toEmailModel(
    message,
    accountId: account,
    mailboxPath: folder,
  );
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('ambiguous Message-ID does not overwrite either known UID', () async {
    final first = _email(1, 'INBOX', 1).copyWith(subject: 'First');
    final second = _email(1, 'INBOX', 2).copyWith(subject: 'Second');
    final known = await db.upsertEmails([first, second]);
    final unknown = _email(1, 'INBOX', null).copyWith(subject: 'Unknown');
    final extra = (await db.upsertEmails([unknown])).single;
    expect(known.map((m) => m.id), isNot(contains(extra.id)));
    expect((await db.upsertEmails([unknown])).single.id, extra.id);
    expect(
      (await db.getInboxEmails()).map((m) => m.subject),
      unorderedEquals(['First', 'Second', 'Unknown']),
    );
  });

  test(
    'refreshing or emptying one account preserves the other account and stable paths',
    () async {
      await db.replaceMailboxes(1, [_box(1, 'INBOX'), _box(1, 'Sent')]);
      await db.replaceMailboxes(2, [_box(2, 'INBOX')]);
      final first = await db.getMailboxModels(accountId: 1);
      final second = await db.getMailboxModels(accountId: 2);
      expect(first, hasLength(2));
      expect(second, hasLength(1));
      expect(
        (await db.getMailboxModels()).map((box) => box.id).toSet(),
        hasLength(3),
      );
      final inboxId = first.singleWhere((box) => box.path == 'INBOX').id;

      await db.replaceMailboxes(1, [
        _box(1, 'Archive'),
        _box(1, 'INBOX').copyWith(unreadCount: 3),
      ]);
      final updated = await db.getMailboxModels(accountId: 1);
      expect(
        updated.map((box) => box.path),
        unorderedEquals(['INBOX', 'Archive']),
      );
      expect(updated.singleWhere((box) => box.id == inboxId).unreadCount, 3);
      await db.replaceMailboxes(1, []);
      expect(await db.getMailboxModels(), second);
      await expectLater(
        db.replaceMailboxes(2, [_box(1, 'Sent')]),
        throwsArgumentError,
      );
      expect(await db.getMailboxModels(), second);
    },
  );

  test(
    'UIDs are scoped to account and path, never page position or Message-ID alone',
    () async {
      final page = [
        _email(1, 'INBOX', 5),
        _email(1, 'INBOX', 6),
        _email(1, 'Sent', 5),
        _email(2, 'INBOX', 5),
      ];
      final first = await db.upsertEmails(page);
      expect(first.map((mail) => mail.id).toSet(), hasLength(4));
      expect(first.every((mail) => mail.id > 0), isTrue);
      final next = await db.upsertEmails([
        _email(1, 'INBOX', 7),
        ...page.reversed.map((mail) => mail.copyWith(id: 1, isRead: true)),
      ]);
      expect(next.skip(1).map((m) => m.id), first.reversed.map((m) => m.id));
      expect(await db.getInboxEmails(), hasLength(5));
      final sent = (await db.getInboxEmails(
        accountId: 1,
        mailboxPath: 'Sent',
      )).single;
      expect(sent.id, first[2].id);
      expect(sent.isRead, isTrue);
      expect(sent.to.single.email, 'recipient@example.org');
    },
  );

  test(
    'missing UID uses a scoped Message-ID and can acquire a UID later',
    () async {
      final one = _email(1, 'INBOX', null);
      final two = _email(1, 'INBOX', null, messageId: 'other');
      final rows = await db.upsertEmails([
        one,
        two,
        one.copyWith(mailbox: 'Sent'),
        one.copyWith(accountId: 2),
      ]);
      expect(rows.map((row) => row.id).toSet(), hasLength(4));
      final saved = (await db.upsertEmails([
        one.copyWith(remoteUid: 12),
      ])).single;
      expect(saved.id, rows.first.id);
      final refreshed = (await db.upsertEmails([one])).single;
      expect(refreshed.id, saved.id);
      expect((await db.getEmailById(saved.id))!.remoteUid, 12);
      expect(await db.getInboxEmails(), hasLength(4));
    },
  );

  test(
    'concurrent envelope and sync writes share one ID without erasing content',
    () async {
      final mail = _email(1, 'INBOX', 50).copyWith(bodyPlain: 'full message');
      final header = mail.copyWith(bodyPlain: '', to: []);
      final writes = await Future.wait([
        db.upsertEmails([mail]),
        db.upsertEmails([header], preserveExisting: true),
      ]);
      expect(writes.first.single.id, writes.last.single.id);
      final saved = (await db.getInboxEmails()).single;
      expect(saved.bodyPlain, 'full message');
      expect(saved.to.single.email, 'recipient@example.org');
    },
  );

  test(
    'attachments retain their parent when the message order changes',
    () async {
      final page = [_email(1, 'INBOX', 1), _email(2, 'INBOX', 1)];
      final saved = await db.upsertEmails(page);
      for (final mail in saved) {
        await db.replaceAttachmentsForEmail(mail.id, [
          AttachmentModel(
            id: 0,
            emailId: mail.id,
            filename: 'file.pdf',
            mimeType: 'application/pdf',
            size: 1,
            localPath: '/account-${mail.accountId}',
          ),
        ]);
      }
      final reversed = await db.upsertEmails(page.reversed.toList());
      final ids = <int>{};
      for (final mail in reversed) {
        final attachment = (await db.getAttachmentsForEmail(mail.id)).single;
        expect(attachment.localPath, '/account-${mail.accountId}');
        ids.add(attachment.id);
      }
      expect(ids, hasLength(2));
    },
  );

  test('已删除的邮件不再出现在本地搜索里', () async {
    await db.upsertEmails([
      _email(1, 'INBOX', 1, messageId: 'a').copyWith(isDeleted: true),
      _email(1, 'INBOX', 2, messageId: 'b'),
    ]);
    final found = await db.searchCachedEmails('inbox');
    expect(found.map((m) => m.remoteUid), [2]);
  });

  test('从上一版升级时补上回信地址列，保留已有邮件', () async {
    final directory = await Directory.systemTemp.createTemp('ponymail-db-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/mail.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await old.upsertEmails([_email(1, 'INBOX', 1)]);
    await old.customStatement('ALTER TABLE emails DROP COLUMN reply_to');
    await old.customStatement('PRAGMA user_version = 2');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final mail = (await upgraded.getInboxEmails()).single;
    expect(mail.subject, 'INBOX');
    expect(mail.replyTo, isEmpty);
  });
}

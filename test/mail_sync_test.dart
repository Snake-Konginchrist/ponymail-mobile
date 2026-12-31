import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/database/database.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/models/compose_request.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/repositories/mail_repository_impl.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';
import 'package:ponymail/data/services/mail_runtime_service.dart';

import 'mail_sync_stubs.dart';
import 'mail_test_server.dart';
import 'scripted_imap.dart';

void main() {
  late SecurityContext tls;
  late AppDatabase db;
  late ScriptedImap imap;
  late MailTestServer server;
  late MailRepositoryImpl repository;
  late AccountModel account;
  late RecordingNotifications notifications;
  final smtpLines = <String>[];

  setUpAll(() async => tls = await localTlsContext());

  setUp(() async {
    smtpLines.clear();
    db = AppDatabase(NativeDatabase.memory());
    final files = await Directory.systemTemp.createTemp('ponymail-files-');
    imap = ScriptedImap({
      'INBOX': {for (var i = 1; i <= 3; i++) i: ScriptedImap.mail('mail$i')},
      'Sent': {1: ScriptedImap.mail('sent1')},
    });
    server = MailTestServer(
      tls,
      smtp: false,
      implicit: true,
      respond: (tag, line) =>
          line.contains(' LOGIN ') ? null : imap.respond(tag, line),
    );
    await server.start();
    var inData = false;
    final smtp = MailTestServer(
      tls,
      smtp: true,
      implicit: true,
      respond: (_, line) {
        if (inData) {
          smtpLines.add(line);
          if (line != '.') return '';
          inData = false;
          return '250 accepted\r\n';
        }
        if (line.startsWith('MAIL') || line.startsWith('RCPT')) {
          smtpLines.add(line);
          return '250 ok\r\n';
        }
        if (line == 'DATA') {
          inData = true;
          return '354 go\r\n';
        }
        return line == 'QUIT' ? '221 bye\r\n' : null;
      },
    );
    await smtp.start();
    notifications = RecordingNotifications();
    final runtime = MailRuntimeService(MailMessageMapper(), notifications);
    final draft = testAccount(imapPort: server.port, smtpPort: smtp.port);
    final id = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            email: draft.email,
            displayName: draft.displayName,
            imapHost: draft.imapHost,
            imapPort: draft.imapPort,
            smtpHost: draft.smtpHost,
            smtpPort: draft.smtpPort,
            passwordKey: draft.passwordKey,
            color: 0,
          ),
        );
    account = (await db.getAccountModels()).singleWhere((a) => a.id == id);
    repository = MailRepositoryImpl(
      db,
      StubAccounts(),
      runtime,
      TempAttachmentCache(files),
    );
    addTearDown(() async {
      await runtime.disconnectAccount(account.id);
      await server.close();
      await smtp.close();
      await db.close();
      await files.delete(recursive: true);
    });
  });

  Future<void> waitFor(bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  test('未读数来自 STATUS，单个文件夹失败时沿用上次的数字', () async {
    expect((await repository.syncInbox(account)).isSuccess, isTrue);
    Future<Map<String, int>> unread() async => {
      for (final box in (await repository.getMailboxes()).data!)
        box.path: box.unreadCount,
    };
    expect(await unread(), {'INBOX': 3, 'Sent': 1});
    imap.rejectSentStatus = true;
    imap.folders['INBOX']!.remove(1);
    await repository.syncInbox(account);
    expect(await unread(), {'INBOX': 2, 'Sent': 1});
  });

  test('服务器上已删除的邮件从缓存移除，其他文件夹和更早的邮件保留', () async {
    await repository.syncInbox(account);
    await repository.syncInbox(account, mailboxPath: 'Sent');
    imap.folders['INBOX']!.remove(2);
    final synced = (await repository.syncInbox(account)).data!;
    expect(synced.map((m) => m.subject), unorderedEquals(['mail1', 'mail3']));
    expect(
      (await repository.getInboxEmails(mailboxPath: 'Sent')).data,
      hasLength(1),
    );

    // 超过一页时，页外的旧邮件没有取回，不能当成已删除。
    imap.folders['INBOX'] = {
      for (var i = 1; i <= 60; i++) i: ScriptedImap.mail('mail$i'),
    };
    await repository.syncInbox(account);
    final all = await db.getInboxEmails(mailboxPath: 'INBOX', limit: 100);
    expect(all.map((m) => m.remoteUid), contains(1));
    expect(all, hasLength(52));
  });

  test('搜索到的旧邮件打开时补齐正文', () async {
    imap.folders['INBOX'] = {
      1: ScriptedImap.mail('old', body: '旧信正文'),
      for (var i = 2; i <= 60; i++) i: ScriptedImap.mail('mail$i'),
    };
    final result = await repository.searchEmails('old', account: account);
    final hit = result.data!.remoteResults.single;
    expect(hit.subject, 'old');
    expect(hit.bodyPlain, isEmpty);
    final detail = await repository.getEmailDetail(hit.id);
    expect(detail.data!.id, hit.id);
    expect(detail.data!.bodyPlain, contains('旧信正文'));

    imap.folders['INBOX']!.remove(1);
    final again = await repository.getEmailDetail(hit.id);
    expect(again.data!.bodyPlain, contains('旧信正文'));
  });

  test('并发操作不会切走彼此的文件夹', () async {
    await repository.syncInbox(account);
    await repository.syncInbox(account, mailboxPath: 'Sent');
    final inbox = (await repository.getInboxEmails()).data!;
    final sent = (await repository.getInboxEmails(mailboxPath: 'Sent')).data!;
    final target = inbox.firstWhere((m) => m.remoteUid == 1);
    final results = await Future.wait([
      repository.markStarred(target, true),
      repository.syncInbox(account, mailboxPath: 'Sent'),
      repository.markRead(sent.single, true),
      repository.searchEmails('old', account: account),
      repository.markRead(target, true),
    ]);
    expect(results.every((r) => r.isSuccess), isTrue);
    expect(imap.stored.map((s) => (s.$1, s.$2)), [
      ('INBOX', 1),
      ('Sent', 1),
      ('INBOX', 1),
    ]);
  });

  test('监听期间的新邮件会入库、通知并触发刷新，查看其他文件夹后仍监听收件箱', () async {
    var changes = 0;
    await repository.syncInbox(account);
    await repository.startRealtimeSync(account, onNewMail: () => changes++);
    await repository.syncInbox(account, mailboxPath: 'Sent');
    await waitFor(() => imap.idling);
    expect(imap.selected, 'INBOX');

    imap.folders['INBOX']![4] = ScriptedImap.mail('fresh');
    server.push('* 4 EXISTS\r\n');
    await waitFor(() => changes == 1 && notifications.titles.isNotEmpty);
    expect(notifications.titles, ['fresh']);
    final synced = (await repository.syncInbox(account)).data!;
    final fresh = synced.singleWhere((m) => m.subject == 'fresh');
    expect(fresh.bodyPlain, contains('Body'));

    await repository.stopRealtimeSync(account);
    expect(imap.idling, isFalse);
  });

  test('保存到已发送失败不算发送失败，回复带会话标识且不泄露密送', () async {
    final parent = (await repository.syncInbox(
      account,
    )).data!.firstWhere((m) => m.subject == 'mail1');
    // 测试服务器拒绝 APPEND，模拟“已寄出但无法保存副本”。
    final result = await repository.sendEmail(
      ComposeRequest(
        accountId: account.id,
        to: const [EmailAddressModel(name: '', email: 'to@example.org')],
        cc: const [],
        bcc: const [EmailAddressModel(name: '', email: 'bcc@example.org')],
        subject: 'Re: mail1',
        bodyPlain: 'one\ntwo',
        bodyHtml: '',
        attachmentPaths: const [],
        replyToEmailId: parent.id,
      ),
    );
    expect(result.isSuccess, isTrue);
    expect(imap.log.where((c) => c.startsWith('APPEND')), hasLength(1));
    expect(smtpLines.where((l) => l.startsWith('RCPT')), [
      'RCPT TO:<to@example.org>',
      'RCPT TO:<bcc@example.org>',
    ]);
    final data = smtpLines.where((l) => !l.startsWith('RCPT')).join('\n');
    expect(data, contains('In-Reply-To: <mail1@example.org>'));
    expect(data, contains('one<br>'));
    expect(data, isNot(contains('bcc@example.org')));
  });

  test('同名或无名的附件各自下载到正确内容', () async {
    imap.folders['INBOX'] = {1: ScriptedImap.mailWithFiles()};
    final mail = (await repository.syncInbox(account)).data!.single;
    final files = (await repository.getAttachments(mail)).data!;
    expect(files, hasLength(3));
    final contents = <String>[];
    for (final file in files) {
      final result = await repository.downloadAttachment(mail, file);
      contents.add((await File(result.data!).readAsString()).trim());
    }
    expect(contents, ['first', 'second', 'third']);
  });
}

import 'dart:io';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/services/account_connection_verifier.dart';
import 'package:ponymail/data/services/app_preferences_service.dart';
import 'package:ponymail/data/services/mail_account_config.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';
import 'package:ponymail/data/services/mail_runtime_service.dart';
import 'package:ponymail/data/services/notification_service.dart';

import 'mail_test_server.dart';

void main() {
  late SecurityContext tls;
  setUpAll(() async => tls = await localTlsContext());

  Future<MailTestServer> serve({
    required bool smtp,
    required bool implicit,
    bool upgrade = true,
    bool reject = false,
  }) async {
    final server = MailTestServer(
      tls,
      smtp: smtp,
      implicit: implicit,
      allowUpgrade: upgrade,
      rejectLogin: reject,
    );
    await server.start();
    addTearDown(server.close);
    return server;
  }

  test(
    'disconnect evicts the live SDK connection before the next login',
    () async {
      final imap = await serve(smtp: false, implicit: true);
      final runtime = MailRuntimeService(
        MailMessageMapper(),
        NotificationService(AppPreferencesService()),
      );
      final account = testAccount(imapPort: imap.port);
      addTearDown(() => runtime.disconnectAccount(account.id));
      final old = await runtime.connect(account, 'test-only');
      expect(old.isConnected, isTrue);
      await runtime.disconnectAccount(account.id);
      expect(old.isConnected, isFalse);
      final next = await runtime.connect(account, 'test-only');
      expect(next, isNot(same(old)));
      expect(imap.commands.where((c) => c == 'tls:LOGIN'), hasLength(2));
    },
  );

  for (final implicit in [true, false]) {
    final mode = implicit ? 'implicit TLS' : 'STARTTLS';
    test(
      '$mode: verifier and SDK client authenticate both transports without sending',
      () async {
        final imap = await serve(smtp: false, implicit: implicit);
        final smtp = await serve(smtp: true, implicit: implicit);
        final account = testAccount(
          imapPort: imap.port,
          smtpPort: smtp.port,
          implicit: implicit,
        );
        final client = MailClient(
          buildMailAccount(account, 'test-only'),
          isLogEnabled: false,
        );
        try {
          await client.connect();
          // 此调用只建立 SMTP 连接并认证，不会提交邮件。
          await client.supports8BitEncoding();
        } finally {
          await client.disconnect();
        }
        await const AccountConnectionVerifier().verify(account, 'test-only');
        expect(imap.commands.where((c) => c == 'tls:LOGIN'), hasLength(2));
        expect(smtp.commands.where((c) => c == 'tls:AUTH'), hasLength(2));
        expect(imap.commands, isNot(contains('clear:LOGIN')));
        expect(
          smtp.commands,
          everyElement(
            isIn(['clear:EHLO', 'clear:STARTTLS', 'tls:EHLO', 'tls:AUTH']),
          ),
        );
        if (!implicit) {
          expect(
            smtp.commands.where((c) => c == 'clear:STARTTLS'),
            hasLength(2),
          );
          expect(
            imap.commands.where((c) => c == 'clear:STARTTLS'),
            hasLength(2),
          );
        }
      },
      timeout: const Timeout(Duration(seconds: 15)),
    );
  }

  for (final outgoing in [false, true]) {
    test(
      'STARTTLS unavailable: no cleartext credentials (${outgoing ? 'SMTP' : 'IMAP'})',
      () async {
        final imap = await serve(
          smtp: false,
          implicit: false,
          upgrade: outgoing,
        );
        final smtp = await serve(smtp: true, implicit: false, upgrade: false);
        final account = testAccount(
          imapPort: imap.port,
          smtpPort: smtp.port,
          implicit: false,
        );
        await expectLater(
          const AccountConnectionVerifier().verify(account, 'test-only'),
          throwsA(
            outgoing ? VerificationFailure.smtp : VerificationFailure.imap,
          ),
        );
        expect(imap.commands, isNot(contains('clear:LOGIN')));
        expect(smtp.commands, isNot(contains('clear:AUTH')));
        if (!outgoing) expect(smtp.commands, isEmpty);
      },
    );
  }

  test('SMTP rejection fails verification even after IMAP login', () async {
    final imap = await serve(smtp: false, implicit: true);
    final smtp = await serve(smtp: true, implicit: true, reject: true);
    final account = testAccount(imapPort: imap.port, smtpPort: smtp.port);
    await expectLater(
      const AccountConnectionVerifier().verify(account, 'test-only'),
      throwsA(VerificationFailure.smtp),
    );
    expect(imap.commands, contains('tls:LOGIN'));
    expect(smtp.commands, ['tls:EHLO', 'tls:AUTH']);
  });
}

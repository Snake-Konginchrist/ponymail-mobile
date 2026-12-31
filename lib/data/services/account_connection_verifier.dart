import 'package:enough_mail/enough_mail.dart';

import '../models/account_model.dart';
import 'mail_account_config.dart';

enum VerificationFailure { imap, smtp }

class AccountConnectionVerifier {
  const AccountConnectionVerifier();

  static const _timeout = Duration(seconds: 15);

  Future<void> verify(AccountModel account, String password) async {
    final config = buildMailAccount(account, password);
    final imap = ImapClient(isLogEnabled: false);
    try {
      await imap
          .connectToServer(
            account.imapHost,
            account.imapPort,
            isSecure: account.imapSsl,
            timeout: _timeout,
          )
          .timeout(_timeout);
      await config.incoming.authentication
          .authenticate(config.incoming.serverConfig, imap: imap)
          .timeout(_timeout);
    } catch (_) {
      throw VerificationFailure.imap;
    } finally {
      await _close(imap.disconnect);
    }

    final smtp = SmtpClient(config.outgoingClientDomain, isLogEnabled: false);
    try {
      await smtp
          .connectToServer(
            account.smtpHost,
            account.smtpPort,
            isSecure: account.smtpSsl,
            timeout: _timeout,
          )
          .timeout(_timeout);
      final greeting = await smtp.ehlo().timeout(_timeout);
      if (greeting.code != 250) throw VerificationFailure.smtp;
      await config.outgoing.authentication
          .authenticate(config.outgoing.serverConfig, smtp: smtp)
          .timeout(_timeout);
    } catch (_) {
      throw VerificationFailure.smtp;
    } finally {
      await _close(smtp.disconnect);
    }
  }

  Future<void> _close(Future<void> Function() disconnect) async {
    try {
      await disconnect().timeout(const Duration(seconds: 3));
    } catch (_) {
      // 连接关闭失败时也不暴露原始协议异常。
    }
  }
}

import 'package:enough_mail/enough_mail.dart';

import '../models/account_model.dart';

MailAccount buildMailAccount(AccountModel account, String password) {
  // 禁用 SDK 允许明文回退的自动升级，改由认证钩子强制执行 STARTTLS。
  SocketType transport(bool implicitTls) =>
      implicitTls ? SocketType.ssl : SocketType.plainNoStartTls;
  return MailAccount.fromManualSettingsWithAuth(
    name: account.displayName,
    userName: account.displayName,
    email: account.email,
    auth: _TlsAuthentication(account.email, password),
    incomingHost: account.imapHost,
    outgoingHost: account.smtpHost,
    incomingPort: account.imapPort,
    outgoingPort: account.smtpPort,
    incomingSocketType: transport(account.imapSsl),
    outgoingSocketType: transport(account.smtpSsl),
  );
}

class _TlsAuthentication extends PlainAuthentication {
  const _TlsAuthentication(super.userName, super.password);

  @override
  _TlsAuthentication copyWithUserName(String userName) =>
      _TlsAuthentication(userName, password);

  @override
  _TlsAuthentication copyWith({String? userName, String? password}) =>
      _TlsAuthentication(userName ?? this.userName, password ?? this.password);

  @override
  Future<void> authenticate(
    ServerConfig serverConfig, {
    ImapClient? imap,
    PopClient? pop,
    SmtpClient? smtp,
  }) async {
    if (password.isEmpty ||
        userName.isEmpty ||
        userName.contains(RegExp(r'[\r\n]')) ||
        password.contains(RegExp(r'[\r\n]'))) {
      throw StateError('Invalid credentials');
    }
    if (serverConfig.type == ServerType.imap && imap != null) {
      if (!imap.connectionInfo.isSecure) {
        if (serverConfig.socketType != SocketType.plainNoStartTls) {
          throw StateError('IMAP TLS required');
        }
        if (!imap.serverInfo.supportsStartTls) await imap.capability();
        if (!imap.serverInfo.supportsStartTls) {
          throw StateError('IMAP STARTTLS unavailable');
        }
        // 2.1.7 的 isSecure 仅记录初始状态，必须等待安全套接字握手成功。
        await imap.startTls();
      }
      await imap.login(_quoted(userName), _quoted(password));
      return;
    }
    if (serverConfig.type == ServerType.smtp && smtp != null) {
      if (!smtp.connectionInfo.isSecure) {
        if (serverConfig.socketType != SocketType.plainNoStartTls ||
            !smtp.serverInfo.supportsStartTls) {
          throw StateError('SMTP STARTTLS unavailable');
        }
        // 升级后 SDK 会重新发送 EHLO，不能沿用加密前的能力列表。
        smtp.serverInfo.capabilities.clear();
        smtp.serverInfo.authMechanisms.clear();
        final upgrade = await smtp.startTls();
        if (upgrade.code != 220) throw StateError('SMTP TLS required');
      }
      final mechanism = const [
        AuthMechanism.plain,
        AuthMechanism.login,
        AuthMechanism.cramMd5,
      ].where(smtp.serverInfo.supportsAuth).firstOrNull;
      if (mechanism == null) throw StateError('SMTP AUTH unavailable');
      final response = await smtp.authenticate(userName, password, mechanism);
      if (response.code != 235) throw StateError('SMTP AUTH failed');
      smtp.isLoggedIn = true;
      return;
    }
    throw StateError('Unsupported mail transport');
  }

  // ImapClient.login 会加双引号，但不会转义参数内部的引号及反斜杠。
  String _quoted(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
}

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/services/account_auto_discovery_service.dart';
import 'package:ponymail/data/services/mail_account_config.dart';

void main() {
  final service = AccountAutoDiscoveryService();

  test('exact domain uses implicit TLS and the full email for both logins', () {
    const email = 'User@ShanghaiTech.edu.cn';
    final preset = service.discover(' $email ')!;
    expect(preset.isExactMatch, isTrue);
    final account = AccountModel(
      id: 1,
      displayName: 'User',
      email: email,
      imapHost: preset.imapHost,
      imapPort: preset.imapPort,
      imapSsl: preset.imapSsl,
      smtpHost: preset.smtpHost,
      smtpPort: preset.smtpPort,
      smtpSsl: preset.smtpSsl,
      passwordKey: 'account:$email',
      color: 0,
      signature: '',
      createdAt: DateTime.utc(2025),
    );
    final config = buildMailAccount(account, '');
    expect(config.incoming.serverConfig.hostname, 'imap.shanghaitech.edu.cn');
    expect(config.incoming.serverConfig.port, 993);
    expect(config.outgoing.serverConfig.hostname, 'smtp.shanghaitech.edu.cn');
    expect(config.outgoing.serverConfig.port, 465);
    for (final server in [config.incoming, config.outgoing]) {
      expect(server.serverConfig.socketType, SocketType.ssl);
      expect((server.authentication as PlainAuthentication).userName, email);
    }
  });

  test('does not match subdomains or lookalike domains', () {
    for (final domain in [
      'mail.shanghaitech.edu.cn',
      'shanghaitech.edu.cn.example.org',
      'notshanghaitech.edu.cn',
    ]) {
      expect(service.discover('user@$domain')!.isExactMatch, isFalse);
    }
  });

  test('returns exact preset for common domains', () {
    final result = service.discover('alice@gmail.com');

    expect(result, isNotNull);
    expect(result!.imapHost, 'imap.gmail.com');
    expect(result.smtpHost, 'smtp.gmail.com');
    expect(result.isExactMatch, isTrue);
  });

  test('falls back to domain-based guess for custom domains', () {
    final result = service.discover('team@mail.example.com');

    expect(result, isNotNull);
    expect(result!.imapHost, 'imap.mail.example.com');
    expect(result.smtpHost, 'smtp.mail.example.com');
    expect(result.isExactMatch, isFalse);
  });

  test('returns null for invalid email', () {
    expect(service.discover('invalid-email'), isNull);
    expect(service.discover('user@@shanghaitech.edu.cn'), isNull);
  });
}

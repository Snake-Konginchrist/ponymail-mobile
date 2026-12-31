import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ponymail/data/models/account_model.dart';

Future<SecurityContext> localTlsContext() async {
  // 仅在测试进程内信任一次性回环证书，不写入设备或系统证书库。
  final result = await Process.run('openssl', [
    'req',
    '-x509',
    '-newkey',
    'rsa:2048',
    '-nodes',
    '-days',
    '1',
    '-subj',
    '/CN=localhost',
    '-addext',
    'subjectAltName=IP:127.0.0.1,DNS:localhost',
    '-addext',
    'basicConstraints=critical,CA:FALSE',
    '-addext',
    'extendedKeyUsage=serverAuth',
    '-addext',
    'keyUsage=critical,digitalSignature,keyEncipherment',
    '-keyout',
    '-',
    '-out',
    '-',
  ]);
  if (result.exitCode != 0) throw StateError('生成回环测试证书失败');
  final pem = result.stdout as String;
  final split = pem.indexOf('-----BEGIN CERTIFICATE-----');
  final certificate = utf8.encode(pem.substring(split));
  SecurityContext.defaultContext.setTrustedCertificatesBytes(certificate);
  return SecurityContext()
    ..useCertificateChainBytes(certificate)
    ..usePrivateKeyBytes(utf8.encode(pem.substring(0, split)));
}

AccountModel testAccount({
  int imapPort = 993,
  int smtpPort = 465,
  bool implicit = true,
}) => AccountModel(
  id: 0,
  displayName: 'Local',
  email: 'test@example.org',
  imapHost: '127.0.0.1',
  imapPort: imapPort,
  imapSsl: implicit,
  smtpHost: '127.0.0.1',
  smtpPort: smtpPort,
  smtpSsl: implicit,
  passwordKey: 'ignored',
  color: 0,
  signature: '',
  createdAt: DateTime.utc(2025),
);

class MailTestServer {
  MailTestServer(
    this.context, {
    required this.smtp,
    required this.implicit,
    this.allowUpgrade = true,
    this.rejectLogin = false,
    this.respond,
  });

  final SecurityContext context;
  final bool smtp;
  final bool implicit;
  final bool allowUpgrade;
  final bool rejectLogin;

  /// 登录之后的命令由测试给出应答，返回 null 时沿用默认的拒绝。
  final String? Function(String tag, String line)? respond;
  final commands = <String>[];

  /// 主动推送给客户端，例如 IDLE 期间的新邮件通知。
  void push(String text) => _connections.last.write(text);
  final _connections = <Socket>[];
  late ServerSocket _server;
  int get port => _server.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((socket) async {
      _connections.add(socket);
      final client = implicit
          ? await SecureSocket.secureServer(socket, context)
          : socket;
      if (implicit) _connections.add(client);
      _listen(client);
      client.write(
        smtp
            ? '220 localhost ready\r\n'
            : '* OK [CAPABILITY IMAP4rev1${respond == null ? '' : ' IDLE'}] ready\r\n',
      );
    });
  }

  void _listen(Socket socket) {
    final secure = socket is SecureSocket;
    late StreamSubscription<List<int>> sub;
    var buffer = '';
    sub = socket.listen((bytes) async {
      buffer += utf8.decode(bytes);
      while (buffer.contains('\r\n')) {
        final end = buffer.indexOf('\r\n');
        final line = buffer.substring(0, end);
        buffer = buffer.substring(end + 2);
        final tokens = line.split(' ');
        final tag = tokens.first;
        final cmd = (smtp || tokens.length == 1 ? tag : tokens[1])
            .toUpperCase();
        commands.add('${secure ? 'tls' : 'clear'}:$cmd');
        if (cmd == 'STARTTLS' && allowUpgrade && !secure) {
          sub.pause();
          socket.write(smtp ? '220 Upgrade now\r\n' : '$tag OK Begin TLS\r\n');
          await socket.flush();
          final tls = await SecureSocket.secureServer(socket, context);
          _connections.add(tls);
          await sub.cancel();
          _listen(tls);
          return;
        }
        final scripted = respond?.call(tag, line);
        if (scripted != null) {
          socket.write(scripted);
          continue;
        }
        final upgrade = !secure && allowUpgrade;
        switch (cmd) {
          case 'CAPABILITY':
            socket.write(
              '* CAPABILITY IMAP4rev1${upgrade ? ' STARTTLS' : ''}\r\n$tag OK done\r\n',
            );
          case 'EHLO':
            socket.write(
              '250-localhost\r\n${upgrade ? '250-STARTTLS\r\n' : ''}250 AUTH PLAIN\r\n',
            );
          case 'LOGIN':
            final validLogin =
                line == '$tag LOGIN "test@example.org" "test-only"';
            socket.write(
              secure && validLogin && !rejectLogin
                  ? '$tag OK authenticated\r\n'
                  : '$tag NO denied\r\n',
            );
          case 'AUTH':
            final payload = base64.encode(
              utf8.encode('test@example.org\x00test@example.org\x00test-only'),
            );
            socket.write(
              secure && line == 'AUTH PLAIN $payload' && !rejectLogin
                  ? '235 authenticated\r\n'
                  : '535 denied\r\n',
            );
          default:
            socket.write(
              smtp ? '500 unexpected\r\n' : '$tag BAD unexpected\r\n',
            );
        }
      }
    }, onError: (Object _) => socket.destroy());
  }

  Future<void> close() async {
    await _server.close();
    for (final socket in _connections) {
      socket.destroy();
    }
  }
}

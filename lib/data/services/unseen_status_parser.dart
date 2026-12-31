// SDK 自带的 STATUS 解析只认带引号的文件夹名，而 Dovecot 等服务器会返回
// 不带引号的 INBOX，未读数因此丢失。SDK 没有公开导出解析器基类，只能从内部引入。
// ignore_for_file: implementation_imports
import 'package:enough_mail/src/imap/response.dart';
import 'package:enough_mail/src/private/imap/command.dart';
import 'package:enough_mail/src/private/imap/imap_response.dart';
import 'package:enough_mail/src/private/imap/response_parser.dart';

Command unseenStatusCommand(String encodedPath) => Command(
  'STATUS "$encodedPath" (UNSEEN)',
  writeTimeout: const Duration(seconds: 10),
  responseTimeout: const Duration(seconds: 10),
);

/// 同一时间只有一条 STATUS 在途，因此不必再比对返回的文件夹名。
class UnseenStatusParser extends ResponseParser<int> {
  static final _unseen = RegExp(
    r'\((?:[^()]* )?UNSEEN (\d+)[^()]*\)\s*$',
    caseSensitive: false,
  );
  int? _count;

  @override
  int? parse(ImapResponse imapResponse, Response<int> response) =>
      response.isOkStatus ? _count : null;

  @override
  bool parseUntagged(ImapResponse imapResponse, Response<int>? response) {
    final text = imapResponse.parseText;
    if (!text.toUpperCase().startsWith('STATUS ')) return false;
    final value = _unseen.firstMatch(text)?.group(1);
    if (value != null) _count = int.parse(value);
    return true;
  }
}

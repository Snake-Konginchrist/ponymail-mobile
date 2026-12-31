import 'dart:convert';

/// 只实现客户端会用到的 IMAP 命令，状态保存在内存里，便于核对实际操作的邮件。
class ScriptedImap {
  ScriptedImap(this.folders);

  /// 文件夹名 -> UID -> 邮件原文。
  final Map<String, Map<int, String>> folders;
  final log = <String>[];
  final stored = <(String, int, String)>[];
  String? selected;
  String? _idleTag;
  bool rejectSentStatus = false;

  bool get idling => _idleTag != null;

  static String mail(String subject, {String body = 'Body'}) =>
      'From: Sender <sender@example.org>\r\n'
      'To: test@example.org\r\n'
      'Message-ID: <$subject@example.org>\r\n'
      'Date: Wed, 01 Jan 2025 10:00:00 +0000\r\n'
      'Subject: $subject\r\n'
      'Content-Type: text/plain; charset=utf-8\r\n\r\n$body\r\n';

  /// 三个附件：两个同名，一个没有文件名。
  static String mailWithFiles() {
    String part(String disposition, String text) =>
        '--b\r\nContent-Type: application/octet-stream\r\n'
        'Content-Disposition: $disposition\r\n\r\n$text\r\n';
    return 'From: sender@example.org\r\nMessage-ID: <files@example.org>\r\n'
        'Subject: files\r\nMIME-Version: 1.0\r\n'
        'Content-Type: multipart/mixed; boundary=b\r\n\r\n'
        '--b\r\nContent-Type: text/plain\r\n\r\nBody\r\n'
        '${part('attachment; filename="a.bin"', 'first')}'
        '${part('attachment; filename="a.bin"', 'second')}'
        '${part('attachment', 'third')}--b--\r\n';
  }

  String? respond(String tag, String line) {
    if (tag == 'DONE') {
      final done = _idleTag;
      _idleTag = null;
      return '$done OK done\r\n';
    }
    final text = line.substring(tag.length + 1);
    final upper = text.toUpperCase();
    log.add(text);
    final ok = '$tag OK done\r\n';
    if (upper == 'CAPABILITY') {
      return '* CAPABILITY IMAP4rev1 IDLE\r\n$ok';
    }
    if (upper.startsWith('LIST')) {
      return '${[for (final name in folders.keys) '* LIST (\\HasNoChildren${name == 'Sent' ? r' \Sent' : ''}) "/" $name\r\n'].join()}$ok';
    }
    if (upper.startsWith('STATUS')) {
      final name = RegExp('"([^"]+)"').firstMatch(text)![1]!;
      if (name == 'Sent' && rejectSentStatus) return '$tag NO denied\r\n';
      // 与 Dovecot 相同，不给文件夹名加引号。
      return '* STATUS $name (UNSEEN ${folders[name]!.length})\r\n$ok';
    }
    if (upper.startsWith('SELECT')) {
      selected = RegExp('"([^"]+)"').firstMatch(text)![1]!;
      final uids = folders[selected]!.keys;
      final next = uids.isEmpty ? 1 : uids.last + 1;
      return '* ${uids.length} EXISTS\r\n* 0 RECENT\r\n'
          '* OK [UIDVALIDITY 1] ok\r\n* OK [UIDNEXT $next] ok\r\n'
          '$tag OK [READ-WRITE] done\r\n';
    }
    if (upper == 'CLOSE') {
      selected = null;
      return ok;
    }
    if (upper == 'IDLE') {
      _idleTag = tag;
      return '+ idling\r\n';
    }
    if (upper.startsWith('SEARCH') || upper.startsWith('UID SEARCH')) {
      final uids = folders[selected]!.keys.toList();
      final hits = [
        for (final (index, uid) in uids.indexed)
          if (upper.contains('OLD')
              ? folders[selected]![uid]!.contains('Subject: old')
              : true)
            upper.startsWith('UID') ? uid : index + 1,
      ];
      return '* SEARCH ${hits.join(' ')}\r\n$ok';
    }
    if (upper.startsWith('UID STORE')) {
      final uid = int.parse(text.split(' ')[2]);
      stored.add((selected!, uid, text));
      return ok;
    }
    if (upper.startsWith('FETCH') || upper.startsWith('UID FETCH')) {
      return '${_fetch(text)}$ok';
    }
    return null;
  }

  String _fetch(String text) {
    final byUid = text.toUpperCase().startsWith('UID');
    final set = text.split(' ')[byUid ? 2 : 1];
    final box = folders[selected]!;
    final last = byUid ? (box.isEmpty ? 0 : box.keys.last) : box.length;
    final wanted = <int>{};
    for (final range in set.split(',')) {
      final ends = [
        for (final end in range.split(':')) end == '*' ? last : int.parse(end),
      ];
      for (var i = ends.first; i <= ends.last; i++) {
        wanted.add(i);
      }
    }
    final output = StringBuffer();
    for (final (index, uid) in box.keys.toList().indexed) {
      if (!wanted.contains(byUid ? uid : index + 1)) continue;
      final raw = box[uid]!;
      final size = utf8.encode(raw).length;
      final subject = RegExp(r'Subject: (.*)\r').firstMatch(raw)![1];
      output.write(
        '* ${index + 1} FETCH (UID $uid FLAGS () RFC822.SIZE $size ',
      );
      if (text.contains('ENVELOPE')) {
        output.write(
          'ENVELOPE ("Wed, 01 Jan 2025 10:00:00 +0000" "$subject" '
          '(("Sender" NIL "sender" "example.org")) '
          '(("Sender" NIL "sender" "example.org")) '
          '(("Sender" NIL "sender" "example.org")) '
          '((NIL NIL "test" "example.org")) NIL NIL NIL '
          '"<$subject@example.org>"))\r\n',
        );
      } else if (RegExp(r'BODY\[(\d+)\]').firstMatch(text) case final match?) {
        final index = int.parse(match[1]!);
        final part = raw.split('--b\r\n')[index];
        final content = part
            .split('\r\n\r\n')
            .skip(1)
            .join()
            .split('\r\n')
            .first;
        output.write('BODY[$index] {${content.length}}\r\n$content)\r\n');
      } else {
        output.write('BODY[] {$size}\r\n$raw)\r\n');
      }
    }
    return output.toString();
  }
}

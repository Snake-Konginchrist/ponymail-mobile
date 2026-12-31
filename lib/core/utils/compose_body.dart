import 'dart:convert';

/// 写信框里的格式按钮只插入这几种标签，其余尖括号都是用户输入的普通文字。
final _tag = RegExp(
  r'<(/?)(b|i|ul|li)>|<a href="([^"<>]*)">|</(a)>',
  caseSensitive: false,
);
final _link = RegExp(r'^(https?://|mailto:)\S+$', caseSensitive: false);
const _escape = HtmlEscape(HtmlEscapeMode.element);
const _escapeAttribute = HtmlEscape(HtmlEscapeMode.attribute);

/// 从同一份输入生成纯文本和 HTML 两个版本，签名在发送时才拼入，不写回草稿。
({String plain, String html}) renderComposeBody(
  String source, {
  String signature = '',
}) {
  final text = _normalize(source);
  final sign = _normalize(signature).trim();
  var plain = _plain(text);
  var html = _html(text);
  if (sign.isNotEmpty) {
    plain = plain.isEmpty ? sign : '$plain\n\n$sign';
    html = '${html.isEmpty ? '' : '$html<br><br>\n'}${_text(sign)}';
  }
  return (plain: plain, html: html);
}

String _normalize(String value) => value
    .replaceAll(RegExp(r'\r\n?'), '\n')
    // 列表标签自身已经分行，不再为相邻的换行多插一个空行。
    .replaceAllMapped(
      RegExp(r'(<ul>|</li>|</ul>)\n', caseSensitive: false),
      (match) => match[1]!,
    );

/// HTML 会合并换行和连续空格，必须转成显式标记才能保持原来的段落。
String _text(String value) => _escape
    .convert(value)
    .replaceAll('  ', '&nbsp; ')
    .replaceAll('\n', '<br>\n');

String _html(String source) {
  final output = StringBuffer();
  final open = <String>[];
  var position = 0;
  for (final match in _tag.allMatches(source)) {
    output.write(_text(source.substring(position, match.start)));
    position = match.end;
    final href = match[3];
    if (href != null) {
      // 未填写或不安全的地址只保留文字，不发送一个点不开的链接。
      if (_link.hasMatch(href) && !open.contains('a')) {
        output.write('<a href="${_escapeAttribute.convert(href)}">');
        open.add('a');
      }
      continue;
    }
    final name = (match[2] ?? match[4])!.toLowerCase();
    if (match[1] == '' && match[4] == null) {
      output.write('<$name>');
      open.add(name);
    } else if (open.contains(name)) {
      String last;
      do {
        last = open.removeLast();
        output.write('</$last>');
      } while (last != name);
    }
  }
  output.write(_text(source.substring(position)));
  // 漏写的结束标签不能影响后面的签名。
  for (final name in open.reversed) {
    output.write('</$name>');
  }
  return output.toString();
}

String _plain(String source) {
  final output = StringBuffer();
  String? href;
  var label = 0;
  var position = 0;
  void breakLine() {
    final text = output.toString();
    if (text.isNotEmpty && !text.endsWith('\n')) output.write('\n');
  }

  for (final match in _tag.allMatches(source)) {
    output.write(source.substring(position, match.start));
    position = match.end;
    if (match[3] case final value?) {
      href = _link.hasMatch(value) ? value : null;
      label = output.length;
    } else if (match[4] != null) {
      // 纯文本里看不到链接目标，需要写在文字后面。
      if (href != null && output.toString().substring(label) != href) {
        output.write(' <$href>');
      }
      href = null;
    } else if (match[2]!.toLowerCase() case 'ul' || 'li') {
      breakLine();
      if (match[1] == '' && match[2]!.toLowerCase() == 'li') {
        output.write('- ');
      }
    }
  }
  output.write(source.substring(position));
  return output.toString();
}

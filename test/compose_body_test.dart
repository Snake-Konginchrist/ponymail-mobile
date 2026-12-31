import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/core/utils/compose_body.dart';
import 'package:ponymail/data/models/compose_request.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/services/mail_message_mapper.dart';
import 'package:ponymail/presentation/providers/compose_provider.dart';

import 'mail_test_server.dart';

ComposeRequest _request({
  String body = 'Hello',
  List<EmailAddressModel> bcc = const [],
  List<String> files = const [],
}) => ComposeRequest(
  accountId: 0,
  to: const [EmailAddressModel(name: '', email: 'to@example.org')],
  cc: const [],
  bcc: bcc,
  subject: 'Subject',
  bodyPlain: body,
  bodyHtml: body,
  attachmentPaths: files,
);

MimeMessage _build(ComposeRequest request, {EmailModel? replyTo}) {
  final builder = MailMessageMapper().toMessageBuilder(
    testAccount(),
    request,
    replyTo: replyTo,
  );
  if (request.attachmentPaths.isNotEmpty) {
    builder.addBinary(
      Uint8List.fromList([97, 10, 98]),
      MediaType.fromText('application/pdf'),
      filename: 'a.pdf',
    );
  }
  builder.setRecommendedTextEncoding(supports8BitMessages: true);
  // 重新解析发送的文本，检查的是对方实际收到的内容。
  return MimeMessage.parseFromText(builder.buildMimeMessage().renderMessage());
}

EmailModel _parent({String references = ''}) =>
    MailMessageMapper().toEmailModel(
      MimeMessage.parseFromText(
        'From: Sender <sender@example.org>\r\n'
        'Reply-To: help@example.org\r\n'
        'Message-ID: <parent@example.org>\r\n'
        '${references.isEmpty ? '' : 'References: $references\r\n'}'
        'Subject: Topic\r\n\r\nBody',
      ),
      accountId: 0,
      mailboxPath: 'INBOX',
    );

void main() {
  test('换行、空格和普通尖括号在两个版本里都保留', () {
    final body = renderComposeBody('第一段\r\n\n第二段  a < b <x@y.org>');
    expect(body.plain, '第一段\n\n第二段  a < b <x@y.org>');
    expect(body.html, '第一段<br>\n<br>\n第二段&nbsp; a &lt; b &lt;x@y.org&gt;');
  });

  test('格式标签只进入 HTML，纯文本改用可读的写法', () {
    final body = renderComposeBody(
      '<b>重点</b>\n<ul><li>一</li>\n<li>二</li></ul>'
      '<a href="https://example.org/?a=1&b=2">官网</a>',
    );
    expect(
      body.html,
      '<b>重点</b><br>\n<ul><li>一</li><li>二</li></ul>'
      '<a href="https://example.org/?a=1&amp;b=2">官网</a>',
    );
    expect(body.plain, '重点\n- 一\n- 二\n官网 <https://example.org/?a=1&b=2>');
  });

  test('漏写的结束标签和无效链接不影响签名', () {
    final body = renderComposeBody(
      '<b>未结束 <a href="">空</a><a href="javascript:x">坏</a></i>',
      signature: '小马 <邮差>\n第二行',
    );
    expect(body.html, '<b>未结束 空坏</b><br><br>\n小马 &lt;邮差&gt;<br>\n第二行');
    expect(body.plain, '未结束 空坏\n\n小马 <邮差>\n第二行');
    expect(renderComposeBody('', signature: '签名').plain, '签名');
  });

  test('发出的邮件保留换行，附件与正文并列', () {
    final plain = _build(_request(body: '一\n二'));
    expect(plain.mediaType.sub, MediaSubtype.multipartAlternative);
    expect(plain.decodeTextPlainPart()!.trim(), '一\r\n二');
    expect(plain.decodeTextHtmlPart(), contains('一<br>'));

    final attached = _build(_request(body: '一\n二', files: ['a.pdf']));
    expect(attached.mediaType.sub, MediaSubtype.multipartMixed);
    expect(attached.parts, hasLength(2));
    expect(
      attached.parts!.first.mediaType.sub,
      MediaSubtype.multipartAlternative,
    );
    expect(attached.decodeTextHtmlPart(), contains('一<br>'));
    expect(attached.findContentInfo().single.fileName, 'a.pdf');
  });

  test('密送名单只进入投递信封，不写入邮件头', () {
    final request = _request(
      bcc: [
        for (var i = 0; i < 20; i++)
          EmailAddressModel(name: '', email: 'hidden$i@example.org'),
      ],
    );
    expect(_build(request).renderMessage(), isNot(contains('hidden')));
    expect(MailMessageMapper().toRecipients(request), hasLength(21));
  });

  test('回复带上原邮件标识，长会话只保留首尾', () {
    final single = _build(_request(), replyTo: _parent());
    expect(single.decodeHeaderValue('in-reply-to'), '<parent@example.org>');
    expect(single.decodeHeaderValue('references'), '<parent@example.org>');

    final ids = [for (var i = 0; i < 30; i++) '<m$i@example.org>'];
    final long = _build(
      _request(),
      replyTo: _parent(references: ids.join('\r\n ')),
    );
    final references = RegExp(
      '<[^>]+>',
    ).allMatches(long.decodeHeaderValue('references')!).map((m) => m[0]);
    expect(references, [ids.first, ...ids.skip(21), '<parent@example.org>']);

    final broken = _parent().copyWith(messageId: 'x\r\nBcc: a@example.org');
    final message = _build(_request(), replyTo: broken);
    expect(message.decodeHeaderValue('in-reply-to'), isNull);
  });

  test('回复优先使用 Reply-To，粘贴的地址去掉显示名', () {
    expect(newComposeRequest(0, _parent()).to.single.email, 'help@example.org');
    final parsed = ComposeNotifier().parseAddresses(
      '"Pony" <pony@example.org>; plain@example.org',
    );
    expect(parsed.map((a) => a.email), [
      'pony@example.org',
      'plain@example.org',
    ]);
    expect(parsed.first.name, 'Pony');
  });
}

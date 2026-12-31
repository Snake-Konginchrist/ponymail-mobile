import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/models/compose_request.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/services/compose_draft_store.dart';
import 'package:ponymail/data/services/scheduled_send_service.dart';
import 'package:ponymail/data/services/scheduled_send_store.dart';
import 'package:ponymail/l10n/app_localizations.dart';
import 'package:ponymail/presentation/providers/account_provider.dart';
import 'package:ponymail/presentation/providers/app_providers.dart';
import 'package:ponymail/presentation/providers/compose_provider.dart';
import 'package:ponymail/presentation/screens/compose/compose_screen.dart';

AccountModel _account(int id) => AccountModel(
  id: id,
  email: 'user$id@example.org',
  displayName: 'Account $id',
  imapHost: '',
  imapPort: 993,
  imapSsl: true,
  smtpHost: '',
  smtpPort: 465,
  smtpSsl: true,
  passwordKey: '',
  color: 0,
  signature: '',
  createdAt: DateTime.utc(2025),
);

final _mail = EmailModel(
  id: 8,
  accountId: 1,
  messageId: 'message-id',
  mailbox: 'INBOX',
  subject: '议程',
  fromName: 'Sender',
  fromEmail: 'sender@example.org',
  to: const [],
  cc: const [],
  bcc: const [],
  date: DateTime.utc(2025),
  preview: '',
  bodyPlain: '',
  bodyHtml: '',
  isRead: false,
  isStarred: false,
  isDeleted: false,
  isDraft: false,
  labels: const [],
  threadId: '',
  hasAttachments: false,
);

// 文件读写由真实目录单测覆盖；组件测试隔离文件系统、网络和定时器。
class _Drafts extends ComposeDraftStore {
  final values = <int, ComposeRequest>{};
  bool fail = false;

  @override
  Future<ComposeRequest?> load(int accountId) async => values[accountId];

  @override
  Future<void> save(ComposeRequest draft) async {
    if (fail) throw const FileSystemException();
    values[draft.accountId] = draft;
  }

  @override
  Future<void> clear(int accountId) async {
    values.remove(accountId);
  }
}

class _Delivery extends ScheduledSendService {
  _Delivery() : super(ScheduledSendStore());
  final requests = <ComposeRequest>[];
  bool fail = true;

  @override
  Future<void> schedule(ComposeRequest request) async {
    requests.add(request);
    if (fail) throw StateError('offline');
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _app(
  WidgetTester tester,
  _Drafts store,
  _Delivery service, {
  EmailModel? reply,
}) async {
  await tester.binding.setSurfaceSize(const Size(440, 1300));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountProvider.overrideWithBuild(
          (ref, notifier) async => [_account(1), _account(2)],
        ),
        selectedAccountIdProvider.overrideWithBuild((ref, notifier) => 2),
        composeDraftStoreProvider.overrideWithValue(store),
        scheduledSendServiceProvider.overrideWithValue(service),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ComposeScreen(reply: reply),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'Open');
}

void main() {
  test('并发读写按账户排序，重建存储后可恢复完整草稿但不继承发送时间', () async {
    final dir = await Directory.systemTemp.createTemp('ponymail-compose-');
    addTearDown(() => dir.delete(recursive: true));
    ComposeDraftStore storage() =>
        ComposeDraftStore(directory: () async => dir);
    final store = storage();
    final first = newComposeRequest(1, _mail).copyWith(
      cc: const [EmailAddressModel(name: '', email: 'cc@example.org')],
      bcc: const [EmailAddressModel(name: '', email: 'bcc@example.org')],
      bodyPlain: '内容',
      bodyHtml: '<b>内容</b>',
      attachmentPaths: const ['/tmp/a.pdf'],
      scheduledAt: DateTime.utc(2030),
    );
    final second = newComposeRequest(2, null).copyWith(subject: '另外一封');
    await Future.wait([store.save(first), store.save(second)]);
    final updated = first.copyWith(subject: '更新后的主题', scheduledAt: null);
    expect(await storage().load(1), first.copyWith(scheduledAt: null));
    final saving = store.save(updated);
    expect(await store.load(1), updated);
    await saving;
    await store.clear(1);
    expect(await storage().load(1), isNull);
    expect(await storage().load(2), second);
  });

  testWidgets('默认当前账户，写盘失败不报成功，重试、切换和返回再打开均保留输入', (tester) async {
    final store = _Drafts()..fail = true;
    await _app(tester, store, _Delivery());
    expect(find.text('user2@example.org'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(3), '保留主题');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Draft auto-saved'), findsNothing);
    expect(find.text('Could not save the draft'), findsOneWidget);
    store.fail = false;
    await _tap(tester, 'Could not save the draft');
    expect(find.text('Draft auto-saved'), findsOneWidget);
    await _tap(tester, 'user2@example.org');
    await _tap(tester, 'user1@example.org');
    expect(find.text('保留主题'), findsNothing);
    await _tap(tester, 'user1@example.org');
    await _tap(tester, 'user2@example.org');
    expect(find.text('保留主题'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '马上返回');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tap(tester, 'Open');
    expect(find.text('马上返回'), findsOneWidget);
  });

  testWidgets('已有草稿优先于回复，不混入原信的主题、地址或引用', (tester) async {
    final store = _Drafts();
    final original = newComposeRequest(1, null).copyWith(subject: '旧主题');
    await store.save(original);
    await _app(tester, store, _Delivery(), reply: _mail);
    expect(find.text('旧主题'), findsOneWidget);
    expect(find.text('sender@example.org'), findsNothing);
    expect(store.values[1], original);
  });

  testWidgets('回复原账户，取消不投递，发送失败保留输入，成功后只删除自己的草稿', (tester) async {
    final store = _Drafts();
    final service = _Delivery();
    await store.save(newComposeRequest(2, null).copyWith(subject: '其他'));
    await _app(tester, store, service, reply: _mail);
    expect(find.text('user1@example.org'), findsOneWidget);
    expect(find.text('sender@example.org'), findsOneWidget);
    expect(find.text('Re: 议程'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '回复正文');
    await _tap(tester, 'Send');
    expect(find.text('Send this email?'), findsOneWidget);
    await _tap(tester, 'Cancel');
    expect(service.requests, isEmpty);
    await _tap(tester, 'Send');
    await _tap(tester, 'Send');
    expect(
      find.text('Sending failed. Check your account and connection.'),
      findsOneWidget,
    );
    expect(find.text('回复正文'), findsOneWidget);
    expect(service.requests.single.replyToEmailId, 8);
    expect(store.values[1]?.bodyPlain, '回复正文');
    service.fail = false;
    await _tap(tester, 'Send');
    await _tap(tester, 'Send');
    expect(find.byType(ComposeScreen), findsNothing);
    expect(store.values.keys, [2]);
  });
}

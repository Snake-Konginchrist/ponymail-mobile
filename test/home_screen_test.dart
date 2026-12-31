import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/models/email_model.dart';
import 'package:ponymail/data/models/mailbox_model.dart';
import 'package:ponymail/l10n/app_localizations.dart';
import 'package:ponymail/presentation/providers/account_provider.dart';
import 'package:ponymail/presentation/providers/inbox_provider.dart';
import 'package:ponymail/presentation/screens/home/home_screen.dart';
import 'package:ponymail/presentation/screens/home/widgets/home_account_switcher.dart';
import 'package:ponymail/presentation/screens/home/widgets/home_batch_toolbar.dart';
import 'package:ponymail/presentation/screens/home/widgets/home_sidebar.dart';
import 'package:ponymail/presentation/widgets/mail_list_tile.dart';

AccountModel _account(int id) => AccountModel(
  id: id,
  email: 'user$id@example.org',
  displayName: 'Account $id',
  imapHost: 'imap.example.org',
  imapPort: 993,
  imapSsl: true,
  smtpHost: 'smtp.example.org',
  smtpPort: 465,
  smtpSsl: true,
  passwordKey: 'key$id',
  color: 0xFF123456,
  signature: '',
  createdAt: DateTime.utc(2025),
);

EmailModel _mail(int id, int account, String folder) => EmailModel(
  id: id,
  accountId: account,
  messageId: 'id$id',
  mailbox: folder,
  subject: '$folder $id',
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

Future<void> _home(WidgetTester tester, double width) async {
  await tester.binding.setSurfaceSize(Size(width, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountProvider.overrideWithBuild(
          (ref, notifier) async => [_account(1), _account(2)],
        ),
        mailboxProvider.overrideWith(
          (ref) async => const [
            MailboxModel(
              id: 1,
              accountId: 2,
              name: 'Sent',
              path: 'Sent',
              type: 'sent',
              unreadCount: 0,
            ),
          ],
        ),
        inboxProvider.overrideWithBuild((ref, notifier) async {
          final folder = ref.watch(selectedMailboxProvider) ?? 'INBOX';
          final account = ref.watch(selectedAccountIdProvider) ?? 1;
          return [_mail(1, account, folder), _mail(2, account, folder)];
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('phone drawer opens the folder under its own account', (
    tester,
  ) async {
    await _home(tester, 360);
    expect(find.byType(HomeAccountSwitcher), findsOneWidget);
    expect(find.byType(VerticalDivider), findsNothing);
    await tester.tap(find.byType(DrawerButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeSidebar), findsNothing);
    final tile = tester.widget<MailListTile>(find.byType(MailListTile).first);
    expect(tile.email.accountId, 2);
    expect(tile.email.mailbox, 'Sent');
  });

  testWidgets('tablet shows two panes and clears selection on account switch', (
    tester,
  ) async {
    await _home(tester, 1024);
    expect(find.byType(DrawerButton), findsNothing);
    expect(find.byType(HomeSidebar), findsOneWidget);
    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.byType(HomeAccountSwitcher), findsNothing);
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();
    expect(find.text('Sent 1'), findsOneWidget);

    await tester.longPress(find.byType(MailListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select all'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byType(HomeBatchToolbar), findsOneWidget);
    for (final action in [
      'Mark read',
      'Mark unread',
      'Star',
      'Archive',
      'Move',
      'Delete',
    ]) {
      expect(find.byTooltip(action), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.text('Account 1'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeBatchToolbar), findsNothing);
    expect(find.text('INBOX 1'), findsOneWidget);
  });
}

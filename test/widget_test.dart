import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/app.dart';
import 'package:ponymail/core/utils/result.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/repositories/account_repository.dart';
import 'package:ponymail/presentation/providers/app_providers.dart';
import 'package:ponymail/presentation/providers/inbox_provider.dart';
import 'package:ponymail/presentation/screens/home/home_screen.dart';
import 'package:ponymail/presentation/screens/onboarding/onboarding_screen.dart';
import 'package:ponymail/presentation/screens/settings/account_form_screen.dart';

class _Accounts extends Fake implements AccountRepository {
  final saved = <AccountModel>[];

  @override
  Future<Result<List<AccountModel>>> getAccounts() async =>
      Result.ok([...saved]);

  @override
  Future<Result<AccountModel>> addAccount(
    AccountModel account,
    String password,
  ) async {
    saved.add(account.copyWith(id: 1));
    return Result.ok(saved.single);
  }
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'first account starts blank, fills only on request and opens home',
    (tester) async {
      final accounts = _Accounts();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appBootstrapProvider.overrideWith((ref) async {}),
            accountRepositoryProvider.overrideWithValue(accounts),
            inboxProvider.overrideWithBuild((ref, notifier) async => const []),
            mailboxProvider.overrideWith((ref) async => const []),
          ],
          child: const PonyMailApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await _tap(tester, find.text('Continue to inbox'));
      expect(find.byType(AccountFormScreen), findsOneWidget);
      expect(find.textContaining('app-specific password'), findsOneWidget);

      String value(String label) =>
          tester.widget<TextField>(_field(label)).controller!.text;
      final encryption = find.byType(DropdownButtonFormField<bool>);
      expect(value('Email address'), isEmpty);
      await tester.enterText(_field('Account name'), 'Work');
      await tester.enterText(
        _field('Email address'),
        'user@shanghaitech.edu.cn',
      );
      await tester.enterText(_field('Password'), 'only-for-this-test');
      await tester.pumpAndSettle();
      for (final label in [
        'IMAP Server',
        'IMAP Port',
        'SMTP Server',
        'SMTP Port',
      ]) {
        expect(value(label), isEmpty);
      }
      expect(encryption, findsNWidgets(2));
      for (final state in tester.stateList<FormFieldState<bool>>(encryption)) {
        expect(state.value, isNull);
      }

      await _tap(tester, find.text('Save account'));
      expect(accounts.saved, isEmpty);
      expect(find.text('This field is required'), findsNWidgets(6));
      await tester.enterText(_field('IMAP Server'), 'custom.example.org');
      await tester.enterText(_field('IMAP Port'), '143');
      await _tap(tester, encryption.first);
      await tester.tap(find.text('STARTTLS').last);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Fill missing settings'));
      expect(value('IMAP Server'), 'custom.example.org');
      expect(value('IMAP Port'), '143');
      expect(
        tester.state<FormFieldState<bool>>(encryption.first).value,
        isFalse,
      );
      expect(value('SMTP Server'), 'smtp.shanghaitech.edu.cn');
      expect(value('SMTP Port'), '465');
      expect(tester.state<FormFieldState<bool>>(encryption.last).value, isTrue);

      await tester.enterText(_field('SMTP Server'), 'out.example.org');
      await _tap(tester, find.text('Save account'));
      expect(accounts.saved.single.email, 'user@shanghaitech.edu.cn');
      expect(accounts.saved.single.smtpHost, 'out.example.org');
      expect(accounts.saved.single.imapSsl, isFalse);
      expect(accounts.saved.single.smtpSsl, isTrue);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(AccountFormScreen), findsNothing);
    },
  );
}

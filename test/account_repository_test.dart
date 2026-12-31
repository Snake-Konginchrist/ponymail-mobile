import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponymail/data/database/database.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/repositories/account_repository_impl.dart';
import 'package:ponymail/data/services/account_connection_verifier.dart';

import 'mail_test_server.dart';

class _Verifier extends AccountConnectionVerifier {
  int calls = 0;
  Object? failure;

  @override
  Future<void> verify(AccountModel account, String password) async {
    calls++;
    if (failure != null) throw failure!;
  }
}

void main() {
  late AppDatabase db;
  late AccountRepositoryImpl repo;
  late _Verifier verifier;
  late Map<String, String> secrets;
  late List<int> closed;
  final input = testAccount();

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    secrets = {};
    FlutterSecureStorage.setMockInitialValues(secrets);
    closed = [];
    verifier = _Verifier();
    repo = AccountRepositoryImpl(
      db,
      const FlutterSecureStorage(),
      verifier: verifier,
      disconnect: (id) async => closed.add(id),
    );
  });
  tearDown(() => db.close());

  test(
    'failed verification never persists data or returns raw errors',
    () async {
      verifier.failure = StateError('not-for-logs');
      final result = await repo.addAccount(input, 'not-for-logs');
      expect(result.failure!.message, isNot(contains('not-for-logs')));
      expect(await db.getAccountModels(), isEmpty);
      expect(secrets, isEmpty);
    },
  );

  test(
    'verification is required for server or password changes, not profile edits',
    () async {
      final saved = (await repo.addAccount(input, 'one')).data!;
      expect(verifier.calls, 1);
      final edited = (await repo.updateAccount(
        saved.copyWith(signature: 'work'),
        'one',
      )).data!;
      expect(verifier.calls, 1);
      expect(closed, [saved.id]);
      verifier.failure = VerificationFailure.smtp;
      final rejected = await repo.updateAccount(
        edited.copyWith(smtpPort: 587),
        'one',
      );
      expect(rejected.failure!.message, contains('SMTP'));
      expect(verifier.calls, 2);
      expect((await db.getAccountModels()).single.smtpPort, 465);
      expect((await repo.updateAccount(edited, 'two')).isSuccess, isFalse);
      expect(verifier.calls, 3);
      expect(secrets, {saved.passwordKey: 'one'});
      expect(closed, [saved.id]);
      verifier.failure = null;
      final changed = (await repo.updateAccount(edited, 'two')).data!;
      expect(secrets, {changed.passwordKey: 'two'});
      expect(closed, [saved.id, saved.id]);
      expect((await repo.deleteAccount(saved.id)).isSuccess, isTrue);
      expect(closed, [saved.id, saved.id, saved.id]);
      expect(secrets, isEmpty);
    },
  );

  test('只改签名可留空密码，更换服务器时禁止复用已存密码', () async {
    final saved = (await repo.addAccount(input, 'one')).data!;
    expect(
      (await repo.updateAccount(saved.copyWith(signature: 'x'), '')).isSuccess,
      isTrue,
    );
    expect(
      (await repo.updateAccount(
        saved.copyWith(imapHost: 'other.example.org'),
        '',
      )).isSuccess,
      isFalse,
    );
    expect(verifier.calls, 1);
    expect(secrets, {saved.passwordKey: 'one'});
  });

  test('duplicate add and rename cannot replace stored credentials', () async {
    final saved = (await repo.addAccount(input, 'one')).data!;
    final duplicate = input.copyWith(email: ' TEST@EXAMPLE.ORG ');
    expect((await repo.addAccount(duplicate, 'two')).isSuccess, isFalse);
    expect(verifier.calls, 1);
    final second = (await repo.addAccount(
      input.copyWith(
        email: 'other@example.org',
        passwordKey: saved.passwordKey,
      ),
      'three',
    )).data!;
    expect(
      (await repo.updateAccount(
        second.copyWith(email: saved.email),
        'four',
      )).isSuccess,
      isFalse,
    );
    expect(secrets, {saved.passwordKey: 'one', second.passwordKey: 'three'});
    expect(closed, isEmpty);
  });

  test('concurrent duplicate saves use only one credential', () async {
    final results = await Future.wait([
      repo.addAccount(input, 'one'),
      repo.addAccount(input, 'two'),
    ]);
    expect(results.where((result) => result.isSuccess), hasLength(1));
    expect(await db.getAccountModels(), hasLength(1));
    expect(secrets, hasLength(1));
  });
}

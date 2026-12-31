import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/utils/result.dart';
import '../database/database.dart';
import '../models/account_model.dart';
import '../services/account_connection_verifier.dart';
import 'account_repository.dart';

class AccountRepositoryImpl implements AccountRepository {
  AccountRepositoryImpl(
    this._database,
    this._secureStorage, {
    required this.disconnect,
    this.verifier = const AccountConnectionVerifier(),
  });

  final AppDatabase _database;
  final FlutterSecureStorage _secureStorage;
  final Future<void> Function(int id) disconnect;
  final AccountConnectionVerifier verifier;

  @override
  Future<Result<AccountModel>> addAccount(
    AccountModel account,
    String password,
  ) => _save(account.copyWith(id: 0), password, editing: false);

  @override
  Future<Result<AccountModel>> updateAccount(
    AccountModel account,
    String password,
  ) => _save(account, password, editing: true);

  Future<AccountModel?> _check(AccountModel account, bool editing) async {
    final accounts = await _database.getAccountModels();
    final current = editing
        ? accounts.where((a) => a.id == account.id).firstOrNull
        : null;
    if (editing && current == null) throw const Failure('账户不存在');
    final email = account.email.trim().toLowerCase();
    if (accounts.any(
      (a) => a.id != current?.id && a.email.trim().toLowerCase() == email,
    )) {
      throw const Failure('该邮箱已添加');
    }
    return current;
  }

  bool _connectionChanged(AccountModel old, AccountModel next) =>
      old.email != next.email ||
      old.imapHost != next.imapHost ||
      old.imapPort != next.imapPort ||
      old.imapSsl != next.imapSsl ||
      old.smtpHost != next.smtpHost ||
      old.smtpPort != next.smtpPort ||
      old.smtpSsl != next.smtpSsl;

  Future<Result<AccountModel>> _save(
    AccountModel input,
    String password, {
    required bool editing,
  }) async {
    final account = input.copyWith(email: input.email.trim());
    if (account.email.isEmpty || (!editing && password.isEmpty)) {
      return Result.err('请填写邮箱地址和密码');
    }
    String? stagedKey;
    try {
      final previous = await _check(account, editing);
      // 只改签名或名称时保留凭据，不向表单回填密码，也不把旧凭据交给新服务器。
      final changed = previous == null || _connectionChanged(previous, account);
      if (changed && password.isEmpty) return Result.err('更改邮箱服务器时请重新输入密码');
      final passwordChanged =
          password.isNotEmpty &&
          (previous == null ||
              await _secureStorage.read(key: previous.passwordKey) != password);
      if (changed || passwordChanged) await verifier.verify(account, password);

      final saved = await _database.transaction(() async {
        // 网络验证期间账户可能改变，写入事务内再次查重。
        if (await _check(account, editing) != previous) {
          throw const Failure('账户已变更，请重新打开后再试');
        }
        if (passwordChanged) {
          final random = Random.secure();
          final suffix = base64Url.encode(
            List.generate(18, (_) => random.nextInt(256)),
          );
          stagedKey = 'account:$suffix';
          await _secureStorage.write(key: stagedKey!, value: password);
        }
        final model = account.copyWith(
          passwordKey: stagedKey ?? previous!.passwordKey,
        );
        final row = AccountsCompanion.insert(
          email: model.email,
          displayName: model.displayName,
          imapHost: model.imapHost,
          imapPort: model.imapPort,
          imapSsl: Value(model.imapSsl),
          smtpHost: model.smtpHost,
          smtpPort: model.smtpPort,
          smtpSsl: Value(model.smtpSsl),
          passwordKey: model.passwordKey,
          color: model.color,
          signature: Value(model.signature),
        );
        if (editing) {
          await (_database.update(
            _database.accounts,
          )..where((a) => a.id.equals(model.id))).write(row);
          return model;
        }
        final id = await _database.into(_database.accounts).insert(row);
        return model.copyWith(id: id);
      });
      stagedKey = null;
      if (previous != null) {
        await disconnect(saved.id);
        if (passwordChanged) await _removeUnused(previous.passwordKey);
      }
      return Result.ok(saved);
    } on VerificationFailure catch (failure) {
      final protocol = failure == VerificationFailure.imap ? 'IMAP' : 'SMTP';
      return Result.err('$protocol 验证失败，请检查服务器、端口、加密方式和客户端专用密码');
    } on Failure catch (failure) {
      return Result.err(failure.message);
    } catch (_) {
      return Result.err('账户保存失败，请检查账户配置后重试');
    } finally {
      final key = stagedKey;
      if (key != null) await _removeUnused(key);
    }
  }

  Future<void> _removeUnused(String key) async {
    try {
      final accounts = await _database.getAccountModels();
      if (!accounts.any((a) => a.passwordKey == key)) {
        await _secureStorage.delete(key: key);
      }
    } catch (_) {
      // 清理失败不能泄露存储异常，也不应撤销已提交的保存。
    }
  }

  @override
  Future<Result<void>> deleteAccount(int accountId) async {
    try {
      // 统一收件箱按所有邮件查询，移除账户时同事务清掉关联行，不能留下可见的邮件。
      final deleted = await _database.transaction(() async {
        final db = _database;
        final ids = db.selectOnly(db.emails)
          ..addColumns([db.emails.id])
          ..where(db.emails.accountId.equals(accountId));
        await (db.delete(
          db.attachments,
        )..where((a) => a.emailId.isInQuery(ids))).go();
        await (db.delete(
          db.emails,
        )..where((m) => m.accountId.equals(accountId))).go();
        await (db.delete(
          db.mailboxes,
        )..where((m) => m.accountId.equals(accountId))).go();
        return (db.delete(
          db.accounts,
        )..where((a) => a.id.equals(accountId))).goAndReturn();
      });
      await disconnect(accountId);
      for (final account in deleted) {
        await _removeUnused(account.passwordKey);
      }
      return Result.ok(null);
    } catch (_) {
      return Result.err('删除账户失败');
    }
  }

  @override
  Future<Result<List<AccountModel>>> getAccounts() async {
    try {
      return Result.ok(await _database.getAccountModels());
    } catch (_) {
      return Result.err('查询账户失败');
    }
  }

  @override
  Future<Result<String>> getPassword(AccountModel account) async {
    try {
      final password = await _secureStorage.read(key: account.passwordKey);
      if (password == null || password.isEmpty) {
        return Result.err('账户密码不存在');
      }
      return Result.ok(password);
    } catch (_) {
      return Result.err('读取账户密码失败');
    }
  }
}

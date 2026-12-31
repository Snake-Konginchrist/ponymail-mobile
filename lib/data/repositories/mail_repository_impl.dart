import 'dart:io';

import 'package:drift/drift.dart';

import '../../core/utils/result.dart';
import '../database/database.dart';
import '../models/account_model.dart';
import '../models/attachment_model.dart';
import '../models/cache_summary.dart';
import '../models/compose_request.dart';
import '../models/email_model.dart';
import '../models/mailbox_model.dart';
import '../models/search_result_model.dart';
import '../services/attachment_cache_service.dart';
import '../services/mail_runtime_service.dart';
import 'account_repository.dart';
import 'mail_repository.dart';

part 'mail_repository_cache.dart';
part 'mail_repository_content.dart';

class MailRepositoryImpl with _MailRepositoryCache, _MailRepositoryContent {
  MailRepositoryImpl(
    this._database,
    this._accountRepository,
    this._runtimeService,
    this._attachmentCacheService,
  );

  @override
  final AppDatabase _database;
  @override
  final AccountRepository _accountRepository;
  @override
  final MailRuntimeService _runtimeService;
  @override
  final AttachmentCacheService _attachmentCacheService;

  @override
  Future<Result<List<EmailModel>>> syncInbox(
    AccountModel account, {
    String mailboxPath = 'INBOX',
  }) async {
    try {
      final passwordResult = await _accountRepository.getPassword(account);
      if (!passwordResult.isSuccess || passwordResult.data == null) {
        return Result.err(passwordResult.failure!.message);
      }
      final known = await _database.getMailboxModels(accountId: account.id);
      final mailboxes = await _runtimeService.syncMailboxes(
        account,
        passwordResult.data!,
        known: {for (final box in known) box.path: box.unreadCount},
      );
      await _database.replaceMailboxes(account.id, mailboxes);
      final page = await _runtimeService.syncMailbox(
        account,
        passwordResult.data!,
        mailboxPath: mailboxPath,
      );
      await _database.upsertEmails(page.emails);
      if ((page.from, page.before) case (final from?, final before?)) {
        await _database.removeMissingEmails(
          account.id,
          mailboxPath,
          present: page.emails.map((m) => m.remoteUid).whereType<int>().toSet(),
          from: from,
          before: before,
        );
      }
      return Result.ok(
        await _database.getInboxEmails(
          accountId: account.id,
          mailboxPath: mailboxPath,
        ),
      );
    } catch (_) {
      return Result.err('同步邮箱失败');
    }
  }

  @override
  Future<Result<SearchResultModel>> searchEmails(
    String queryText, {
    AccountModel? account,
  }) async {
    try {
      final localResults = await _database.searchCachedEmails(
        queryText,
        accountId: account?.id,
      );
      if (account == null) {
        return Result.ok(
          SearchResultModel(
            localResults: localResults,
            remoteResults: const [],
          ),
        );
      }
      final passwordResult = await _accountRepository.getPassword(account);
      if (!passwordResult.isSuccess || passwordResult.data == null) {
        return Result.err(passwordResult.failure!.message);
      }
      final remote = await _runtimeService.searchMessages(
        account,
        passwordResult.data!,
        queryText,
      );
      final saved = await _database.upsertEmails(
        remote.remoteResults,
        preserveExisting: true,
      );
      return Result.ok(
        remote.copyWith(localResults: localResults, remoteResults: saved),
      );
    } catch (_) {
      return Result.err('搜索邮件失败');
    }
  }

  @override
  Future<Result<void>> startRealtimeSync(
    AccountModel account, {
    void Function()? onNewMail,
  }) async {
    try {
      final passwordResult = await _accountRepository.getPassword(account);
      if (!passwordResult.isSuccess || passwordResult.data == null) {
        return Result.err(passwordResult.failure!.message);
      }
      await _runtimeService.startRealtimeSync(
        account,
        passwordResult.data!,
        onNewMail: (email) async {
          final saved = await _database.upsertEmails([
            email,
          ], preserveExisting: true);
          onNewMail?.call();
          return saved.single.id;
        },
      );
      return Result.ok(null);
    } catch (_) {
      return Result.err('启动实时同步失败');
    }
  }

  @override
  Future<void> stopRealtimeSync(AccountModel account) =>
      _runtimeService.stopRealtimeSync(account.id);

  @override
  Future<Result<void>> markRead(EmailModel email, bool read) async {
    return _withAccountForEmail(email, (account, password) async {
      await _runtimeService.markRead(account, password, email, read);
      await (_database.update(_database.emails)
            ..where((tbl) => tbl.id.equals(email.id)))
          .write(EmailsCompanion(isRead: Value(read)));
      return Result.ok(null);
    });
  }

  @override
  Future<Result<void>> markStarred(EmailModel email, bool starred) async {
    return _withAccountForEmail(email, (account, password) async {
      await _runtimeService.markStarred(account, password, email, starred);
      await (_database.update(_database.emails)
            ..where((tbl) => tbl.id.equals(email.id)))
          .write(EmailsCompanion(isStarred: Value(starred)));
      return Result.ok(null);
    });
  }

  @override
  Future<Result<void>> deleteEmail(EmailModel email) async {
    return _withAccountForEmail(email, (account, password) async {
      await _runtimeService.deleteMessage(account, password, email);
      await (_database.update(_database.emails)
            ..where((tbl) => tbl.id.equals(email.id)))
          .write(const EmailsCompanion(isDeleted: Value(true)));
      return Result.ok(null);
    });
  }

  @override
  Future<Result<void>> moveEmail(EmailModel email, MailboxModel target) async {
    return _withAccountForEmail(email, (account, password) async {
      final uid = await _runtimeService.moveMessage(
        account,
        password,
        email,
        target,
      );
      await (_database.update(
        _database.emails,
      )..where((tbl) => tbl.id.equals(email.id))).write(
        EmailsCompanion(mailbox: Value(target.path), remoteUid: Value(uid)),
      );
      return Result.ok(null);
    });
  }

  @override
  Future<Result<void>> sendEmail(ComposeRequest request) async {
    try {
      final accounts = await _database.getAccountModels();
      final account = accounts.firstWhere(
        (item) => item.id == request.accountId,
      );
      final passwordResult = await _accountRepository.getPassword(account);
      if (!passwordResult.isSuccess || passwordResult.data == null) {
        return Result.err(passwordResult.failure!.message);
      }
      final parent = request.replyToEmailId;
      await _runtimeService.sendMessage(
        account,
        passwordResult.data!,
        request,
        replyTo: parent == null ? null : await _database.getEmailById(parent),
      );
      return Result.ok(null);
    } catch (_) {
      return Result.err('发送邮件失败');
    }
  }
}

part of '../database.dart';

typedef _CachedMail = ({int id, int? uid});

extension MailCacheOps on AppDatabase {
  Future<List<EmailModel>> upsertEmails(
    List<EmailModel> values, {
    bool preserveExisting = false,
  }) async {
    if (values.isEmpty) return const [];
    return transaction(() async {
      final byUid = <(int, String, int), _CachedMail>{};
      final byMessageId = <(int, String, String), _CachedMail?>{};
      void remember(
        int account,
        String folder,
        String messageId,
        _CachedMail row,
      ) {
        if (row.uid != null) {
          byUid[(account, folder, row.uid!)] = row;
        }
        if (messageId.isEmpty) return;
        final key = (account, folder, messageId);
        final previous = byMessageId[key];
        if (!byMessageId.containsKey(key) ||
            previous?.id == row.id ||
            row.uid == null) {
          byMessageId[key] = row;
        } else if (previous?.uid != null) {
          // 多个 UID 共用同一邮件头时，不能仅凭邮件头判断是哪条记录。
          byMessageId[key] = null;
        }
      }

      // 每页只预取一次标识，不加载缓存正文。
      final query = selectOnly(emails)
        ..addColumns([
          emails.id,
          emails.accountId,
          emails.mailbox,
          emails.remoteUid,
          emails.messageId,
        ])
        ..where(
          emails.accountId.isIn(values.map((m) => m.accountId).toSet()) &
              emails.mailbox.isIn(values.map((m) => m.mailbox).toSet()) &
              (emails.remoteUid.isIn(
                    values.map((m) => m.remoteUid).whereType<int>().toSet(),
                  ) |
                  emails.messageId.isIn(
                    values
                        .map((m) => m.messageId)
                        .where((id) => id.isNotEmpty)
                        .toSet(),
                  )),
        );
      for (final row in await query.get()) {
        remember(
          row.read(emails.accountId)!,
          row.read(emails.mailbox)!,
          row.read(emails.messageId)!,
          (id: row.read(emails.id)!, uid: row.read(emails.remoteUid)),
        );
      }

      final saved = <EmailModel>[];
      for (final email in values) {
        final account = email.accountId;
        final folder = email.mailbox;
        final uid = email.remoteUid;
        final fallback = byMessageId[(account, folder, email.messageId)];
        // 同一个文件夹里的多封邮件也可能共用 Message-ID。
        final match = uid == null
            ? fallback
            : byUid[(account, folder, uid)] ??
                  (fallback?.uid == null ? fallback : null);
        final resolved = email.copyWith(remoteUid: uid ?? match?.uid);
        final data = _emailCompanionFromModel(resolved);
        final id = match?.id ?? await into(emails).insert(data);
        if (match != null) {
          final updateRow = update(emails)..where((row) => row.id.equals(id));
          if (!preserveExisting) {
            await updateRow.write(data);
          } else if (match.uid == null && uid != null) {
            await updateRow.write(EmailsCompanion(remoteUid: Value(uid)));
          }
        }
        remember(account, folder, email.messageId, (
          id: id,
          uid: resolved.remoteUid,
        ));
        saved.add(resolved.copyWith(id: id));
      }
      return saved;
    });
  }

  /// 清除服务器上已删除或移走的邮件。只核对 [from, before) 这段确实取回过的
  /// UID，更早的缓存和同步期间新到的邮件都不在比较范围内。
  Future<void> removeMissingEmails(
    int accountId,
    String mailbox, {
    required Set<int> present,
    required int from,
    required int before,
  }) async {
    await transaction(() async {
      final stale = selectOnly(emails)
        ..addColumns([emails.id])
        ..where(
          emails.accountId.equals(accountId) &
              emails.mailbox.equals(mailbox) &
              emails.remoteUid.isBiggerOrEqualValue(from) &
              emails.remoteUid.isSmallerThanValue(before) &
              emails.remoteUid.isNotIn(present),
        );
      final ids = [for (final row in await stale.get()) row.read(emails.id)!];
      if (ids.isEmpty) return;
      await (delete(attachments)..where((a) => a.emailId.isIn(ids))).go();
      await (delete(emails)..where((m) => m.id.isIn(ids))).go();
    });
  }

  Future<void> replaceMailboxes(
    int accountId,
    List<MailboxModel> values,
  ) async {
    if (values.any((m) => m.accountId != accountId)) {
      throw ArgumentError('Mailbox does not belong to the selected account');
    }
    final incoming = {for (final box in values) box.path: box};
    await transaction(() async {
      final current = await getMailboxModels(accountId: accountId);
      final ids = {for (final box in current) box.path: box.id};
      await batch((batch) {
        batch.deleteWhere(
          mailboxes,
          (row) =>
              row.accountId.equals(accountId) & row.path.isNotIn(incoming.keys),
        );
        batch.insertAllOnConflictUpdate(
          mailboxes,
          incoming.values.map(
            (mailbox) => MailboxesCompanion.insert(
              id: Value.absentIfNull(ids[mailbox.path]),
              accountId: accountId,
              name: mailbox.name,
              path: mailbox.path,
              type: mailbox.type,
              unreadCount: Value(mailbox.unreadCount),
            ),
          ),
        );
      });
    });
  }
}

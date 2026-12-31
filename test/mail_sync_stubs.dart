import 'dart:io';

import 'package:ponymail/core/utils/result.dart';
import 'package:ponymail/data/models/account_model.dart';
import 'package:ponymail/data/repositories/account_repository.dart';
import 'package:ponymail/data/services/app_preferences_service.dart';
import 'package:ponymail/data/services/attachment_cache_service.dart';
import 'package:ponymail/data/services/notification_service.dart';

class StubAccounts implements AccountRepository {
  @override
  Future<Result<String>> getPassword(AccountModel account) async =>
      Result.ok('test-only');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TempAttachmentCache extends AttachmentCacheService {
  TempAttachmentCache(this.root);
  final Directory root;

  @override
  Future<Directory> cacheDirectory() async => root;
}

class RecordingNotifications extends NotificationService {
  RecordingNotifications() : super(AppPreferencesService());
  final titles = <String>[];

  @override
  Future<void> showNewMail({
    required int id,
    required String title,
    required String body,
  }) async => titles.add(body);
}

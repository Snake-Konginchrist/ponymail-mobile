import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/compose_request.dart';

/// 每个账户独占一个草稿文件。调用方共享同一实例，使快速返回并重新打开时，
/// 新页面的读取也会排在上一个页面的最后一次写入之后。
class ComposeDraftStore {
  ComposeDraftStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _directory;
  final _tails = <int, Future<void>>{};

  Future<T> _serial<T>(int id, Future<T> Function(File) action) async {
    final previous = _tails[id];
    final done = Completer<void>();
    _tails[id] = done.future;
    try {
      if (previous != null) await previous;
      final root = await _directory();
      final file = File(p.join(root.path, 'compose_drafts', '$id.json'));
      return await action(file);
    } finally {
      // 只把错误传给当次调用者。队列本身始终释放，之后可以安全重试。
      done.complete();
      if (identical(_tails[id], done.future)) _tails.remove(id);
    }
  }

  Future<ComposeRequest?> load(int accountId) => _serial(accountId, (
    file,
  ) async {
    if (!await file.exists()) return null;
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final draft = ComposeRequest.fromJson(json);
    // 不能把损坏或错放的草稿当作空白邮件，否则下一次自动保存会覆盖原件。
    if (draft.accountId != accountId) {
      throw const FormatException('Draft account mismatch');
    }
    return draft.copyWith(scheduledAt: null);
  });

  Future<void> save(ComposeRequest draft) =>
      _serial(draft.accountId, (file) async {
        await file.parent.create(recursive: true);
        // 定时属于当前页面上的发送意图，不是正文的一部分；真正的计划由发送队列保存。
        final payload = jsonEncode(draft.copyWith(scheduledAt: null).toJson());
        final temporary = File('${file.path}.tmp');
        try {
          await temporary.writeAsString(payload, flush: true);
          await temporary.rename(file.path);
        } catch (_) {
          if (await temporary.exists()) await temporary.delete();
          rethrow;
        }
      });

  Future<void> clear(int accountId) => _serial(accountId, (file) async {
    if (await file.exists()) await file.delete();
  });
}

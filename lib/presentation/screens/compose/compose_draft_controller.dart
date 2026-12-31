import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/compose_body.dart';
import '../../../data/models/compose_request.dart';
import '../../../data/models/email_model.dart';
import '../../../data/services/compose_draft_store.dart';

enum DraftStatus { idle, pending, saved, failed }

/// 控制器的生命周期只覆盖一个发件账户。加载时直接初始化文本，不触发编辑事件，
/// 避免把新建空信、回复预填或尚未完成的恢复操作误写成草稿。
class ComposeDraftController extends ChangeNotifier {
  ComposeDraftController(
    this.store,
    this.initial,
    this.parseAddresses, {
    required bool restored,
  }) : to = TextEditingController(text: _display(initial.to)),
       cc = TextEditingController(text: _display(initial.cc)),
       bcc = TextEditingController(text: _display(initial.bcc)),
       subject = TextEditingController(text: initial.subject),
       body = TextEditingController(text: initial.bodyPlain),
       attachments = [...initial.attachmentPaths],
       status = restored ? DraftStatus.saved : DraftStatus.idle;

  final ComposeDraftStore store;
  final ComposeRequest initial;
  final List<EmailAddressModel> Function(String) parseAddresses;
  final TextEditingController to, cc, bcc, subject, body;
  final List<String> attachments;
  DraftStatus status;
  Timer? _timer;
  Future<bool>? _writing;
  int _revision = 0;
  bool _disposed = false;

  int get accountId => initial.accountId;
  bool get dirty =>
      status == DraftStatus.pending || status == DraftStatus.failed;

  static String _display(List<EmailAddressModel> list) =>
      list.map((address) => address.email).join(', ');

  // 未编辑的地址保留原始显示名。附件必须复制，防止下一次增删改动在途快照。
  List<EmailAddressModel> _addresses(
    String value,
    List<EmailAddressModel> original,
  ) => value == _display(original) ? original : parseAddresses(value);

  ComposeRequest get snapshot => initial.copyWith(
    to: _addresses(to.text, initial.to),
    cc: _addresses(cc.text, initial.cc),
    bcc: _addresses(bcc.text, initial.bcc),
    subject: subject.text,
    bodyPlain: body.text,
    bodyHtml: renderComposeBody(body.text).html,
    attachmentPaths: List.unmodifiable(attachments),
    scheduledAt: null,
  );

  void changed() {
    _revision++;
    _writing = null;
    status = DraftStatus.pending;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), flush);
    notifyListeners();
  }

  /// 返回、切换账户和发送共用这一入口。同一版本只提交一次，写入失败可重试。
  Future<bool> flush() {
    _timer?.cancel();
    if (!dirty) return Future.value(true);
    return _writing ??= _persist(snapshot, _revision);
  }

  Future<bool> _persist(ComposeRequest value, int revision) async {
    final empty =
        value.to.isEmpty &&
        value.cc.isEmpty &&
        value.bcc.isEmpty &&
        value.subject.isEmpty &&
        value.bodyPlain.isEmpty &&
        value.bodyHtml.isEmpty &&
        value.attachmentPaths.isEmpty;
    var ok = false;
    try {
      if (empty) {
        await store.clear(accountId);
      } else {
        await store.save(value);
      }
      ok = true;
    } catch (_) {
      // 不能把文件系统异常吞掉后仍提示成功，也不能在失败时清空控制器。
      ok = false;
    }
    if (!_disposed && revision == _revision) {
      _writing = null;
      status = !ok
          ? DraftStatus.failed
          : empty
          ? DraftStatus.idle
          : DraftStatus.saved;
      notifyListeners();
    }
    return ok && revision == _revision;
  }

  @override
  void dispose() {
    // 系统移除路由时未必会触发返回回调，先捕获快照，再释放所有文本控制器。
    _disposed = true;
    if (dirty) unawaited(flush());
    _timer?.cancel();
    for (final field in [to, cc, bcc, subject, body]) {
      field.dispose();
    }
    super.dispose();
  }
}

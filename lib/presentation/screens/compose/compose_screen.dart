import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/build_context_x.dart';
import '../../../data/models/account_model.dart';
import '../../../data/models/email_model.dart';
import '../../providers/account_provider.dart';
import '../../providers/compose_provider.dart';
import '../../providers/scheduled_send_provider.dart';
import 'compose_actions.dart';
import 'compose_draft_controller.dart';
import 'compose_fields.dart';

class ComposeScreen extends ConsumerStatefulWidget {
  const ComposeScreen({super.key, this.reply});

  final EmailModel? reply;

  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  late final AppLifecycleListener _lifecycle;
  ComposeDraftController? _draft;
  List<AccountModel> _accounts = const [];
  bool _busy = true;
  bool _confirming = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onInactive: () => _draft?.flush());
    unawaited(_open());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _draft?.dispose();
    super.dispose();
  }

  void _error(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // 写信账户不改变收件箱的全局选择。先确认旧账户保存完成，再加载目标账户；
  // 不在异步恢复期间展示可编辑的空表单，也不允许读取失败覆盖原有文件。
  Future<void> _open([int? id]) async {
    final old = _draft;
    if (old != null && (_busy || old.accountId == id)) return;
    if (old != null) FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      if (old != null && !await old.flush()) {
        if (mounted) _error(context.l10n.draftSaveFailed);
        return;
      }
      if (!mounted) return;
      final accounts = await ref.read(accountProvider.future);
      if (!mounted) return;
      _loadFailed = false;
      if (accounts.isEmpty) return;
      final preferred =
          id ?? widget.reply?.accountId ?? ref.read(currentAccountProvider)?.id;
      final account = accounts.firstWhere(
        (item) => item.id == preferred,
        orElse: () => accounts.first,
      );
      final store = ref.read(composeDraftStoreProvider);
      final saved = await store.load(account.id);
      if (!mounted) return;
      _accounts = accounts;
      _draft = ComposeDraftController(
        store,
        saved ?? newComposeRequest(account.id, widget.reply),
        ref.read(composeProvider.notifier).parseAddresses,
        restored: saved != null,
      );
      old?.dispose();
    } catch (_) {
      if (!mounted) return;
      _loadFailed = true;
      if (old != null) _error(context.l10n.draftSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave(ComposeDraftController draft) async {
    if (_busy) return;
    setState(() => _busy = true);
    final saved = await draft.flush();
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) {
      Navigator.of(context).pop();
    } else {
      _error(context.l10n.draftSaveFailed);
    }
  }

  Future<void> _send(DateTime? scheduledTime) async {
    if (_busy || _confirming) return;
    final draft = _draft!;
    final request = draft.snapshot.copyWith(
      scheduledAt: scheduledTime,
      subject: draft.subject.text.trim(),
    );
    if (request.to.isEmpty && request.cc.isEmpty && request.bcc.isEmpty) {
      _error('${context.l10n.to}: ${context.l10n.requiredField}');
      return;
    }
    final from = _accounts.firstWhere((a) => a.id == draft.accountId);
    FocusScope.of(context).unfocus();
    // 等待用户决定时仅阻止重复弹窗，不提前显示发送进度。
    _confirming = true;
    try {
      if (!await confirmDelivery(context, from.email, request) || !mounted) {
        return;
      }
      setState(() => _busy = true);
      // 排空防抖和在途写入，防止发送成功后旧快照又把已删除的草稿写回来。
      if (!await draft.flush()) {
        if (mounted) _error(context.l10n.draftSaveFailed);
        return;
      }
      if (!mounted) return;
      if (scheduledTime != null && !scheduledTime.isAfter(DateTime.now())) {
        _error(MaterialLocalizations.of(context).invalidTimeLabel);
        return;
      }
      final accepted = await ref.read(composeProvider.notifier).send(request);
      if (!accepted) {
        if (mounted) _error(context.l10n.sendFailed);
        return;
      }
      // 清理失败不能当成发送失败，否则用户重试会重复投递。
      try {
        await draft.store.clear(draft.accountId);
      } catch (_) {
        if (mounted) _error(context.l10n.draftSaveFailed);
      }
      if (!mounted) return;
      ref.invalidate(scheduledSendProvider);
      Navigator.of(context).pop();
    } finally {
      _confirming = false;
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.writeEmail)),
      body: draft == null
          ? _placeholder()
          : ListenableBuilder(
              listenable: draft,
              builder: (context, _) => PopScope(
                canPop: !_busy && !draft.dirty,
                onPopInvokedWithResult: (popped, result) {
                  if (!popped && !_busy) unawaited(_leave(draft));
                },
                child: AbsorbPointer(
                  absorbing: _busy,
                  child: ListView(
                    key: ObjectKey(draft),
                    padding: const EdgeInsets.all(16),
                    children: [
                      InputDecorator(
                        decoration: InputDecoration(
                          labelText: context.l10n.from,
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: draft.accountId,
                            isExpanded: true,
                            isDense: true,
                            items: [
                              for (final account in _accounts)
                                DropdownMenuItem(
                                  value: account.id,
                                  child: Text(
                                    account.email,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (id) {
                              if (id != null) unawaited(_open(id));
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ComposeFields(draft: draft),
                      ComposeActions(
                        key: ObjectKey(draft),
                        draft: draft,
                        busy: _busy,
                        onSend: _send,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _placeholder() {
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (!_loadFailed) return Center(child: Text(context.l10n.addAccount));
    return Center(
      child: TextButton.icon(
        onPressed: _open,
        icon: const Icon(Icons.refresh),
        label: Text(context.l10n.draftSaveFailed),
      ),
    );
  }
}

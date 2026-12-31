import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/compose_request.dart';
import '../../data/models/email_model.dart';
import '../../data/services/compose_draft_store.dart';
import 'app_providers.dart';

final composeDraftStoreProvider = Provider<ComposeDraftStore>(
  (ref) => ComposeDraftStore(),
);

/// 仅在当前账户没有本地草稿时调用，避免回复时把旧正文与新收件人拼在一起。
ComposeRequest newComposeRequest(int accountId, EmailModel? reply) {
  final source = reply?.accountId == accountId ? reply : null;
  final subject = source?.subject ?? '';
  final prefixed = RegExp(
    r'^re\s*[:：]',
    caseSensitive: false,
  ).hasMatch(subject.trimLeft());
  return ComposeRequest(
    accountId: accountId,
    to: [
      if (source != null && source.replyTo.trim().isNotEmpty)
        // 工单和邮件列表常用 Reply-To 指定回信地址，优先于发件人。
        EmailAddressModel(
          name: source.replyTo == source.fromEmail ? source.fromName : '',
          email: source.replyTo.trim(),
        )
      else if (source != null && source.fromEmail.trim().isNotEmpty)
        EmailAddressModel(
          name: source.fromName,
          email: source.fromEmail.trim(),
        ),
    ],
    cc: const [],
    bcc: const [],
    subject: source == null || prefixed ? subject : 'Re: $subject',
    bodyPlain: '',
    bodyHtml: '',
    attachmentPaths: const [],
    replyToEmailId: source?.id,
  );
}

class ComposeNotifier extends AsyncNotifier<void> {
  @override
  void build() {}

  /// guard 会将异常转换为 AsyncError，而不是继续抛出。显式返回结果，
  /// 只有服务已接受立即发送或持久化计划时，页面才可删除本地草稿。
  Future<bool> send(ComposeRequest request) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final result = await AsyncValue.guard<void>(() {
      final scheduledTime = request.scheduledAt;
      // 底层会将过期计划当成立即发送，确认期间过期也必须拦截。
      if (scheduledTime != null && !scheduledTime.isAfter(DateTime.now())) {
        throw StateError('Expired send time');
      }
      return ref.read(scheduledSendServiceProvider).schedule(request);
    });
    if (ref.mounted) state = result;
    return !result.hasError;
  }

  List<EmailAddressModel> parseAddresses(String text) {
    return text
        .split(RegExp('[,，;；]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .map(_parseAddress)
        .toList();
  }

  // 从其他应用粘贴的地址常带显示名，不能把整段文字当作邮箱。
  EmailAddressModel _parseAddress(String text) {
    final match = RegExp(r'^(.*)<([^<>]+)>$').firstMatch(text);
    if (match == null) return EmailAddressModel(name: '', email: text);
    return EmailAddressModel(
      name: match[1]!.trim().replaceAll(RegExp(r'^"|"$'), ''),
      email: match[2]!.trim(),
    );
  }
}

final composeProvider = AsyncNotifierProvider<ComposeNotifier, void>(
  ComposeNotifier.new,
);

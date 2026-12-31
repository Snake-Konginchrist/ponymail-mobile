import 'package:enough_mail/enough_mail.dart';

import '../../../core/utils/result.dart';
import '../../models/account_model.dart';
import '../../services/mail_account_config.dart';

class ImapService {
  Future<Result<ClientConfig>> discover(String email) async {
    try {
      final config = await Discover.discover(email);
      if (config == null) return Result.err('未发现服务器配置');
      return Result.ok(config);
    } catch (e) {
      return Result.err('自动发现失败: $e');
    }
  }

  Future<Result<MailClient>> connect(
    AccountModel account,
    String password,
  ) async {
    final client = MailClient(
      buildMailAccount(account, password),
      isLogEnabled: false,
    );
    try {
      await client.connect().timeout(const Duration(seconds: 30));
      return Result.ok(client);
    } catch (_) {
      try {
        await client.disconnect();
      } catch (_) {
        // 不向上层传递原始协议异常。
      }
      return Result.err('IMAP 连接失败');
    }
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/extensions/build_context_x.dart';
import '../../../data/models/account_model.dart';
import '../../providers/account_provider.dart';
import '../../providers/app_providers.dart';
import 'account_identity_fields.dart';
import 'mail_server_fields.dart';

class AccountFormScreen extends ConsumerStatefulWidget {
  const AccountFormScreen({super.key, this.accountId});

  final int? accountId;

  bool get isEditing => accountId != null;

  @override
  ConsumerState<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends ConsumerState<AccountFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _signatureController = TextEditingController();
  final _imap = MailServerController();
  final _smtp = MailServerController();

  bool _isSaving = false;
  String? _discoveryMessage;

  AccountModel? get _editingAccount {
    if (!widget.isEditing) return null;
    return ref
        .read(accountProvider)
        .value
        ?.where((account) => account.id == widget.accountId)
        .firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    final account = _editingAccount;
    if (account != null) {
      _displayNameController.text = account.displayName;
      _emailController.text = account.email;
      _signatureController.text = account.signature;
      _imap.fillMissing(account.imapHost, account.imapPort, account.imapSsl);
      _smtp.fillMissing(account.smtpHost, account.smtpPort, account.smtpSsl);
    }
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _signatureController.dispose();
    _imap.dispose();
    _smtp.dispose();
    super.dispose();
  }

  void _runAutoDiscovery() {
    final service = ref.read(accountAutoDiscoveryServiceProvider);
    final settings = service.discover(_emailController.text);
    if (settings == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.accountDiscoveryInvalidEmail)),
      );
      return;
    }
    setState(() {
      _imap.fillMissing(settings.imapHost, settings.imapPort, settings.imapSsl);
      _smtp.fillMissing(settings.smtpHost, settings.smtpPort, settings.smtpSsl);
      _discoveryMessage = settings.isExactMatch
          ? context.l10n.accountDiscoveryApplied
          : context.l10n.accountDiscoveryGuessApplied;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final editing = _editingAccount;
    final email = _emailController.text.trim();
    final model = AccountModel(
      id: editing?.id ?? 0,
      email: email,
      displayName: _displayNameController.text.trim(),
      imapHost: _imap.host.text.trim(),
      imapPort: int.parse(_imap.port.text.trim()),
      imapSsl: _imap.implicitTls!,
      smtpHost: _smtp.host.text.trim(),
      smtpPort: int.parse(_smtp.port.text.trim()),
      smtpSsl: _smtp.implicitTls!,
      passwordKey: editing?.passwordKey ?? 'account:$email',
      color: editing?.color ?? _colorFromEmail(email),
      signature: _signatureController.text.trim(),
      createdAt: editing?.createdAt ?? DateTime.now(),
    );

    setState(() => _isSaving = true);
    final notifier = ref.read(accountProvider.notifier);
    final error = widget.isEditing
        ? await notifier.updateAccount(model, _passwordController.text)
        : await notifier.addAccount(model, _passwordController.text);
    if (!mounted) {
      return;
    }
    setState(() => _isSaving = false);
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = _isSaving;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEditing ? context.l10n.editAccount : context.l10n.addAccount,
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AccountIdentityFields(
                displayName: _displayNameController,
                email: _emailController,
                password: _passwordController,
                editing: widget.isEditing,
                enabled: !isBusy,
              ),
              FilledButton.tonalIcon(
                onPressed: isBusy ? null : _runAutoDiscovery,
                icon: const Icon(Icons.auto_fix_high_outlined),
                label: Text(context.l10n.autoDiscoverSettings),
              ),
              if (_discoveryMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _discoveryMessage!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 20),
              Text(
                context.l10n.serverSettings,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              MailServerFields(
                protocol: 'IMAP',
                controller: _imap,
                enabled: !isBusy,
              ),
              const SizedBox(height: 16),
              MailServerFields(
                protocol: 'SMTP',
                controller: _smtp,
                enabled: !isBusy,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _signatureController,
                decoration: InputDecoration(labelText: context.l10n.signature),
                maxLines: 3,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: isBusy ? null : _save,
                child: Text(
                  _isSaving ? context.l10n.saving : context.l10n.saveAccount,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _colorFromEmail(String email) {
    const palette = <int>[
      0xFF5B8CFF,
      0xFF00A37A,
      0xFFF97316,
      0xFFDC2626,
      0xFF7C3AED,
      0xFF0F766E,
    ];
    return palette[email.hashCode.abs() % palette.length];
  }
}

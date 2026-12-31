import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/build_context_x.dart';

class AccountIdentityFields extends StatelessWidget {
  const AccountIdentityFields({
    super.key,
    required this.displayName,
    required this.email,
    required this.password,
    required this.enabled,
    required this.editing,
  });

  final TextEditingController displayName;
  final TextEditingController email;
  final TextEditingController password;
  final bool enabled;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextFormField(
          enabled: enabled,
          controller: displayName,
          decoration: InputDecoration(labelText: context.l10n.accountName),
          textInputAction: TextInputAction.next,
          validator: (value) => _validateRequired(context, value),
        ),
        const SizedBox(height: 12),
        TextFormField(
          enabled: enabled,
          controller: email,
          readOnly: editing,
          decoration: InputDecoration(labelText: context.l10n.emailAddress),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          validator: (value) => _validateEmail(context, value),
        ),
        const SizedBox(height: 12),
        TextFormField(
          enabled: enabled,
          controller: password,
          decoration: InputDecoration(
            labelText: context.l10n.password,
            helperText: editing
                ? context.l10n.passwordUnchanged
                : context.l10n.appPasswordHint,
            helperMaxLines: 3,
          ),
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          validator: (value) =>
              editing && value == "" ? null : _validateRequired(context, value),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  String? _validateRequired(BuildContext context, String? value) {
    if (value == null || value.trim().isEmpty) {
      return context.l10n.requiredField;
    }
    return null;
  }

  String? _validateEmail(BuildContext context, String? value) {
    if (value == null || value.trim().isEmpty) {
      return context.l10n.requiredField;
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(value.trim())) {
      return context.l10n.accountDiscoveryInvalidEmail;
    }
    return null;
  }
}

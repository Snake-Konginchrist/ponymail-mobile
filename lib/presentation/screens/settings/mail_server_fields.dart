import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/build_context_x.dart';

class MailServerController {
  final host = TextEditingController();
  final port = TextEditingController();
  bool? implicitTls;

  void fillMissing(String hostname, int portNumber, bool ssl) {
    if (host.text.trim().isEmpty) host.text = hostname;
    if (port.text.trim().isEmpty) port.text = portNumber.toString();
    implicitTls ??= ssl;
  }

  void dispose() {
    host.dispose();
    port.dispose();
  }
}

class MailServerFields extends StatelessWidget {
  const MailServerFields({
    super.key,
    required this.protocol,
    required this.controller,
    required this.enabled,
  });

  final String protocol;
  final MailServerController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return Column(
      children: [
        TextFormField(
          controller: controller.host,
          enabled: enabled,
          decoration: InputDecoration(
            labelText: '$protocol ${strings.serverHost}',
          ),
          autocorrect: false,
          textInputAction: TextInputAction.next,
          validator: (text) => text == null || text.trim().isEmpty
              ? strings.requiredField
              : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: controller.port,
          enabled: enabled,
          decoration: InputDecoration(
            labelText: '$protocol ${strings.serverPort}',
          ),
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          validator: (text) {
            if (text == null || text.trim().isEmpty) {
              return strings.requiredField;
            }
            final number = int.tryParse(text.trim());
            return number == null || number < 1 || number > 65535
                ? strings.invalidPort
                : null;
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<bool>(
          initialValue: controller.implicitTls,
          decoration: InputDecoration(
            labelText: '$protocol ${strings.encryption}',
          ),
          items: const [
            DropdownMenuItem(value: true, child: Text('SSL/TLS')),
            DropdownMenuItem(value: false, child: Text('STARTTLS')),
          ],
          validator: (value) => value == null ? strings.requiredField : null,
          onChanged: enabled ? (value) => controller.implicitTls = value : null,
        ),
      ],
    );
  }
}

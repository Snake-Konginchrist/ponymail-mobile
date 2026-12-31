import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/extensions/build_context_x.dart';
import '../../../data/models/compose_request.dart';
import 'compose_draft_controller.dart';

/// 由页面按草稿设置 ObjectKey，切换账号或者重新进入页面都会创建新的定时状态。
class ComposeActions extends StatefulWidget {
  const ComposeActions({
    super.key,
    required this.draft,
    required this.onSend,
    required this.busy,
  });

  final ComposeDraftController draft;
  final ValueChanged<DateTime?> onSend;
  final bool busy;

  @override
  State<ComposeActions> createState() => _ComposeActionsState();
}

class _ComposeActionsState extends State<ComposeActions> {
  DateTime? _scheduledAt;

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles();
    if (!mounted || widget.busy) return;
    final paths = files.map((file) => file.path).whereType<String>();
    if (paths.isEmpty) return;
    widget.draft.attachments.addAll(paths);
    widget.draft.changed();
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null || !mounted) return;
    final selectedTime = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (!selectedTime.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(MaterialLocalizations.of(context).invalidTimeLabel),
        ),
      );
      return;
    }
    setState(() => _scheduledAt = selectedTime);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_scheduledAt case final scheduledTime?)
          Row(
            children: [
              Expanded(child: Text(_scheduleLabel(context, scheduledTime))),
              IconButton(
                onPressed: () => setState(() => _scheduledAt = null),
                icon: const Icon(Icons.close),
                tooltip: l10n.cancelSchedule,
              ),
            ],
          ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.attach_file),
              label: Text(l10n.addAttachment),
            ),
            OutlinedButton.icon(
              onPressed: _pickSchedule,
              icon: const Icon(Icons.schedule_send_outlined),
              label: Text(l10n.scheduleSend),
            ),
            FilledButton(
              onPressed: widget.busy ? null : () => widget.onSend(_scheduledAt),
              child: widget.busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.send),
            ),
          ],
        ),
      ],
    );
  }
}

String _scheduleLabel(BuildContext context, DateTime scheduledTime) =>
    '${context.l10n.scheduleSend}: ${DateFormat.yMd().add_Hm().format(scheduledTime)}';

/// 确认框展示本次真正投递的账户、地址及时间，取消或点击遮罩不发出请求。
Future<bool> confirmDelivery(
  BuildContext context,
  String from,
  ComposeRequest request,
) async {
  final l10n = context.l10n;
  final details = [
    '${l10n.from}: $from',
    for (final (label, addresses) in [
      (l10n.to, request.to),
      (l10n.cc, request.cc),
      (l10n.bcc, request.bcc),
    ])
      if (addresses.isNotEmpty)
        '$label: ${addresses.map((a) => a.email).join(', ')}',
    '${l10n.subject}: ${request.subject.isEmpty ? l10n.noSubject : request.subject}',
    if (request.scheduledAt case final scheduledTime?)
      _scheduleLabel(context, scheduledTime),
  ];
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(l10n.confirmSend),
          content: Text(details.join('\n')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.send),
            ),
          ],
        ),
      ) ??
      false;
}

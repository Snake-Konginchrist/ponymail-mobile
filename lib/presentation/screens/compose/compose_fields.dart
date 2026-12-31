import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/extensions/build_context_x.dart';
import 'compose_draft_controller.dart';

class ComposeFields extends StatelessWidget {
  const ComposeFields({super.key, required this.draft});

  final ComposeDraftController draft;

  // 保留原来的标签编辑方式。程序修改 controller 不触发 TextField.onChanged，
  // 因此格式按钮也要显式通知草稿控制器，但仅移动光标不应重新落盘。
  void _wrapSelection(String start, String end) {
    final controller = draft.body;
    final text = controller.text;
    final selection = controller.selection.isValid
        ? controller.selection
        : TextSelection.collapsed(offset: text.length);
    final selected = selection.textInside(text);
    controller.value = TextEditingValue(
      text: text.replaceRange(
        selection.start,
        selection.end,
        '$start$selected$end',
      ),
      selection: TextSelection.collapsed(
        offset:
            selection.end +
            start.length +
            (selection.isCollapsed ? 0 : end.length),
      ),
    );
    draft.changed();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget field(
      TextEditingController controller,
      String label, {
      bool email = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: email ? TextInputType.emailAddress : TextInputType.text,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => draft.changed(),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field(draft.to, l10n.to, email: true),
        field(draft.cc, l10n.cc, email: true),
        field(draft.bcc, l10n.bcc, email: true),
        field(draft.subject, l10n.subject),
        Wrap(
          spacing: 8,
          children: [
            IconButton(
              onPressed: () => _wrapSelection('<b>', '</b>'),
              icon: const Icon(Icons.format_bold),
            ),
            IconButton(
              onPressed: () => _wrapSelection('<i>', '</i>'),
              icon: const Icon(Icons.format_italic),
            ),
            IconButton(
              onPressed: () => _wrapSelection('<ul><li>', '</li></ul>'),
              icon: const Icon(Icons.format_list_bulleted),
            ),
            IconButton(
              onPressed: () => _wrapSelection('<a href="">', '</a>'),
              icon: const Icon(Icons.link),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: draft.body,
          minLines: 12,
          maxLines: 18,
          decoration: InputDecoration(labelText: l10n.body),
          onChanged: (_) => draft.changed(),
        ),
        const SizedBox(height: 16),
        if (draft.attachments.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final (index, path) in draft.attachments.indexed)
                Chip(
                  label: Text(
                    p.basename(path),
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () {
                    draft.attachments.removeAt(index);
                    draft.changed();
                  },
                ),
            ],
          ),
        if (draft.status == DraftStatus.saved) Text(l10n.draftSaved),
        if (draft.status == DraftStatus.failed)
          TextButton.icon(
            onPressed: draft.flush,
            icon: const Icon(Icons.refresh),
            label: Text(l10n.draftSaveFailed),
          ),
      ],
    );
  }
}

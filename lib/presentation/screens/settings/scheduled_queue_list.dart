import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/extensions/build_context_x.dart';
import '../../providers/scheduled_send_provider.dart';

class ScheduledQueueList extends ConsumerWidget {
  const ScheduledQueueList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheduledAsync = ref.watch(scheduledSendProvider);
    return scheduledAsync.when(
      data: (tasks) {
        if (tasks.isEmpty) {
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.l10n.noScheduledEmails),
            subtitle: Text(context.l10n.scheduledQueueHint),
          );
        }
        return Column(
          children: tasks
              .map(
                (task) => Card(
                  child: ListTile(
                    title: Text(
                      task.request.subject.isEmpty
                          ? context.l10n.noSubject
                          : task.request.subject,
                    ),
                    subtitle: Text(
                      '${DateFormat.yMd().add_Hm().format(task.request.scheduledAt!.toLocal())}\n'
                      '${task.request.to.map((item) => item.email).join(', ')}'
                      '${task.lastError == null ? '' : '\n${context.l10n.lastError}: ${task.lastError}'}',
                    ),
                    isThreeLine: task.lastError != null,
                    trailing: IconButton(
                      onPressed: () => ref
                          .read(scheduledSendProvider.notifier)
                          .cancel(task.id),
                      icon: const Icon(Icons.close),
                      tooltip: context.l10n.cancelSchedule,
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
      loading: () => const ListTile(
        contentPadding: EdgeInsets.zero,
        title: LinearProgressIndicator(),
      ),
      error: (error, _) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(context.l10n.loadingFailed('$error')),
      ),
    );
  }
}

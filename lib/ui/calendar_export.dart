import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/strings.dart';
import '../logic/ics.dart';
import '../services/app_data.dart';
import 'helpers.dart';

/// Izvoz zadataka s rokom u kalendar (.ics fajl). Bez [projectId] idu svi
/// moji otvoreni zadaci s rokom.
Future<void> exportCalendar(BuildContext context, {String? projectId}) async {
  final data = context.read<AppData>();
  final tasks = (projectId == null ? data.myTasks : data.openIn(projectId)).where((t) => t.dueDate != null).toList();
  final go = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final tt = Theme.of(ctx).textTheme;
      final cs = Theme.of(ctx).colorScheme;
      return Padding(
        padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.tr('exportCalendar'), style: tt.titleLarge),
            const SizedBox(height: 8),
            Text(ctx.tr('exportCalendarCount', {'n': '${tasks.length}'}), style: tt.bodyMedium),
            const SizedBox(height: 12),
            for (final key in ['exportGoogle', 'exportApple', 'exportOutlook'])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.event_available_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(child: Text(ctx.tr(key), style: tt.bodySmall)),
                  ],
                ),
              ),
            Text(ctx.tr('exportOnce'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: tasks.isEmpty ? null : () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(ctx.tr('exportFile')),
              ),
            ),
          ],
        ),
      );
    },
  );
  if (go != true || !context.mounted) return;
  final names = {for (final p in data.projects) p.id: p.isInbox ? '' : p.name};
  final ics = Ics.build(tasks, projectNames: names);
  final bytes = Uint8List.fromList(utf8.encode(ics));
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'text/calendar', name: 'duha.ics')],
        fileNameOverrides: const ['duha.ics'],
        subject: 'Duha',
      ),
    );
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(context.lang, e));
  }
}

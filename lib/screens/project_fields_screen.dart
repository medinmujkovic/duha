import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/project.dart';
import '../services/app_data.dart';
import '../ui/app_icons.dart';
import '../ui/helpers.dart';

/// Najviše vlastitih polja po projektu (ekran zadatka ostaje pregledan).
const maxCustomFields = 10;

String fieldTypeLabel(BuildContext context, FieldType t) => context.tr(switch (t) {
  FieldType.text => 'fieldText',
  FieldType.number => 'fieldNumber',
  FieldType.select => 'fieldSelect',
});

IconData fieldTypeIcon(FieldType t) => switch (t) {
  FieldType.text => Icons.short_text_rounded,
  FieldType.number => Icons.numbers_rounded,
  FieldType.select => Icons.arrow_drop_down_circle_outlined,
};

/// Vlastita polja projekta (npr. "Budžet", "Klijent", "Faza").
class ProjectFieldsScreen extends StatelessWidget {
  const ProjectFieldsScreen({super.key, required this.projectId});

  final String projectId;

  Future<void> _edit(BuildContext context, Project p, [CustomField? field]) async {
    final r = await _showFieldEditor(context, field);
    if (r == null || !context.mounted) return;
    final list = [for (final f in p.fields) f.id == r.id ? r : f, if (field == null) r];
    fire(context, () => context.read<AppData>().repo.setFields(p.id, list));
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<AppData>();
    final p = data.projectById(projectId);
    if (p == null) return Scaffold(appBar: AppBar());
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('customFields'))),
      floatingActionButton: p.fields.length < maxCustomFields
          ? AddFab(tooltip: context.tr('addField'), onPressed: () => _edit(context, p))
          : null,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          IntroText(context.tr('customFieldsIntro')),
          if (p.fields.isEmpty) EmptyState(icon: AppIcons.field, text: context.tr('noFields')),
          for (final f in p.fields)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
              leading: Icon(fieldTypeIcon(f.type)),
              title: Text(f.name),
              subtitle: Text(
                f.type == FieldType.select
                    ? '${fieldTypeLabel(context, f.type)}: ${f.options.join(', ')}'
                    : fieldTypeLabel(context, f.type),
              ),
              onTap: () => _edit(context, p, f),
              trailing: IconButton(
                tooltip: context.tr('delete'),
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () async {
                  final ok = await confirm(
                    context,
                    context.tr('deleteFieldConfirm', {'name': f.name}),
                    okLabel: context.tr('delete'),
                    danger: true,
                  );
                  if (ok && context.mounted) {
                    fire(
                      context,
                      () => data.repo.setFields(p.id, [
                        for (final x in p.fields)
                          if (x.id != f.id) x,
                      ]),
                    );
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}

Future<CustomField?> _showFieldEditor(BuildContext context, CustomField? field) {
  final name = TextEditingController(text: field?.name ?? '');
  final options = TextEditingController(text: field?.options.join(', ') ?? '');
  var type = field?.type ?? FieldType.text;
  return showModalBottomSheet<CustomField>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: StatefulBuilder(
        builder: (ctx, setState) {
          void save() {
            final n = name.text.trim();
            if (n.isEmpty) return;
            final opts = options.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet().toList();
            if (type == FieldType.select && opts.isEmpty) return;
            Navigator.pop(
              ctx,
              CustomField(id: field?.id ?? Repository.newLocalId(), name: n, type: type, options: opts),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ctx.tr(field == null ? 'addField' : 'editField'), style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: ctx.tr('fieldName')),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in FieldType.values)
                      ChoiceChip(
                        avatar: Icon(fieldTypeIcon(t), size: 18),
                        label: Text(fieldTypeLabel(ctx, t)),
                        selected: type == t,
                        onSelected: (_) => setState(() => type = t),
                      ),
                  ],
                ),
                if (type == FieldType.select) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: options,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(labelText: ctx.tr('fieldOptions'), helperText: ctx.tr('tagsHint')),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: save, child: Text(ctx.tr('save'))),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/app_data.dart';
import '../services/home_widget_sync.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';

/// Postavke widgeta na početnom ekranu Androida: šta prikazuje, izgled i
/// broj zadataka. Otvara se iz Postavki ili dugmetom u samom widgetu.
class WidgetSettingsScreen extends StatelessWidget {
  const WidgetSettingsScreen({super.key});

  static const _styles = [
    ('teal', 'widgetStyleTeal', Color(0xFF0E7C66), Colors.white),
    ('light', 'widgetStyleLight', Colors.white, Color(0xFF10201E)),
    ('dark', 'widgetStyleDark', Color(0xFF141C1B), Color(0xFFEAF2F0)),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    final data = context.watch<AppData>();
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final sources = <(String, String)>[
      ('today', context.tr('widgetSourceToday')),
      ('plan', context.tr('myDay')),
      ('tomorrow', context.tr('tomorrow')),
      for (final p in data.projects) (p.id, p.isInbox ? context.tr('inbox') : '${p.emoji} ${p.name}'.trim()),
    ];
    final source = sources.any((e) => e.$1 == s.widgetSource) ? s.widgetSource : 'today';
    final style = _styles.firstWhere((e) => e.$1 == s.widgetStyle, orElse: () => _styles.first);
    final sample = HomeWidgetSync.pick(data, source: source, rows: s.widgetRows);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('widgetSettings'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // Pregled: približno kako widget izgleda s trenutnim postavkama.
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 0),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: style.$3,
                borderRadius: BorderRadius.circular(24),
                border: style.$1 == 'light' ? Border.all(color: cs.outlineVariant) : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          HomeWidgetSync.title(data, source, context.lang),
                          style: tt.titleMedium?.copyWith(color: style.$4, fontWeight: FontWeight.w800),
                        ),
                      ),
                      Icon(Icons.tune_rounded, size: 20, color: style.$4),
                      const SizedBox(width: 12),
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: style.$1 == 'light' ? const Color(0xFF0E7C66) : Colors.white24,
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (sample.isEmpty)
                    Text(
                      context.tr('widgetEmpty'),
                      style: tt.bodyMedium?.copyWith(color: style.$4.withValues(alpha: 0.7)),
                    ),
                  for (final t in sample)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      decoration: BoxDecoration(
                        color: style.$1 == 'light' ? const Color(0xFFF1F6F5) : Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle_outlined,
                            size: 22,
                            color: style.$1 == 'light' ? const Color(0xFF0E7C66) : style.$4,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tt.bodyMedium?.copyWith(color: style.$4),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          SectionHeader(context.tr('widgetShows')),
          for (final (id, label) in sources)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: pagePadding),
              leading: Icon(
                id == source ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: id == source ? cs.primary : cs.outline,
              ),
              title: Text(label),
              onTap: () => s.setWidgetSource(id),
            ),
          SectionHeader(context.tr('widgetLook')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final st in _styles)
                  ChoiceChip(
                    showCheckmark: false,
                    avatar: CircleAvatar(backgroundColor: st.$3, radius: 9),
                    label: Text(context.tr(st.$2)),
                    selected: st.$1 == style.$1,
                    onSelected: (_) => s.setWidgetStyle(st.$1),
                  ),
              ],
            ),
          ),
          SectionHeader(context.tr('widgetRows')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding - 8),
            child: Slider(
              value: s.widgetRows.toDouble(),
              min: 1,
              max: 5,
              divisions: 4,
              label: '${s.widgetRows}',
              onChanged: (v) => s.setWidgetRows(v.round()),
            ),
          ),
          if (HomeWidgetSync.supported)
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 0),
              child: FilledButton.icon(
                onPressed: () async {
                  final ok = await HomeWidgetSync.requestPin();
                  if (!ok && context.mounted) showSnack(context, context.tr('widgetAddManual'));
                },
                icon: const Icon(Icons.add_to_home_screen_rounded),
                label: Text(context.tr('widgetAdd')),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, 0),
            child: Text(context.tr('widgetHowTo'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

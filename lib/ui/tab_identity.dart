import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/settings_controller.dart';
import 'theme.dart';

/// Svaka glavna kartica ima svoju boju i ikonu, da se uvijek zna gdje ste.
class TabIdentity {
  const TabIdentity(this.key, this.icon, this.selected, this.color);

  final String key;
  final IconData icon;
  final IconData selected;

  /// Boja kartice; null znači boja izabrane teme (ekran Danas).
  final Color? color;

  static const all = [
    TabIdentity('today', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, null),
    TabIdentity('calendar', Icons.calendar_month_outlined, Icons.calendar_month_rounded, Color(0xFF2F6FDB)),
    TabIdentity('habits', Icons.local_fire_department_outlined, Icons.local_fire_department_rounded, Color(0xFFE0533D)),
    TabIdentity('projects', Icons.folder_open_outlined, Icons.folder_rounded, Color(0xFF7C5CDB)),
    TabIdentity('goals', Icons.flag_outlined, Icons.flag_rounded, Color(0xFF1F9D6B)),
  ];

  /// Boja kartice u ovoj temi (ili boja teme kad su boje kartica isključene).
  Color colorIn(BuildContext context) {
    final on = context.watch<SettingsController>().tabColors;
    return on && color != null
        ? AppTheme.forAccent(
            Theme.of(context).brightness,
            context.read<SettingsController>().palette,
            color,
          ).colorScheme.primary
        : Theme.of(context).colorScheme.primary;
  }
}

/// Ekran kartice dobija boju kartice za dugmad, oznake i zaglavlje.
class TabTheme extends StatelessWidget {
  const TabTheme({super.key, required this.tab, required this.child});

  final TabIdentity tab;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    if (!s.tabColors || tab.color == null) return child;
    return Theme(data: AppTheme.forAccent(Theme.of(context).brightness, s.palette, tab.color), child: child);
  }
}

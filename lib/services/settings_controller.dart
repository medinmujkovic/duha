import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/palette.dart';

/// Lokalne postavke uređaja: jezik, tema, podsjetnici, pročitani chatovi.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs) {
    _lang = _prefs.getString('lang') ?? _systemLang();
    _theme = ThemeMode.values.firstWhere(
      (m) => m.name == _prefs.getString('theme'),
      orElse: () => ThemeMode.system,
    );
    _reminders = _prefs.getBool('reminders') ?? true;
    _reminderMinutes = _prefs.getInt('reminderMinutes') ?? 60;
    _palette = DuhaPalette.byId(_prefs.getString('palette'));
  }

  final SharedPreferences _prefs;

  late String _lang;
  late ThemeMode _theme;
  late bool _reminders;
  late int _reminderMinutes;
  late DuhaPalette _palette;

  static String _systemLang() {
    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    // Bosanski, hrvatski i srpski govornici dobijaju bosanski interfejs.
    if (const ['bs', 'hr', 'sr', 'sh'].contains(code)) return 'bs';
    return 'en';
  }

  String get lang => _lang;
  Locale get locale => Locale(_lang);
  ThemeMode get themeMode => _theme;
  bool get remindersEnabled => _reminders;
  int get reminderMinutes => _reminderMinutes;
  DuhaPalette get palette => _palette;

  Future<void> setLang(String v) async {
    _lang = v;
    notifyListeners();
    await _prefs.setString('lang', v);
  }

  Future<void> setTheme(ThemeMode m) async {
    _theme = m;
    notifyListeners();
    await _prefs.setString('theme', m.name);
  }

  Future<void> setPalette(DuhaPalette p) async {
    _palette = p;
    notifyListeners();
    await _prefs.setString('palette', p.id);
  }

  Future<void> setReminders(bool v) async {
    _reminders = v;
    notifyListeners();
    await _prefs.setBool('reminders', v);
  }

  Future<void> setReminderMinutes(int v) async {
    _reminderMinutes = v;
    notifyListeners();
    await _prefs.setInt('reminderMinutes', v);
  }

  /// Kad je korisnik zadnji put otvorio chat (za oznaku nepročitanih poruka).
  DateTime chatSeen(String key) =>
      DateTime.fromMillisecondsSinceEpoch(_prefs.getInt('seen_$key') ?? 0);

  Future<void> markChatSeen(String key) async {
    await _prefs.setInt('seen_$key', DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
  }
}

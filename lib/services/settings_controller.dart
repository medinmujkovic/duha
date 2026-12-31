import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/palette.dart';

/// Lokalne postavke uređaja: jezik, tema, podsjetnici, pročitani chatovi.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs) {
    _lang = _prefs.getString('lang') ?? _systemLang();
    _theme = ThemeMode.values.firstWhere((m) => m.name == _prefs.getString('theme'), orElse: () => ThemeMode.system);
    _reminders = _prefs.getBool('reminders') ?? true;
    _reminderMinutes = _prefs.getInt('reminderMinutes') ?? 60;
    _palette = DuhaPalette.byId(_prefs.getString('palette'));
  }

  // ---------- Opće postavke prikaza (čuvaju se na uređaju) ----------

  /// Svaka kartica ima svoju boju.
  bool get tabColors => _prefs.getBool('tabColors') ?? true;
  Future<void> setTabColors(bool v) => _setBool('tabColors', v);

  /// Slavlje (konfete, zvuk vibracije) kad se nešto završi.
  bool get celebrations => _prefs.getBool('celebrations') ?? true;
  Future<void> setCelebrations(bool v) => _setBool('celebrations', v);

  /// Kartica koja se otvara pri pokretanju (0 = Danas).
  int get startTab => (_prefs.getInt('startTab') ?? 0).clamp(0, 4);
  Future<void> setStartTab(int v) => _setInt('startTab', v);

  /// Dnevni cilj: koliko zadataka i navika dnevno (za niz i nagrade).
  int get dailyGoal => (_prefs.getInt('dailyGoal') ?? 5).clamp(1, 30);
  Future<void> setDailyGoal(int v) => _setInt('dailyGoal', v);

  /// Raspored dijelova ekrana Danas: redoslijed i šta se vidi.
  static const todaySectionIds = ['score', 'habits', 'plan', 'overdue', 'today', 'tomorrow', 'noDate', 'waiting'];
  static const _todayHiddenByDefault = {'tomorrow'};

  List<String> get todayOrder {
    final saved = _prefs.getStringList('todayOrder') ?? const [];
    return [
      for (final id in saved)
        if (todaySectionIds.contains(id)) id,
      for (final id in todaySectionIds)
        if (!saved.contains(id)) id,
    ];
  }

  Set<String> get todayHidden => {...(_prefs.getStringList('todayHidden') ?? _todayHiddenByDefault.toList())};

  bool todayShows(String id) => !todayHidden.contains(id);

  Future<void> setTodayLayout(List<String> order, Set<String> hidden) async {
    notifyListeners();
    await _prefs.setStringList('todayOrder', order);
    await _prefs.setStringList('todayHidden', hidden.toList());
    notifyListeners();
  }

  /// Zadani projekat za brzi unos (null = Inbox).
  String? get defaultProjectId => _prefs.getString('defaultProject');
  Future<void> setDefaultProjectId(String? id) async {
    id == null ? await _prefs.remove('defaultProject') : await _prefs.setString('defaultProject', id);
    notifyListeners();
  }

  /// Widget na početnom ekranu: izvor ('today', 'plan', 'tomorrow' ili ID
  /// projekta), izgled ('teal', 'light', 'dark') i broj redova.
  String get widgetSource => _prefs.getString('widgetSource') ?? 'today';
  Future<void> setWidgetSource(String v) async {
    await _prefs.setString('widgetSource', v);
    notifyListeners();
  }

  String get widgetStyle => _prefs.getString('widgetStyle') ?? 'teal';
  Future<void> setWidgetStyle(String v) async {
    await _prefs.setString('widgetStyle', v);
    notifyListeners();
  }

  int get widgetRows => (_prefs.getInt('widgetRows') ?? 5).clamp(1, 5);
  Future<void> setWidgetRows(int v) => _setInt('widgetRows', v);

  Future<void> _setBool(String k, bool v) async {
    await _prefs.setBool(k, v);
    notifyListeners();
  }

  Future<void> _setInt(String k, int v) async {
    await _prefs.setInt(k, v);
    notifyListeners();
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
  DateTime chatSeen(String key) => DateTime.fromMillisecondsSinceEpoch(_prefs.getInt('seen_$key') ?? 0);

  Future<void> markChatSeen(String key) async {
    await _prefs.setInt('seen_$key', DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
  }
}

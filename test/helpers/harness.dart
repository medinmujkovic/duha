import 'package:flutter_test/flutter_test.dart';
import 'package:duha_app/app.dart';
import 'package:duha_app/models/activity.dart';
import 'package:duha_app/models/habit.dart';
import 'package:duha_app/models/project.dart';
import 'package:duha_app/models/task.dart';
import 'package:duha_app/screens/home_shell.dart';
import 'package:duha_app/services/app_data.dart';
import 'package:duha_app/services/auth_service.dart';
import 'package:duha_app/services/home_widget_sync.dart';
import 'package:duha_app/services/settings_controller.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Aplikacija nad lažnom bazom, bez Firebasea i prijave.
class Harness {
  Harness._(this.db, this.repo, this.settings);

  final FakeFirebaseFirestore db;
  final Repository repo;
  final SettingsController settings;

  static Future<Harness> create({
    String lang = 'bs',
    ThemeMode theme = ThemeMode.light,
    String palette = 'tirkiz',
  }) async {
    HomeWidgetSync.enabled = false;
    SharedPreferences.setMockInitialValues({'lang': lang, 'theme': theme.name, 'palette': palette});
    final prefs = await SharedPreferences.getInstance();
    final db = FakeFirebaseFirestore();
    final repo = Repository(db);
    await repo.ensureUser(uid: 'a', email: 'amra@duha.ba', name: 'Amra Hodžić', inboxName: 'Inbox');
    return Harness._(db, repo, SettingsController(prefs));
  }

  // U testovima s widgetima čita se preko get(), ne preko toka (.first),
  // jer se lažna baza i lažni sat testa inače mogu zaglaviti.
  Future<TaskItem> task(String sid, String id) async =>
      TaskItem.fromDoc(sid, await db.collection('spaces').doc(sid).collection('tasks').doc(id).get());

  Future<Project?> project(String id) async {
    final d = await db.collection('spaces').doc(id).get();
    return d.exists ? Project.fromDoc(d) : null;
  }

  Future<List<TaskItem>> openTasks(String sid) async {
    final q = await db.collection('spaces').doc(sid).collection('tasks').where('completedAt', isNull: true).get();
    return q.docs.map((d) => TaskItem.fromDoc(sid, d)).toList();
  }

  Future<List<Habit>> habits(String sid) async {
    final q = await db.collection('spaces').doc(sid).collection('habits').get();
    return q.docs.map((d) => Habit.fromDoc(sid, d)).toList();
  }

  Future<List<Activity>> activity(String sid) async {
    final q = await db.collection('spaces').doc(sid).collection('activity').get();
    return q.docs.map(Activity.fromDoc).toList();
  }

  Widget app({Widget home = const HomeShell()}) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      Provider<AuthService>.value(value: AuthService()),
      Provider<Repository>.value(value: repo),
      ChangeNotifierProvider<AppData>(
        create: (_) => AppData(repo: repo, uid: 'a', displayName: 'Amra Hodžić', email: 'amra@duha.ba'),
      ),
    ],
    child: Consumer<SettingsController>(builder: (context, s, _) => DuhaApp.materialApp(s, home: home)),
  );
}

/// Pusti animacije i čekanja da se završe.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
  await t.pumpAndSettle();
}

/// Visok ekran, da sav sadržaj stane bez pomjeranja.
Future<void> tall(WidgetTester t) async {
  t.view.physicalSize = const Size(420, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

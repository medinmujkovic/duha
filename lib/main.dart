import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'services/home_widget_sync.dart';
import 'services/notification_service.dart';
import 'services/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs);
  await initializeDateFormatting();

  Object? firebaseError;
  final options = DefaultFirebaseOptions.currentPlatform;
  if (options.projectId.startsWith('POPUNITI')) {
    firebaseError = 'not-configured';
  } else {
    try {
      await Firebase.initializeApp(options: options);
      // Rad bez interneta: lokalna kopija podataka na svim platformama.
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (e) {
      firebaseError = e;
    }
  }

  await NotificationService.instance.init();
  if (firebaseError == null) await HomeWidgetSync.registerCallback();

  runApp(DuhaApp(settings: settings, firebaseError: firebaseError));
}

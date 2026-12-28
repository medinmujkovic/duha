import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'l10n/strings.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';
import 'services/app_data.dart';
import 'services/auth_service.dart';
import 'services/repository.dart';
import 'services/settings_controller.dart';
import 'ui/helpers.dart';
import 'ui/theme.dart';

/// Ključ za poruke koje nisu vezane za jedan ekran (npr. odbijen upis).
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class DuhaApp extends StatelessWidget {
  const DuhaApp({super.key, required this.settings, this.firebaseError});

  final SettingsController settings;
  final Object? firebaseError;

  static Widget materialApp(SettingsController s, {required Widget home, TransitionBuilder? builder}) =>
      MaterialApp(
        title: 'Duha',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: s.locale,
        supportedLocales: AppStrings.supported.map(Locale.new).toList(),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.build(Brightness.light, s.palette),
        darkTheme: AppTheme.build(Brightness.dark, s.palette),
        themeMode: s.themeMode,
        builder: builder,
        home: home,
      );

  @override
  Widget build(BuildContext context) {
    if (firebaseError != null) {
      return ChangeNotifierProvider.value(
        value: settings,
        child: Consumer<SettingsController>(
          builder: (context, s, _) => materialApp(s, home: _FirebaseErrorScreen(error: firebaseError!)),
        ),
      );
    }
    final auth = AuthService();
    // Provideri su iznad MaterialApp-a da bi bili dostupni na svim ekranima.
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        Provider<AuthService>.value(value: auth),
        Provider<Repository>(create: (_) {
          final repo = Repository();
          repo.onWriteError = (e) => scaffoldMessengerKey.currentState
              ?.showSnackBar(SnackBar(content: Text(e.toString())));
          return repo;
        }),
        StreamProvider<User?>(create: (_) => auth.authStateChanges(), initialData: auth.currentUser),
      ],
      child: Consumer<SettingsController>(
        builder: (context, s, _) => materialApp(
          s,
          builder: (context, child) => _UserScope(child: child ?? const SizedBox()),
          home: const _AuthGate(),
        ),
      ),
    );
  }
}

/// Za prijavljenog korisnika daje [AppData] cijeloj aplikaciji.
class _UserScope extends StatelessWidget {
  const _UserScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<User?>();
    if (user == null) return child;
    return ChangeNotifierProvider<AppData>(
      key: ValueKey(user.uid),
      create: (ctx) {
        final pending = ctx.read<AuthService>().pendingName;
        return AppData(
          repo: ctx.read<Repository>(),
          uid: user.uid,
          email: user.email,
          displayName:
              (pending != null && pending.isNotEmpty) ? pending : AuthService.displayNameOf(user),
        );
      },
      child: child,
    );
  }
}

class _FirebaseErrorScreen extends StatelessWidget {
  const _FirebaseErrorScreen({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final notConfigured = error == 'not-configured';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 48, color: Theme.of(context).colorScheme.error),
                  const SizedBox(height: 16),
                  Text(context.tr('firebaseMissingTitle'), style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(notConfigured ? context.tr('firebaseMissingBody') : error.toString()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Prikazuje prijavu ili aplikaciju, zavisno od toga ko je prijavljen.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<User?>();
    if (user == null) return const AuthScreen();
    return _SignedIn(key: ValueKey(user.uid), user: user);
  }
}

class _SignedIn extends StatefulWidget {
  const _SignedIn({super.key, required this.user});

  final User user;

  @override
  State<_SignedIn> createState() => _SignedInState();
}

class _SignedInState extends State<_SignedIn> {
  late Future<void> _ready;

  @override
  void initState() {
    super.initState();
    _ready = _setup();
  }

  Future<void> _setup() {
    final data = context.read<AppData>();
    return data.repo.ensureUser(
      uid: widget.user.uid,
      email: widget.user.email,
      name: data.displayName,
      personalName: AppStrings.of(context.read<SettingsController>().lang, 'personalSpace'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        // Bez ličnog prostora ništa se ne može sačuvati, pa grešku prikažemo
        // umjesto da aplikacija radi naizgled normalno, a ništa ne pamti.
        if (snap.hasError) {
          return Scaffold(
            body: EmptyState(
              icon: Icons.cloud_off_rounded,
              text: '${context.tr('setupFailed')}\n\n${friendlyError(context.lang, snap.error!)}',
              action: FilledButton.icon(
                onPressed: () => setState(() => _ready = _setup()),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.tr('retry')),
              ),
            ),
          );
        }
        return const HomeShell();
      },
    );
  }
}

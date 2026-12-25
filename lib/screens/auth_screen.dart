import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/auth_service.dart';
import '../services/settings_controller.dart';
import '../ui/helpers.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      if (mounted) showSnack(context, friendlyError(context.lang, e));
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(context.lang, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthService>();
    _run(() => _register
        ? auth.register(_name.text, _email.text, _password.text)
        : auth.signInWithEmail(_email.text, _password.text));
  }

  void _reset() {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      showSnack(context, context.tr('errInvalidEmail'));
      return;
    }
    final msg = context.tr('resetSent');
    _run(() async {
      await context.read<AuthService>().sendPasswordReset(email);
      if (mounted) showSnack(context, msg);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = context.watch<SettingsController>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'bs', label: Text('BS')),
                          ButtonSegment(value: 'en', label: Text('EN')),
                        ],
                        selected: {settings.lang},
                        onSelectionChanged: (v) => settings.setLang(v.first),
                        showSelectedIcon: false,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cs.primary,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Icon(Icons.task_alt, size: 40, color: cs.onPrimary),
                    ),
                    const SizedBox(height: 16),
                    Text(context.tr('appName'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .displaySmall
                            ?.copyWith(fontWeight: FontWeight.w800, color: cs.primary)),
                    Text(context.tr('tagline'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant)),
                    const SizedBox(height: 32),
                    if (_register) ...[
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(labelText: context.tr('name')),
                        validator: (v) =>
                            (v ?? '').trim().isEmpty ? context.tr('errRequired') : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(labelText: context.tr('email')),
                      validator: (v) =>
                          (v ?? '').contains('@') ? null : context.tr('errInvalidEmail'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      decoration: InputDecoration(
                        labelText: context.tr('password'),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (v) =>
                          (v ?? '').length < 6 ? context.tr('errShortPassword') : null,
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: _busy
                          ? const SizedBox(
                              width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(context.tr(_register ? 'signUp' : 'signIn')),
                    ),
                    if (!_register)
                      TextButton(
                        onPressed: _busy ? null : _reset,
                        child: Text(context.tr('forgotPassword')),
                      ),
                    const SizedBox(height: 8),
                    Row(children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(context.tr('or')),
                      ),
                      const Expanded(child: Divider()),
                    ]),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(() => context.read<AuthService>().signInWithGoogle()),
                      icon: const Icon(Icons.account_circle_outlined),
                      label: Text(context.tr('signInGoogle')),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => setState(() => _register = !_register),
                      child: Text(context.tr(_register ? 'haveAccount' : 'noAccount')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

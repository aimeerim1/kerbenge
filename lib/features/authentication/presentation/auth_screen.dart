import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../data/auth.dart';

/// Registration or sign-in.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, required this.register});
  final bool register;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _login, _password, _repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authProvider.notifier);
    String? error;
    try {
      if (widget.register) {
        await auth.register(_name.text, _login.text, _password.text);
      } else {
        await auth.signIn(_login.text, _password.text);
      }
    } on AuthException catch (e) {
      error = 'auth.err_${e.code}';
    } catch (e) {
      error = 'common.error';
    }
    if (!mounted) return;
    if (error == null) {
      // The app has already replaced the welcome screen below.
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final register = widget.register;
    const gap = SizedBox(height: 14);
    final error = _error;

    return Scaffold(
      appBar: AppBar(),
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              TundukMark(
                  size: 44, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: BigText(t(register ? 'auth.register' : 'auth.signin'),
                    size: 48),
              ),
            ]),
            const SizedBox(height: 12),
            HornBand(color: AppColors.ochre.withValues(alpha: 0.6)),
            const SizedBox(height: 12),
            Text(t('auth.local_note')),
            const SizedBox(height: 22),
            if (register) ...[
              TextFormField(
                key: const Key('auth_name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: t('profile.name')),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? t('profile.required') : null,
              ),
              gap,
            ],
            TextFormField(
              key: const Key('auth_login'),
              controller: _login,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: t('auth.login')),
              validator: (v) =>
                  isValidLogin(v ?? '') ? null : t('auth.bad_login'),
            ),
            gap,
            TextFormField(
              key: const Key('auth_password'),
              controller: _password,
              obscureText: !_show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: t('auth.password'),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _show = !_show),
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                ),
              ),
              validator: (v) =>
                  (v ?? '').length < 8 ? t('auth.short_password') : null,
            ),
            if (register) ...[
              gap,
              TextFormField(
                key: const Key('auth_repeat'),
                controller: _repeat,
                obscureText: !_show,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: t('auth.repeat')),
                validator: (v) =>
                    v == _password.text ? null : t('auth.different'),
              ),
            ],
            const SizedBox(height: 20),
            if (error != null) NoticeBox(t(error)),
            FilledButton(
              key: const Key('auth_submit'),
              onPressed: _busy ? null : _submit,
              child: Text(t(_busy
                  ? 'auth.wait'
                  : register
                      ? 'auth.create'
                      : 'auth.signin')),
            ),
            gap,
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                          builder: (_) => AuthScreen(register: !register))),
              child: Text(t(register ? 'auth.have' : 'auth.no_account')),
            ),
          ]),
        ),
      ),
    );
  }
}

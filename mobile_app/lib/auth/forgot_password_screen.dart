import 'package:flutter/material.dart';

import 'auth_shell.dart';
import 'password_reset_api.dart';
import 'verify_code_screen.dart';

/// Étape 1 : l'utilisateur saisit son email.
class ForgotPasswordScreen extends StatefulWidget {
  final String baseUrl;
  final String initialEmail;

  const ForgotPasswordScreen({
    super.key,
    required this.baseUrl,
    this.initialEmail = '',
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailCtrl =
      TextEditingController(text: widget.initialEmail);
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Veuillez saisir votre email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return 'Adresse email invalide.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailCtrl.text.trim();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await PasswordResetApi.requestCode(widget.baseUrl, email);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VerifyCodeScreen(
            baseUrl: widget.baseUrl,
            email: email,
          ),
        ),
      );
    } on PasswordResetException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      icon: Icons.lock_reset,
      title: 'Mot de passe oublié ?',
      subtitle:
          'Saisissez l’email de votre compte. Nous vous enverrons un code pour réinitialiser votre mot de passe.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorBox(message: _error!),
            TextFormField(
              controller: _emailCtrl,
              enabled: !_loading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: _validateEmail,
              onFieldSubmitted: (_) {
                if (!_loading) _submit();
              },
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: AuthButtonLabel(
                loading: _loading,
                label: 'Envoyer le code',
                loadingLabel: 'Envoi en cours...',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loading ? null : () => Navigator.of(context).pop(),
              child: const Text('Retour à la connexion'),
            ),
          ],
        ),
      ),
    );
  }
}

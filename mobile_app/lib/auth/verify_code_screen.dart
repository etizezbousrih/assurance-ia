import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'auth_shell.dart';
import 'password_reset_api.dart';
import 'reset_password_screen.dart';

/// Étape 2 : saisie du code reçu par email.
class VerifyCodeScreen extends StatefulWidget {
  final String baseUrl;
  final String email;

  const VerifyCodeScreen({
    super.key,
    required this.baseUrl,
    required this.email,
  });

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  bool _resending = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final code = _codeCtrl.text.trim();

    // Le serveur vérifie le code à l'étape suivante (avec le nouveau mot de passe).
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResetPasswordScreen(
          baseUrl: widget.baseUrl,
          email: widget.email,
          code: code,
        ),
      ),
    );
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await PasswordResetApi.requestCode(widget.baseUrl, widget.email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Un nouveau code a été envoyé.')),
      );
    } on PasswordResetException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      icon: Icons.mark_email_read_outlined,
      title: 'Vérifiez votre email',
      subtitle: 'Saisissez le code reçu à l’adresse ${widget.email}.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorBox(message: _error!),
            TextFormField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
                color: AppColors.navy,
              ),
              decoration: const InputDecoration(
                labelText: 'Code de vérification',
                counterText: '',
              ),
              validator: (v) {
                final value = (v ?? '').trim();
                if (value.isEmpty) return 'Veuillez saisir le code.';
                if (value.length != 6) return 'Le code contient 6 chiffres.';
                return null;
              },
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _submit,
              child: const Text('Continuer'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _resending ? null : _resend,
              child: Text(
                _resending ? 'Envoi...' : 'Renvoyer le code',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

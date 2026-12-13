import 'package:flutter/material.dart';

import 'auth_shell.dart';
import 'password_rules.dart';
import 'password_reset_api.dart';

/// Étape 3 : choix du nouveau mot de passe.
class ResetPasswordScreen extends StatefulWidget {
  final String baseUrl;
  final String email;
  final String code;

  const ResetPasswordScreen({
    super.key,
    required this.baseUrl,
    required this.email,
    required this.code,
  });

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await PasswordResetApi.confirm(
        widget.baseUrl,
        widget.email,
        widget.code,
        _passwordCtrl.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mot de passe modifié. Vous pouvez vous connecter.'),
        ),
      );
      // Retour à la page de connexion.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on PasswordResetException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      icon: Icons.password_outlined,
      title: 'Nouveau mot de passe',
      subtitle: 'Choisissez un mot de passe d’au moins 8 caractères, avec une majuscule et un chiffre.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorBox(message: _error!),
            TextFormField(
              controller: _passwordCtrl,
              enabled: !_loading,
              obscureText: _obscure,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Nouveau mot de passe',
                helperText: kPasswordRulesHint,
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: validatePasswordRules,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirmCtrl,
              enabled: !_loading,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Confirmer le mot de passe',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              validator: (v) {
                if ((v ?? '') != _passwordCtrl.text) {
                  return 'Les mots de passe ne correspondent pas.';
                }
                return null;
              },
              onFieldSubmitted: (_) {
                if (!_loading) _submit();
              },
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: AuthButtonLabel(
                loading: _loading,
                label: 'Enregistrer',
                loadingLabel: 'Enregistrement...',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

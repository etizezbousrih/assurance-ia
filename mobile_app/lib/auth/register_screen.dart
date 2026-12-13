import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_shell.dart';
import 'password_rules.dart';

/// Inscription d'un assuré : POST /api/auth/register/
class RegisterScreen extends StatefulWidget {
  final String baseUrl;

  const RegisterScreen({super.key, required this.baseUrl});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String? _required(String? v, String message) {
    if ((v ?? '').trim().isEmpty) return message;
    return null;
  }

  String? _validatePhone(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Veuillez saisir votre téléphone.';
    final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return 'Numéro de téléphone invalide.';
    return null;
  }

  String? _validateEmail(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Veuillez saisir votre email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return 'Adresse email invalide.';
    }
    return null;
  }

  String _extractMessage(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final parts = <String>[];
        decoded.forEach((_, v) {
          parts.add(v is List ? v.join(' ') : v.toString());
        });
        if (parts.isNotEmpty) return parts.join('\n');
      }
    } catch (_) {}
    if (response.statusCode == 404) {
      return 'Service indisponible (404). Vérifiez les urls du serveur.';
    }
    return 'Erreur serveur (${response.statusCode}).';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final password = _passwordCtrl.text;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Les champs en trop sont ignorés par Django REST Framework :
      // on envoie plusieurs noms courants pour la confirmation du mot de passe.
      final body = <String, dynamic>{
        'email': email,
        'first_name': _firstNameCtrl.text.trim(),
        'last_name': _lastNameCtrl.text.trim(),
        'phone': phone,
        'password': password,
        'password2': password,
        'password_confirm': password,
        'confirm_password': password,
      };

      final response = await http
          .post(
            Uri.parse('${widget.baseUrl}/api/auth/register/'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Compte créé avec succès. Vous pouvez vous connecter.'),
          ),
        );
        // Retourne l'email à la page de connexion pour le pré-remplir.
        Navigator.of(context).pop(email);
      } else {
        setState(() => _error = _extractMessage(response));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Impossible de joindre le serveur. Vérifiez votre connexion.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      icon: Icons.person_add_alt_1_outlined,
      title: 'Créer un compte',
      subtitle:
          'Quelques informations suffisent. Vous compléterez votre profil après la connexion.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) AuthErrorBox(message: _error!),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _firstNameCtrl,
                    enabled: !_loading,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Prénom'),
                    validator: (v) => _required(v, 'Requis'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _lastNameCtrl,
                    enabled: !_loading,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Nom'),
                    validator: (v) => _required(v, 'Requis'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailCtrl,
              enabled: !_loading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: _validateEmail,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneCtrl,
              enabled: !_loading,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Téléphone',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: _validatePhone,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordCtrl,
              enabled: !_loading,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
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
              onFieldSubmitted: (_) {
                if (!_loading) _submit();
              },
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _loading ? null : _submit,
              child: AuthButtonLabel(
                loading: _loading,
                label: 'Créer mon compte',
                loadingLabel: 'Création en cours...',
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loading ? null : () => Navigator.of(context).pop(),
              child: const Text('J’ai déjà un compte'),
            ),
          ],
        ),
      ),
    );
  }
}

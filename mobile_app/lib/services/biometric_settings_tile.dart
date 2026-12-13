import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'biometric_service.dart';

/// Interrupteur « Connexion rapide » à placer dans l'onglet Profil.
///
/// [baseUrl] est facultatif mais recommandé : il permet d'activer la connexion
/// rapide même si le jeton de session n'est pas en mémoire (l'assuré saisit
/// alors son mot de passe une dernière fois).
class BiometricSettingsTile extends StatefulWidget {
  final String email;
  final String baseUrl;

  const BiometricSettingsTile({
    super.key,
    required this.email,
    this.baseUrl = '',
  });

  @override
  State<BiometricSettingsTile> createState() => _BiometricSettingsTileState();
}

class _BiometricSettingsTileState extends State<BiometricSettingsTile> {
  bool _loading = true;
  bool _busy = false;
  bool _available = false;
  bool _enabled = false;
  String _label = '';
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final available = await BiometricService.isAvailable();
    final enabled = await BiometricService.isEnabled();
    final label = available ? await BiometricService.label() : '';
    if (!mounted) return;
    setState(() {
      _available = available;
      _enabled = enabled;
      _label = label;
      _loading = false;
    });
  }

  void _say(String text, {required bool error}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (value) {
        await _enable();
      } else {
        await BiometricService.disable();
        _say('Connexion rapide désactivée.', error: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    await _load();
  }

  Future<void> _enable() async {
    final email = widget.email.trim();
    if (email.isEmpty) {
      _say(
        'Email introuvable : actualisez le profil puis réessayez.',
        error: true,
      );
      return;
    }

    final ok = await BiometricService.authenticate(
      'Confirmez votre identité pour activer la connexion rapide',
    );
    if (!ok) {
      final hint = BiometricService.failureHint;
      _say(
        hint.isEmpty ? 'Activation annulée.' : 'Activation impossible. $hint',
        error: true,
      );
      return;
    }
    if (!mounted) return;

    var refresh = SessionTokens.refresh;
    if (refresh.isEmpty) {
      refresh = await _refreshFromPassword(email);
      if (refresh.isEmpty) return; // le message est déjà affiché
    }

    await BiometricService.enable(email: email, refreshToken: refresh);
    SessionTokens.refresh = refresh;
    _say('Connexion rapide activée.', error: false);
  }

  /// Le jeton n'est pas en mémoire : on demande le mot de passe une dernière fois.
  Future<String> _refreshFromPassword(String email) async {
    if (widget.baseUrl.isEmpty) {
      _say(
        'Déconnectez-vous puis reconnectez-vous avec votre mot de passe, '
        'avant d’activer la connexion rapide.',
        error: true,
      );
      return '';
    }
    if (!mounted) return '';

    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (password == null || password.isEmpty) return '';

    try {
      final res = await http
          .post(
            Uri.parse('${widget.baseUrl}/api/auth/login/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 401) {
        _say('Mot de passe incorrect.', error: true);
        return '';
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _say('Erreur du serveur (${res.statusCode}).', error: true);
        return '';
      }
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final refresh = decoded is Map
          ? (decoded['refresh'] ?? '').toString()
          : '';
      if (refresh.isEmpty) {
        _say('Réponse invalide du serveur.', error: true);
        return '';
      }
      return refresh;
    } catch (error) {
      _say('Impossible de contacter le serveur. ($error)', error: true);
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    // Pas de capteur dans un navigateur : on n'affiche rien
    if (kIsWeb || _loading) return const SizedBox.shrink();

    return Card(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint),
            title: const Text('Connexion rapide'),
            subtitle: Text(
              _available
                  ? 'Se connecter avec $_label, sans saisir le mot de passe. '
                        'Le mot de passe n’est jamais enregistré.'
                  : 'Non disponible : aucun verrouillage d’écran n’est '
                        'configuré sur cet appareil.',
            ),
            value: _enabled,
            onChanged: (_available && !_busy) ? _toggle : null,
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? Colors.orange.shade800
                      : Colors.green.shade700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Boîte de dialogue qui possède son propre champ (évite les erreurs de
/// contrôleur détruit pendant l'animation de fermeture).
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _ctrl = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirmez votre mot de passe'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pour activer la connexion rapide, saisissez votre mot de passe '
            'une dernière fois. Il ne sera pas enregistré.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            obscureText: _obscure,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Mot de passe',
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Continuer'),
        ),
      ],
    );
  }
}
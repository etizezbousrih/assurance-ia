import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth/forgot_password_screen.dart';
import 'auth/register_screen.dart';
import 'theme/app_theme.dart';

typedef LoggedInBuilder = Widget Function(
  BuildContext context,
  String token,
  Map<String, dynamic> user,
);

class LoginPage extends StatefulWidget {
  final String baseUrl;
  final LoggedInBuilder onLoggedIn;

  const LoginPage({
    super.key,
    required this.baseUrl,
    required this.onLoggedIn,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();

  final _identifierCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  // Convertit la réponse HTTP en Map JSON.
  // Si le serveur renvoie autre chose que du JSON, retourne une Map vide.
  Map<String, dynamic> _parseJsonMap(http.Response response) {
    try {
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}

    return {};
  }

  // Récupère le message d'erreur retourné par le backend.
  String _extractErrorMessage(Map<String, dynamic> body) {
    final detail = body['detail'];
    final message = body['message'];
    final error = body['error'];

    if (detail != null && detail.toString().trim().isNotEmpty) {
      return detail.toString();
    }

    if (message != null && message.toString().trim().isNotEmpty) {
      return message.toString();
    }

    if (error != null && error.toString().trim().isNotEmpty) {
      return error.toString();
    }

    return 'Une erreur est survenue lors de la connexion.';
  }

  // Validation du formulaire.
  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Veuillez saisir votre email.';
    }

    final email = value.trim();

    final emailRegex = RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    );

    if (!emailRegex.hasMatch(email)) {
      return 'Veuillez saisir une adresse email valide.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Veuillez saisir votre mot de passe.';
    }

    return null;
  }

Future<void> _submitLogin() async {
    if (_submitting) return;

    final form = _formKey.currentState;

    if (form == null || !form.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final identifier = _identifierCtrl.text.trim();
    final password = _passwordCtrl.text;

    try {
      final sanitizedBase = widget.baseUrl
          .trim()
          .replaceAll(RegExp(r'^\[|\]$'), '')
          .replaceAll(RegExp(r'\]\(.*$'), '')
          .replaceAll(RegExp(r'/+$'), '');

      final uri = Uri.parse(
        '$sanitizedBase/api/auth/login/',
      );

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'email': identifier,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final body = _parseJsonMap(response);

      if (!mounted) return;

      // Vérification du statut HTTP.
      if (response.statusCode < 200 ||
          response.statusCode >= 300) {
        String message;

        if (response.statusCode == 401 ||
            response.statusCode == 400) {
          message = 'Email ou mot de passe incorrect.';
        } else if (response.statusCode == 403) {
          message = 'Accès refusé.';
        } else if (response.statusCode >= 500) {
          message = 'Erreur interne du serveur.';
        } else {
          message = _extractErrorMessage(body);
        }

        setState(() {
          _errorMessage = message;
        });

        return;
      }

      // Récupération du token JWT.
      final token = (body['access'] ?? '').toString().trim();

      // Récupération des informations utilisateur.
      final userData = body['user'];

      final Map<String, dynamic> user;

      if (userData is Map) {
        user = Map<String, dynamic>.from(userData);
      } else {
        user = {
          'email': identifier,
        };
      }

      // Conserve le refresh token pour pouvoir invalider la session
      // côté serveur lors de la déconnexion.
      final refresh = (body['refresh'] ?? '').toString().trim();
      if (refresh.isNotEmpty) {
        user['refresh_token'] = refresh;
      }

      // Vérification de la présence du token.
      if (token.isEmpty) {
        setState(() {
          _errorMessage =
              'Le serveur a répondu, mais aucun token d\'authentification '
              'n\'a été reçu.';
        });
        return;
      }

      // Vérification du rôle.
      final role = (user['role'] ??
              user['user_type'] ??
              user['type'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();

      // Si le rôle est présent, vérifier qu'il correspond à un assuré.
      if (role.isNotEmpty && role != 'assure') {
        setState(() {
          _errorMessage =
              'Cette application est réservée aux assurés. '
              'Les experts et administrateurs utilisent le portail web.';
        });
        return;
      }

      // Si le rôle est absent de la réponse, on garde
      // la compatibilité avec les API qui ne le renvoient pas.
      if (!mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (ctx) => widget.onLoggedIn(
            ctx,
            token,
            user,
          ),
        ),
      );
    } on TimeoutException {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            'Le serveur met trop de temps à répondre. '
            'Veuillez réessayer.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            'Impossible de contacter le serveur. '
            'Vérifiez votre connexion et que le backend est démarré.';
      });
      debugPrint('LOGIN_ERROR: $e');
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }
  Widget _buildErrorBox() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(color: Colors.red.shade900),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Connexion',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.navy,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Accédez à votre espace assuré.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            if (_errorMessage != null) _buildErrorBox(),
            TextFormField(
              controller: _identifierCtrl,
              enabled: !_submitting,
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
              controller: _passwordCtrl,
              enabled: !_submitting,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Afficher le mot de passe'
                      : 'Masquer le mot de passe',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: _submitting
                      ? null
                      : () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                ),
              ),
              validator: _validatePassword,
              onFieldSubmitted: (_) {
                if (!_submitting) _submitLogin();
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ForgotPasswordScreen(
                              baseUrl: widget.baseUrl,
                              initialEmail: _identifierCtrl.text.trim(),
                            ),
                          ),
                        ),
                child: const Text('Mot de passe oublié ?'),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _submitting ? null : _submitLogin,
              child: _submitting
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 12),
                        Text('Connexion en cours...'),
                      ],
                    )
                  : const Text('Se connecter'),
            ),
            const SizedBox(height: 14),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline, size: 14, color: AppColors.muted),
                SizedBox(width: 6),
                Text(
                  'Espace sécurisé réservé aux assurés',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegisterLink() {
    return TextButton(
      onPressed: _submitting
          ? null
          : () async {
              final email = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => RegisterScreen(baseUrl: widget.baseUrl),
                ),
              );
              if (email != null && mounted) {
                setState(() => _identifierCtrl.text = email);
              }
            },
      child: Text.rich(
        TextSpan(
          text: 'Pas encore de compte ? ',
          style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
          children: const [
            TextSpan(
              text: 'Créer un compte',
              style: TextStyle(
                color: AppColors.cyan,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrand() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: const Icon(
            Icons.shield_outlined,
            color: AppColors.cyan,
            size: 24,
          ),
        ),
        const SizedBox(width: 12),
        const Text(
          'Assurance Auto IA',
          style: TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildHeadline() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Votre assurance auto,\nsimple et intelligente.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Déclarez un sinistre et obtenez une analyse IA des dégâts en quelques minutes.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.8),
            fontSize: 14,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.night,
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 700;
          // Image 16:9 : sur téléphone elle forme une bannière en haut,
          // sur grand écran (web / tablette) elle couvre tout l'écran.
          final bannerH = c.maxWidth * 9 / 16;

          return Stack(
            children: [
              if (wide)
                Positioned.fill(
                  child: Image.asset(kCarSceneAsset, fit: BoxFit.cover),
                )
              else
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: bannerH,
                  child: Image.asset(kCarSceneAsset, fit: BoxFit.cover),
                ),
              if (wide)
                Positioned.fill(
                  child: ColoredBox(
                    color: AppColors.night.withValues(alpha: 0.55),
                  ),
                )
              else
                Positioned(
                  top: bannerH * 0.45,
                  left: 0,
                  right: 0,
                  height: bannerH * 0.56,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, AppColors.night],
                      ),
                    ),
                  ),
                ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildBrand(),
                          SizedBox(
                            height: wide ? 28 : math.max(bannerH - 110, 40.0),
                          ),
                          _buildHeadline(),
                          const SizedBox(height: 22),
                          _buildFormCard(),
                          const SizedBox(height: 14),
                          Center(child: _buildRegisterLink()),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
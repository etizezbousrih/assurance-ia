
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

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

  static const Color navy = Color(0xFF101D35);
  static const Color navyLight = Color(0xFF1C3152);
  static const Color gold = Color(0xFFD6B36A);
  static const Color background = Color(0xFFF5F6F9);

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _identifierCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _parseJsonMap(http.Response response) {
    try {
      final decoded = jsonDecode(
        utf8.decode(
          response.bodyBytes,
          allowMalformed: true,
        ),
      );

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}

    return {};
  }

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

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Veuillez saisir votre adresse email.';
    }

    final emailRegex = RegExp(
      r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
    );

    if (!emailRegex.hasMatch(value.trim())) {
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

    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final identifier = _identifierCtrl.text.trim();
    final password = _passwordCtrl.text;

    try {
      final uri = Uri.parse(
        '${widget.baseUrl}/api/auth/login/',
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

      final token = (body['access'] ?? '').toString().trim();

      final userData = body['user'];

      final Map<String, dynamic> user;

      if (userData is Map) {
        user = Map<String, dynamic>.from(userData);
      } else {
        user = {'email': identifier};
      }

      if (token.isEmpty) {
        setState(() {
          _errorMessage =
              'Aucun token d’authentification reçu du serveur.';
        });
        return;
      }

      final role = (user['role'] ??
              user['user_type'] ??
              user['type'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();

      if (role.isNotEmpty && role != 'assure') {
        setState(() {
          _errorMessage =
              'Cette application est réservée aux assurés. '
              'Les experts et administrateurs utilisent le portail web.';
        });
        return;
      }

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
            'Le serveur met trop de temps à répondre. Réessayez.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage =
            'Impossible de contacter le serveur. '
            'Vérifiez votre connexion et le démarrage du backend.';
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

  Widget _buildInput({
    required String label,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    TextInputAction textInputAction = TextInputAction.next,
    bool password = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: navy,
          ),
        ),
        const SizedBox(height: 9),
        TextFormField(
          controller: controller,
          enabled: !_submitting,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autocorrect: false,
          obscureText: password && _obscurePassword,
          validator: validator,
          onFieldSubmitted: password
              ? (_) {
                  if (!_submitting) _submitLogin();
                }
              : null,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: Colors.black38,
              fontSize: 13,
            ),
            prefixIcon: Icon(
              icon,
              color: navyLight,
              size: 21,
            ),
            suffixIcon: password
                ? IconButton(
                    onPressed: _submitting
                        ? null
                        : () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: Colors.grey,
                    ),
                  )
                : null,
            filled: true,
            fillColor: background,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 17,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: Color(0xFFE5E8EF),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: gold,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(
                color: Colors.redAccent,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        Container(
          width: 86,
          height: 86,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            shape: BoxShape.circle,
            border: Border.all(
              color: gold.withValues(alpha: 0.8),
              width: 1.5,
            ),
          ),
          child: const Icon(
            Icons.shield_outlined,
            size: 48,
            color: gold,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'ASSURANCE PREMIUM',
          style: TextStyle(
            color: gold,
            fontWeight: FontWeight.bold,
            letterSpacing: 3,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Bienvenue chez vous',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 27,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 9),
        const Text(
          'Votre protection, notre priorité.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white70,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    if (_errorMessage == null) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.red.shade200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            color: Colors.red.shade700,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              _errorMessage!,
              style: TextStyle(
                color: Colors.red.shade900,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 23,
                    vertical: 30,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildHeader(),

                      const SizedBox(height: 32),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(23),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(23),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 25,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Connexion',
                                style: TextStyle(
                                  color: navy,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 24,
                                ),
                              ),

                              const SizedBox(height: 7),

                              const Text(
                                'Connectez-vous à votre espace assuré.',
                                style: TextStyle(
                                  color: Colors.black54,
                                  fontSize: 13,
                                ),
                              ),

                              const SizedBox(height: 24),

                              _buildError(),

                              if (_errorMessage != null)
                                const SizedBox(height: 15),

                              _buildInput(
                                label: 'Adresse email',
                                hint: 'exemple@email.com',
                                controller: _identifierCtrl,
                                icon: Icons.email_outlined,
                                keyboardType: TextInputType.emailAddress,
                                validator: _validateEmail,
                              ),

                              const SizedBox(height: 19),

                              _buildInput(
                                label: 'Mot de passe',
                                hint: 'Votre mot de passe',
                                controller: _passwordCtrl,
                                icon: Icons.lock_outline,
                                validator: _validatePassword,
                                textInputAction: TextInputAction.done,
                                password: true,
                              ),

                              const SizedBox(height: 12),

                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'La page de réinitialisation sera ajoutée ensuite.',
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Text(
                                    'Mot de passe oublié ?',
                                    style: TextStyle(
                                      color: navyLight,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 12),

                              SizedBox(
                                height: 54,
                                child: ElevatedButton(
                                  onPressed: _submitting
                                      ? null
                                      : _submitLogin,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: navy,
                                    disabledBackgroundColor: navyLight,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                  ),
                                  child: _submitting
                                      ? const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            SizedBox(
                                              width: 19,
                                              height: 19,
                                              child:
                                                  CircularProgressIndicator(
                                                color: gold,
                                                strokeWidth: 2,
                                              ),
                                            ),
                                            SizedBox(width: 12),
                                            Text('Connexion...'),
                                          ],
                                        )
                                      : const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              'SE CONNECTER',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 1.2,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Icon(
                                              Icons.arrow_forward,
                                              color: gold,
                                              size: 20,
                                            ),
                                          ],
                                        ),
                                ),
                              ),

                              const SizedBox(height: 23),

                              Row(
                                children: [
                                  const Expanded(
                                    child: Divider(
                                      color: Color(0xFFE5E8EF),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      'ESPACE SÉCURISÉ',
                                      style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 10,
                                        letterSpacing: 1.2,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const Expanded(
                                    child: Divider(
                                      color: Color(0xFFE5E8EF),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 25),

                      const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: gold,
                            size: 16,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'Vos données sont protégées.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 15),

                      const Text(
                        '© 2026 Assurance Premium',
                        style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

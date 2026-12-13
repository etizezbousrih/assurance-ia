import 'dart:convert';

import 'package:http/http.dart' as http;

/// Erreur lisible renvoyée par le serveur.
class PasswordResetException implements Exception {
  final String message;
  PasswordResetException(this.message);

  @override
  String toString() => message;
}

/// Appels API du parcours « mot de passe oublié ».
///
/// IMPORTANT : adaptez ces 3 chemins à vos urls Django si besoin.
class PasswordResetApi {
  // Routes de vos vues Django :
//   ForgotPasswordView -> envoie le code par email
//   ResetPasswordView  -> vérifie le code ET change le mot de passe
  // Vérifiez ces deux chemins dans votre urls.py d'authentification.
  static const String requestPath = '/api/auth/password/forgot/';
  static const String confirmPath = '/api/auth/password/reset/';

  /// 1) Envoie le code de réinitialisation par email.
  static Future<void> requestCode(String baseUrl, String email) {
    return _post(baseUrl, requestPath, {'email': email});
  }

  /// 2) Vérifie le code et enregistre le nouveau mot de passe.
  static Future<void> confirm(
    String baseUrl,
    String email,
    String code,
    String newPassword,
  ) {
    return _post(baseUrl, confirmPath, {
      'email': email,
      'code': code,
      'new_password': newPassword,
    });
  }

  static Future<void> _post(
    String baseUrl,
    String path,
    Map<String, dynamic> body,
  ) async {
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl$path'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw PasswordResetException(
        'Impossible de joindre le serveur. Vérifiez votre connexion.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) return;

    throw PasswordResetException(_extractMessage(response));
  }

  static String _extractMessage(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        for (final key in ['detail', 'message', 'error']) {
          final v = decoded[key];
          if (v != null && v.toString().trim().isNotEmpty) return v.toString();
        }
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
}

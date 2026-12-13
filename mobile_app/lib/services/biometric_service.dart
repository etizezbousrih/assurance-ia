import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Jetons de la session en cours (en mémoire uniquement, jamais sur disque).
class SessionTokens {
  SessionTokens._();

  static String access = '';
  static String refresh = '';

  static void clear() {
    access = '';
    refresh = '';
  }
}

/// « sami.gharbi@demo.tn » -> « sa***@demo.tn »
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final name = email.substring(0, at);
  final keep = name.length <= 2 ? name.length : 2;
  return '${name.substring(0, keep)}***${email.substring(at)}';
}

/// Connexion rapide par empreinte / visage / code du téléphone.
///
/// Ce qui est stocké dans le coffre sécurisé du téléphone (Keystore Android,
/// Keychain iOS) : l'email et le jeton de renouvellement (refresh token).
/// Le mot de passe n'est JAMAIS enregistré.
class BiometricService {
  BiometricService._();

  static final LocalAuthentication _auth = LocalAuthentication();
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _kEnabled = 'bio_enabled';
  static const String _kEmail = 'bio_email';
  static const String _kRefresh = 'bio_refresh_token';

  /// Cause technique du dernier échec de vérification (vide si tout va bien).
  static String lastError = '';

  /// Explication lisible du dernier échec, pour aider au diagnostic.
  static String get failureHint {
    final e = lastError.toLowerCase();
    if (e.isEmpty || e.contains('cancel')) return '';
    if (e.contains('fragment')) {
      return 'Android : MainActivity doit hériter de FlutterFragmentActivity.';
    }
    if (e.contains('appcompat') || e.contains('theme')) {
      return 'Android : le thème de l’application doit être de type AppCompat (styles.xml).';
    }
    if (e.contains('notenrolled') ||
        e.contains('not_enrolled') ||
        e.contains('passcodenotset') ||
        e.contains('passcode_not_set')) {
      return 'Aucune empreinte ni code d’écran n’est enregistré sur le téléphone.';
    }
    if (e.contains('lockout') || e.contains('locked')) {
      return 'Trop d’essais : patientez un instant puis réessayez.';
    }
    if (e.contains('notavailable') || e.contains('not_available')) {
      return 'Le capteur est indisponible.';
    }
    return 'Détail : $lastError';
  }

  /// Le téléphone sait-il vérifier l'identité (empreinte, visage ou code) ?
  /// Toujours faux dans un navigateur.
  static Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported();
    } catch (error) {
      debugPrint('BIO_AVAILABLE_ERROR: $error');
      return false;
    }
  }

  /// Texte affiché à l'utilisateur selon le capteur disponible.
  static Future<String> label() async {
    try {
      final types = await _auth.getAvailableBiometrics();
      if (types.contains(BiometricType.face)) {
        return 'reconnaissance faciale';
      }
      if (types.contains(BiometricType.fingerprint)) {
        return 'empreinte digitale';
      }
    } catch (_) {}
    return 'verrouillage de l’appareil';
  }

  /// Ouvre la fenêtre système de vérification. Vrai si l'identité est confirmée.
  /// Si aucune empreinte n'est enregistrée, le système propose le code du téléphone.
  static Future<bool> authenticate(String reason) async {
    lastError = '';
    try {
      final ok = await _auth.authenticate(localizedReason: reason);
      if (!ok) lastError = 'user_cancel';
      return ok;
    } catch (error) {
      lastError = error.toString();
      debugPrint('BIO_AUTH_ERROR: $error');
      return false;
    }
  }

  static Future<bool> isEnabled() async {
    try {
      return (await _storage.read(key: _kEnabled)) == '1';
    } catch (_) {
      return false;
    }
  }

  static Future<String> savedEmail() async {
    try {
      return (await _storage.read(key: _kEmail)) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<String> savedRefreshToken() async {
    try {
      return (await _storage.read(key: _kRefresh)) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> enable({
    required String email,
    required String refreshToken,
  }) async {
    await _storage.write(key: _kEnabled, value: '1');
    await _storage.write(key: _kEmail, value: email);
    await _storage.write(key: _kRefresh, value: refreshToken);
  }

  /// Le serveur change le jeton à chaque renouvellement : il faut garder le dernier.
  static Future<void> saveRefreshToken(String token) async {
    await _storage.write(key: _kRefresh, value: token);
  }

  static Future<void> disable() async {
    try {
      await _storage.delete(key: _kEnabled);
      await _storage.delete(key: _kEmail);
      await _storage.delete(key: _kRefresh);
    } catch (_) {}
  }
}
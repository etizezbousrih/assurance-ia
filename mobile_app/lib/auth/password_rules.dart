/// Mêmes règles que le serveur Django (check_password_rules) :
/// 8 caractères minimum, une majuscule et un chiffre.
String? validatePasswordRules(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Veuillez saisir un mot de passe.';
  if (v.length < 8) return 'Au moins 8 caractères.';
  if (!RegExp(r'[A-Z]').hasMatch(v)) return 'Ajoutez une majuscule.';
  if (!RegExp(r'\d').hasMatch(v)) return 'Ajoutez un chiffre.';
  return null;
}

const String kPasswordRulesHint =
    '8 caractères minimum, avec une majuscule et un chiffre';

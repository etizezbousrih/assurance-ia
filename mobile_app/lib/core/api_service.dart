
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'token_storage.dart';

class ApiService {
  // Flutter Web / Chrome sur ton PC :
  static const String baseUrl = 'http://127.0.0.1:8000';

  // Pour Android Emulator, remplacer par :
  // static const String baseUrl = 'http://10.0.2.2:8000';

  // Pour un téléphone physique, utiliser l'IP locale du PC.

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final url = Uri.parse('$baseUrl/api/auth/login/');

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'email': email,
        'password': password,
      }),
    );

    final data = jsonDecode(response.body);

    if (response.statusCode == 200) {
      await TokenStorage.saveTokens(
        access: data['access'],
        refresh: data['refresh'],
      );

      return data;
    }

    throw Exception(
      data['detail'] ?? 'Email ou mot de passe incorrect',
    );
  }

  // GET : récupérer des données
  static Future<dynamic> get(String endpoint) async {
    final token = await TokenStorage.getAccessToken();

    final response = await http.get(
      Uri.parse('$baseUrl$endpoint'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    return _handleResponse(response);
  }

  // POST : envoyer des données
  static Future<dynamic> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final token = await TokenStorage.getAccessToken();

    final response = await http.post(
      Uri.parse('$baseUrl$endpoint'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );

    return _handleResponse(response);
  }

  // PATCH : modifier des données
  static Future<dynamic> patch(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final token = await TokenStorage.getAccessToken();

    final response = await http.patch(
      Uri.parse('$baseUrl$endpoint'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );

    return _handleResponse(response);
  }

  // DELETE : supprimer
  static Future<dynamic> delete(String endpoint) async {
    final token = await TokenStorage.getAccessToken();

    final response = await http.delete(
      Uri.parse('$baseUrl$endpoint'),
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      },
    );

    return _handleResponse(response);
  }

  // Vérifier les réponses Django
  static dynamic _handleResponse(http.Response response) {
    if (response.body.isEmpty) {
      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        return null;
      }

      throw Exception('Erreur serveur ${response.statusCode}');
    }

    final data = jsonDecode(response.body);

    if (response.statusCode >= 200 &&
        response.statusCode < 300) {
      return data;
    }

    throw Exception(
      'Erreur ${response.statusCode} : ${data.toString()}',
    );
  }
}

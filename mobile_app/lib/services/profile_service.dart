import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_model.dart';

class ProfileService {
  final String baseUrl;
  final String token;

  ProfileService({
    required this.baseUrl,
    required this.token,
  });

  Map<String, String> get headers => {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

  String _imageMime(String name) {
    final ext = name.toLowerCase();

    if (ext.endsWith('.png')) return 'image/png';
    if (ext.endsWith('.webp')) return 'image/webp';
    if (ext.endsWith('.gif')) return 'image/gif';

    return 'image/jpeg';
  }

  Future<UserModel> getProfile() async {
    final response = await http.get(
      Uri.parse('$baseUrl/api/auth/me/'),
      headers: headers,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return UserModel.fromJson(Map<String, dynamic>.from(data));
    }

    throw Exception('Impossible de charger le profil (${response.statusCode})');
  }

  Future<UserModel> updateProfile({
    required String firstName,
    required String lastName,
    required String phone,
    XFile? photo,
    XFile? cinFront,
    XFile? cinBack,
    XFile? permisImage,
  }) async {
    final request = http.MultipartRequest(
      'PATCH',
      Uri.parse('$baseUrl/api/auth/me/'),
    );

    request.headers.addAll(headers);

    request.fields['first_name'] = firstName;
    request.fields['last_name'] = lastName;
    request.fields['phone'] = phone;

    Future<void> addFile(
      XFile? file,
      String field,
    ) async {
      if (file == null) return;

      final bytes = await file.readAsBytes();

      request.files.add(
        http.MultipartFile.fromBytes(
          field,
          bytes,
          filename: file.name,
          contentType: MediaType.parse(_imageMime(file.name)),
        ),
      );
    }

    await addFile(photo, 'photo');
    await addFile(cinFront, 'cin_front');
    await addFile(cinBack, 'cin_back');
    await addFile(permisImage, 'permis_image');

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    final body = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final data = jsonDecode(body);
      return UserModel.fromJson(Map<String, dynamic>.from(data));
    }

    throw Exception('Erreur profil ${response.statusCode} : $body');
  }
}
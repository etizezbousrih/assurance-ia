import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_theme.dart';

/// Écran « Vérifier mon identité » : CIN recto, CIN verso, permis de conduire.
/// Le serveur lit les documents (OCR), vérifie leur type et compare le nom
/// avec celui du compte. L'écran se ferme avec `true` si la vérification réussit.
class IdentityVerificationScreen extends StatefulWidget {
  final String baseUrl;
  final String token;

  const IdentityVerificationScreen({
    super.key,
    required this.baseUrl,
    required this.token,
  });

  @override
  State<IdentityVerificationScreen> createState() =>
      _IdentityVerificationScreenState();
}

class _DocSlot {
  final String field; // nom du champ attendu par l'API
  final String title;
  final String hint;
  final IconData icon;
  XFile? file;
  Uint8List? bytes;
  String? error;

  _DocSlot(this.field, this.title, this.hint, this.icon);
}

class _IdentityVerificationScreenState
    extends State<IdentityVerificationScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _sending = false;
  String? _globalError;

  final List<_DocSlot> _slots = [
    _DocSlot('cin_front', 'CIN : recto',
        'Face avec votre photo, votre nom et le numéro à 8 chiffres.',
        Icons.badge_outlined),
    _DocSlot('cin_back', 'CIN : verso',
        'Face arrière de la carte d’identité nationale.',
        Icons.flip_outlined),
    _DocSlot('permis_image', 'Permis de conduire',
        'Face avec votre nom, au format carte ou papier.',
        Icons.directions_car_outlined),
  ];

  bool get _complete => _slots.every((s) => s.file != null);

  Future<void> _pick(_DocSlot slot) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    try {
      final file = await _picker.pickImage(
        source: source,
        imageQuality: 92,
        maxWidth: 2400,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        slot.file = file;
        slot.bytes = bytes;
        slot.error = null;
        _globalError = null;
      });
    } catch (e) {
      if (mounted) setState(() => slot.error = 'Impossible de charger la photo : $e');
    }
  }

  MediaType _mediaType(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return MediaType('image', 'png');
    if (n.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<void> _submit() async {
    if (!_complete || _sending) return;
    setState(() {
      _sending = true;
      _globalError = null;
      for (final s in _slots) {
        s.error = null;
      }
    });

    try {
      // Même route que la mise à jour du profil (GET /api/auth/me/ dans main.dart).
      // Adaptez-la si votre ProfileScreen utilise une autre URL.
      final request = http.MultipartRequest(
        'PATCH',
        Uri.parse('${widget.baseUrl}/api/auth/me/'),
      );
      request.headers['Accept'] = 'application/json';
      if (widget.token.trim().isNotEmpty) {
        request.headers['Authorization'] = 'Bearer ${widget.token.trim()}';
      }
      for (final s in _slots) {
        request.files.add(http.MultipartFile.fromBytes(
          s.field,
          s.bytes!,
          filename: s.file!.name,
          contentType: _mediaType(s.file!.name),
        ));
      }

      final streamed =
          await request.send().timeout(const Duration(seconds: 90));
      final res = await http.Response.fromStream(streamed);
      dynamic body;
      try {
        body = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {}

      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Identité vérifiée avec succès.')),
        );
        Navigator.of(context).pop(true);
        return;
      }

      setState(() {
        if (body is Map) {
          // DRF renvoie {champ: ["message"]} ; on affiche chaque message
          // sous le bon document.
          String? text(dynamic v) =>
              v == null ? null : (v is List ? v.join(' ') : v.toString());
          for (final s in _slots) {
            s.error = text(body[s.field]);
          }
          final others = [
            text(body['detail']),
            text(body['non_field_errors']),
            text(body['first_name']),
            text(body['last_name']),
          ].whereType<String>().toList();
          if (others.isNotEmpty) {
            _globalError = others.join('\n');
          } else if (_slots.any((s) => s.error != null)) {
            _globalError = 'Certains documents sont refusés : corrigez-les puis réessayez.';
          }
        }
        _globalError ??= 'Vérification impossible (HTTP ${res.statusCode}).';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _globalError = 'Impossible de joindre le serveur : $e');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _slotCard(_DocSlot s) {
    final hasError = s.error != null;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hasError ? Colors.red.shade300 : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(s.icon, color: AppColors.blue),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(s.title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                if (s.file != null && !hasError)
                  const Icon(Icons.check_circle, color: Colors.green),
              ],
            ),
            const SizedBox(height: 4),
            Text(s.hint,
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 10),
            if (s.bytes != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(s.bytes!,
                    height: 150, width: double.infinity, fit: BoxFit.cover),
              ),
            if (hasError)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline,
                        size: 18, color: Colors.red.shade700),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(s.error!,
                          style: TextStyle(color: Colors.red.shade700)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _sending ? null : () => _pick(s),
              icon: Icon(s.file == null
                  ? Icons.add_a_photo_outlined
                  : Icons.refresh),
              label: Text(s.file == null ? 'Ajouter la photo' : 'Changer la photo'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vérifier mon identité')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.blue.shade50,
            child: const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Envoyez des photos nettes de vos vrais documents. '
                'Le nom écrit sur la CIN et sur le permis doit être exactement '
                'celui de votre compte. Évitez les reflets et cadrez toute la carte.',
                style: TextStyle(height: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_globalError != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(_globalError!),
            ),
          for (final s in _slots) ...[
            _slotCard(s),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.blue,
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: (_complete && !_sending) ? _submit : null,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.verified_user_outlined),
            label: Text(_sending
                ? 'Vérification en cours...'
                : 'Vérifier mon identité'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
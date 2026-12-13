import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/user_model.dart';
import '../services/profile_service.dart';

class ProfileScreen extends StatefulWidget {
  final String token;
  final String baseUrl;

  /// Appelé après un enregistrement réussi (ex. pour recharger le profil
  /// dans main.dart et mettre à jour « identité vérifiée »).
  final VoidCallback? onSaved;

  const ProfileScreen({
    super.key,
    required this.token,
    required this.baseUrl,
    this.onSaved,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileService _service;
  final ImagePicker _picker = ImagePicker();

  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  UserModel? _user;

  XFile? _photo;
  XFile? _cinFront;
  XFile? _cinBack;
  XFile? _permis;

  bool _loading = true;
  bool _saving = false;
  bool _editing = false;

  String? _error;
  String? _success;

  /// Erreurs de vérification par document : {cin_front: "message", ...}
  Map<String, String> _docErrors = {};

  @override
  void initState() {
    super.initState();

    _service = ProfileService(
      baseUrl: widget.baseUrl,
      token: widget.token,
    );

    _loadProfile();
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // CHARGEMENT DU PROFIL
  // ------------------------------------------------------------

  Future<void> _loadProfile() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final user = await _service.getProfile();

      if (!mounted) return;

      setState(() {
        _user = user;

        _firstNameCtrl.text = user.firstName;
        _lastNameCtrl.text = user.lastName;
        _phoneCtrl.text = user.phone;

        _photo = null;
        _cinFront = null;
        _cinBack = null;
        _permis = null;
        _docErrors = {};

        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Impossible de charger le profil : $e';
        _loading = false;
      });
    }
  }

  // ------------------------------------------------------------
  // SELECTION DES IMAGES
  // ------------------------------------------------------------

  /// Choix de la source : appareil photo ou galerie.
  Future<ImageSource?> _chooseSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(String field) async {
    if (!_editing || _saving) return;

    final source = await _chooseSource();
    if (source == null || !mounted) return;

    try {
      final image = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 2400, // photo lisible pour l'OCR, fichier < 8 Mo
      );

      if (image == null || !mounted) return;

      setState(() {
        switch (field) {
          case 'photo':
            _photo = image;
            break;

          case 'cin_front':
            _cinFront = image;
            break;

          case 'cin_back':
            _cinBack = image;
            break;

          case 'permis_image':
            _permis = image;
            break;
        }

        _docErrors = Map<String, String>.from(_docErrors)..remove(field);
        _error = null;
        _success = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = 'Erreur lors de la sélection de l’image : $e';
      });
    }
  }

  // ------------------------------------------------------------
  // ERREURS DU SERVEUR
  // ------------------------------------------------------------

  /// Extrait {champ: message} du JSON renvoyé par Django (DRF),
  /// même s'il est entouré d'un texte d'exception.
  Map<String, String> _parseApiErrors(Object e) {
    final text = e.toString();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start == -1 || end <= start) return {};
    try {
      final decoded = jsonDecode(text.substring(start, end + 1));
      if (decoded is! Map) return {};
      return decoded.map((k, v) => MapEntry(
            k.toString(),
            v is List ? v.join(' ') : v.toString(),
          ));
    } catch (_) {
      return {};
    }
  }

  // ------------------------------------------------------------
  // ENREGISTREMENT
  // ------------------------------------------------------------

  bool get _hasNewIdentityDoc =>
      _cinFront != null || _cinBack != null || _permis != null;

  Future<void> _saveProfile() async {
    if (_firstNameCtrl.text.trim().isEmpty ||
        _lastNameCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().isEmpty) {
      setState(() {
        _error = 'Veuillez remplir le prénom, le nom et le téléphone.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
      _success = null;
      _docErrors = {};
    });

    try {
      final updated = await _service.updateProfile(
        firstName: _firstNameCtrl.text.trim(),
        lastName: _lastNameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        photo: _photo,
        cinFront: _cinFront,
        cinBack: _cinBack,
        permisImage: _permis,
      );

      if (!mounted) return;

      setState(() {
        _user = updated;

        _photo = null;
        _cinFront = null;
        _cinBack = null;
        _permis = null;
        _docErrors = {};

        _editing = false;
        _saving = false;
        _success = updated.isVerified
            ? 'Profil mis à jour. Votre identité est vérifiée.'
            : 'Profil mis à jour avec succès.';
      });

      widget.onSaved?.call();
    } catch (e) {
      if (!mounted) return;

      final errors = _parseApiErrors(e);
      final docErrors = <String, String>{
        for (final k in const [
          'photo',
          'cin_front',
          'cin_back',
          'permis_image',
        ])
          if (errors[k] != null) k: errors[k]!,
      };
      final others = [
        errors['detail'],
        errors['non_field_errors'],
        errors['first_name'],
        errors['last_name'],
        errors['phone'],
      ].whereType<String>().toList();

      setState(() {
        _docErrors = docErrors;
        _error = others.isNotEmpty
            ? others.join('\n')
            : docErrors.isNotEmpty
                ? 'Certains documents sont refusés : corrigez-les ci-dessous.'
                : 'Erreur lors de l’enregistrement : $e';
        _saving = false;
      });
    }
  }

  // ------------------------------------------------------------
  // ANNULATION
  // ------------------------------------------------------------

  void _cancelEditing() {
    final user = _user;
    if (user == null) return;

    setState(() {
      _firstNameCtrl.text = user.firstName;
      _lastNameCtrl.text = user.lastName;
      _phoneCtrl.text = user.phone;

      _photo = null;
      _cinFront = null;
      _cinBack = null;
      _permis = null;
      _docErrors = {};

      _editing = false;
      _error = null;
      _success = null;
    });
  }

  // ------------------------------------------------------------
  // URL DES IMAGES
  // ------------------------------------------------------------

  String _imageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';

    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }

    final base = widget.baseUrl.replaceAll(RegExp(r'/+$'), '');

    final normalizedPath = path.startsWith('/')
        ? path
        : '/$path';

    return '$base$normalizedPath';
  }

  // ------------------------------------------------------------
  // COMPLETION DU PROFIL
  // ------------------------------------------------------------

  double get _completion {
    final user = _user;
    if (user == null) return 0;

    int completed = 0;
    const total = 7;

    if (user.firstName.trim().isNotEmpty) completed++;
    if (user.lastName.trim().isNotEmpty) completed++;
    if (user.phone.trim().isNotEmpty) completed++;
    if ((user.photo ?? '').isNotEmpty) completed++;
    if ((user.cinFront ?? '').isNotEmpty) completed++;
    if ((user.cinBack ?? '').isNotEmpty) completed++;
    if ((user.permisImage ?? '').isNotEmpty) completed++;

    return completed / total;
  }

  // ------------------------------------------------------------
  // MESSAGE
  // ------------------------------------------------------------

  Widget _buildBanner({
    required String message,
    required bool success,
  }) {
    final color = success ? Colors.green : Colors.red;

    final textColor = success
        ? Colors.green.shade700
        : Colors.red.shade700;

    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            success
                ? Icons.check_circle_outline
                : Icons.error_outline,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: textColor),
            ),
          ),
          IconButton(
            onPressed: () {
              setState(() {
                _error = null;
                _success = null;
              });
            },
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // HEADER
  // ------------------------------------------------------------

  Widget _buildHeader() {
    final user = _user!;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF102C50),
            Color(0xFF20558A),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Stack(
                children: [
                  _avatar(),
                  if (_editing)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: InkWell(
                        onTap: () => _pickImage('photo'),
                        child: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: Color(0xFF16416D),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName.trim().isEmpty
                          ? 'Mon profil'
                          : user.fullName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 21,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      user.email,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            user.isVerified
                                ? Icons.verified_user
                                : Icons.person_outline,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            user.isVerified
                                ? 'Identité vérifiée'
                                : 'Identité non vérifiée',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Complétion du profil',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              Text(
                '${(_completion * 100).round()}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: _completion,
              minHeight: 9,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _completion == 1
                  ? 'Votre profil est complet.'
                  : 'Complétez vos informations et vos documents.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // PHOTO DE PROFIL
  // ------------------------------------------------------------

  Widget _avatar() {
    final stored = _user?.photo;
    final image = _photo;

    return CircleAvatar(
      radius: 42,
      backgroundColor: Colors.white.withValues(alpha: 0.2),
      child: ClipOval(
        child: SizedBox(
          width: 84,
          height: 84,
          child: image != null
              ? FutureBuilder<Uint8List>(
                  future: image.readAsBytes(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Icon(
                        Icons.person,
                        size: 42,
                        color: Colors.white,
                      );
                    }

                    if (!snapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    return Image.memory(
                      snapshot.data!,
                      fit: BoxFit.cover,
                    );
                  },
                )
              : stored != null && stored.isNotEmpty
                  ? Image.network(
                      _imageUrl(stored),
                      fit: BoxFit.cover,
                      headers: {
                        'Authorization': 'Bearer ${widget.token}',
                      },
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.person,
                        size: 42,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(
                      Icons.person,
                      size: 42,
                      color: Colors.white,
                    ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TITRE DE SECTION
  // ------------------------------------------------------------

  Widget _sectionTitle(
    String title,
    String subtitle,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 16,
        top: 8,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF4FA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: const Color(0xFF174775),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // CHAMPS
  // ------------------------------------------------------------

  Widget _input({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    TextInputType keyboard = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      enabled: _editing && !_saving,
      keyboardType: keyboard,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: !_editing,
        fillColor: const Color(0xFFF5F7FA),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // INFORMATIONS PERSONNELLES
  // ------------------------------------------------------------

  Widget _buildPersonalInfo() {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionTitle(
              'Informations personnelles',
              'Votre nom doit être identique à celui de votre CIN et de votre permis',
              Icons.person_outline,
            ),
            _input(
              label: 'Prénom',
              controller: _firstNameCtrl,
              icon: Icons.badge_outlined,
            ),
            const SizedBox(height: 14),
            _input(
              label: 'Nom',
              controller: _lastNameCtrl,
              icon: Icons.badge,
            ),
            const SizedBox(height: 14),
            _input(
              label: 'Téléphone',
              controller: _phoneCtrl,
              icon: Icons.phone_outlined,
              keyboard: TextInputType.phone,
            ),
            const SizedBox(height: 14),

            // Email non modifiable
            TextFormField(
              initialValue: _user?.email ?? '',
              enabled: false,
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.email_outlined),
                filled: true,
                fillColor: const Color(0xFFF5F7FA),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // DOCUMENT
  // ------------------------------------------------------------

  Widget _documentCard({
    required String title,
    required String subtitle,
    required String field,
    required String? storedUrl,
    required XFile? selectedFile,
    required IconData icon,
  }) {
    final hasNew = selectedFile != null;
    final hasStored = storedUrl != null && storedUrl.isNotEmpty;
    final docError = _docErrors[field];
    final hasError = docError != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasError ? Colors.red.shade300 : Colors.grey.shade200,
          width: hasError ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9F1FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: const Color(0xFF194A79),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                hasError
                    ? Icons.cancel
                    : hasNew || hasStored
                        ? Icons.check_circle
                        : Icons.info_outline,
                color: hasError
                    ? Colors.red
                    : hasNew || hasStored
                        ? Colors.green
                        : Colors.orange,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // PREVIEW
          Container(
            height: 175,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: hasNew
                  ? FutureBuilder<Uint8List>(
                      future: selectedFile.readAsBytes(),
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 42,
                            ),
                          );
                        }

                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        return Image.memory(
                          snapshot.data!,
                          fit: BoxFit.contain,
                        );
                      },
                    )
                  : hasStored
                      ? Image.network(
                          _imageUrl(storedUrl),
                          fit: BoxFit.contain,
                          headers: {
                            'Authorization': 'Bearer ${widget.token}',
                          },
                          errorBuilder: (_, __, ___) => const Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              size: 42,
                            ),
                          ),
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;

                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          },
                        )
                      : const Center(
                          child: Icon(
                            Icons.cloud_upload_outlined,
                            size: 42,
                            color: Colors.grey,
                          ),
                        ),
            ),
          ),

          // ERREUR DE VÉRIFICATION DU SERVEUR
          if (hasError)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 18,
                    color: Colors.red.shade700,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      docError,
                      style: TextStyle(
                        color: Colors.red.shade700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: Text(
                  hasError
                      ? 'Document refusé : remplacez la photo'
                      : hasNew
                          ? 'Nouveau fichier sélectionné'
                          : hasStored
                              ? 'Document enregistré'
                              : 'Document manquant',
                  style: TextStyle(
                    fontSize: 12,
                    color: hasError
                        ? Colors.red.shade700
                        : hasNew || hasStored
                            ? Colors.green.shade700
                            : Colors.orange.shade700,
                  ),
                ),
              ),
              if (_editing)
                OutlinedButton.icon(
                  onPressed: _saving
                      ? null
                      : () => _pickImage(field),
                  icon: const Icon(
                    Icons.upload_file,
                    size: 18,
                  ),
                  label: Text(
                    hasStored || hasNew
                        ? 'Remplacer'
                        : 'Ajouter',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // DOCUMENTS
  // ------------------------------------------------------------

  Widget _buildDocuments() {
    final user = _user!;

    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionTitle(
              'Mes documents',
              'Photos nettes de vos vrais documents, sans reflet',
              Icons.folder_outlined,
            ),

            _documentCard(
              title: 'Photo de profil',
              subtitle: 'Votre photo personnelle',
              field: 'photo',
              storedUrl: user.photo,
              selectedFile: _photo,
              icon: Icons.account_circle_outlined,
            ),

            _documentCard(
              title: 'CIN - Recto',
              subtitle: 'Face avec votre nom et votre numéro',
              field: 'cin_front',
              storedUrl: user.cinFront,
              selectedFile: _cinFront,
              icon: Icons.credit_card,
            ),

            _documentCard(
              title: 'CIN - Verso',
              subtitle: 'Face arrière de votre carte',
              field: 'cin_back',
              storedUrl: user.cinBack,
              selectedFile: _cinBack,
              icon: Icons.credit_card_outlined,
            ),

            _documentCard(
              title: 'Permis de conduire',
              subtitle: 'Face avec votre nom',
              field: 'permis_image',
              storedUrl: user.permisImage,
              selectedFile: _permis,
              icon: Icons.directions_car_outlined,
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // BOUTONS
  // ------------------------------------------------------------

  Widget _buildActionButtons() {
    if (!_editing) {
      return SizedBox(
        height: 52,
        child: ElevatedButton.icon(
          onPressed: () {
            setState(() {
              _editing = true;
              _success = null;
              _error = null;
              _docErrors = {};
            });
          },
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Modifier mon profil'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF173E68),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _saving ? null : _saveProfile,
            icon: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(
              _saving
                  ? (_hasNewIdentityDoc
                      ? 'Vérification des documents...'
                      : 'Enregistrement...')
                  : 'Enregistrer les modifications',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF173E68),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _saving ? null : _cancelEditing,
          child: const Text('Annuler'),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // ERREUR DE CHARGEMENT
  // ------------------------------------------------------------

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off,
              size: 48,
              color: Colors.grey,
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Impossible de charger le profil.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loadProfile,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // INTERFACE
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_user == null) {
      return _buildLoadError();
    }

    return RefreshIndicator(
      onRefresh: _loadProfile,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth =
              constraints.maxWidth > 900 ? 900.0 : 650.0;

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null)
                        _buildBanner(
                          message: _error!,
                          success: false,
                        ),

                      if (_success != null)
                        _buildBanner(
                          message: _success!,
                          success: true,
                        ),

                      _buildHeader(),

                      const SizedBox(height: 20),

                      _buildPersonalInfo(),

                      const SizedBox(height: 16),

                      _buildDocuments(),

                      const SizedBox(height: 20),

                      _buildActionButtons(),

                      const SizedBox(height: 30),
                    ],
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
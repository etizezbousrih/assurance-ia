from pathlib import Path

CODE = r"""import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_ui.dart';

const String kApiBaseUrl = 'http://127.0.0.1:8000';

const Map<String, String> kDamageClassLabels = {
  'car-part-crack': 'Carrosserie / Pare-choc (fissure)',
  'lamp-crack': 'Phare / Feu fissuré',
  'glass-crack': 'Vitrage / Pare-brise fissuré',
  'paint-chips': 'Éclats de peinture',
  'scratches': 'Rayures',
  'moderate-deformation': 'Déformation modérée',
};

String friendlyDamageLabel(String rawClass) {
  final key = rawClass.trim().toLowerCase();
  return kDamageClassLabels[key] ?? rawClass;
}

Widget afterLogin(
  BuildContext context,
  String token,
  Map<String, dynamic> user,
) =>
    AssureMainShell(token: token, user: user);

void main() {
  runApp(const AssuranceIaApp());
}

class AssuranceIaApp extends StatelessWidget {
  const AssuranceIaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Assurance Auto IA',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F2D52),
        useMaterial3: true,
      ),
      home: LoginPage(baseUrl: kApiBaseUrl, onLoggedIn: afterLogin),
    );
  }
}

class AssureMainShell extends StatefulWidget {
  final String token;
  final Map<String, dynamic> user;

  const AssureMainShell({
    super.key,
    required this.token,
    required this.user,
  });

  @override
  State<AssureMainShell> createState() => _AssureMainShellState();
}

class _AssureMainShellState extends State<AssureMainShell> {
  int _tabIndex = 1;
  final ImagePicker _picker = ImagePicker();

  final _claimIdCtrl = TextEditingController(text: '3');
  Map<String, dynamic>? _activeClaim;
  bool _loadingClaim = false;

  final _locationCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _tiersNameCtrl = TextEditingController();
  final _tiersPlateCtrl = TextEditingController();
  final _tiersInsuranceCtrl = TextEditingController();
  final _signatureCtrl = TextEditingController();

  final Map<String, XFile?> _guidedPhotos = {
    'Avant': null,
    'Arrière': null,
    'Côté gauche': null,
    'Côté droit': null,
    'Zoom dégâts': null,
  };

  bool _analyzingAi = false;
  Map<String, dynamic>? _aiResult;
  Uint8List? _lastAnalyzedBytes;
  Size? _lastImagePixelSize;

  List<dynamic> _vehicles = [];
  List<dynamic> _contracts = [];
  bool _loadingFleet = false;

  late final _firstNameCtrl =
      TextEditingController(text: (widget.user['first_name'] ?? '').toString());
  late final _lastNameCtrl =
      TextEditingController(text: (widget.user['last_name'] ?? '').toString());
  late final _phoneCtrl =
      TextEditingController(text: (widget.user['phone'] ?? '').toString());
  late final _licenseCtrl = TextEditingController(
      text: (widget.user['license_number'] ?? '').toString());

  String? _bannerError;
  String? _bannerSuccess;

  Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
        if (widget.token.isNotEmpty) 'Authorization': 'Bearer ${widget.token}',
      };

  @override
  void initState() {
    super.initState();
    _loadClaim();
  }

  @override
  void dispose() {
    for (final c in [
      _claimIdCtrl,
      _locationCtrl,
      _descriptionCtrl,
      _brandCtrl,
      _modelCtrl,
      _tiersNameCtrl,
      _tiersPlateCtrl,
      _tiersInsuranceCtrl,
      _signatureCtrl,
      _firstNameCtrl,
      _lastNameCtrl,
      _phoneCtrl,
      _licenseCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  dynamic _safeJson(String raw) {
    final text = utf8.decode(raw.codeUnits, allowMalformed: true).trim();
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } catch (_) {
      return {'_non_json': text};
    }
  }

  double? _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  Future<Size?> _decodeImageSize(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width.toDouble();
      final h = frame.image.height.toDouble();
      frame.image.dispose();
      codec.dispose();
      if (w > 0 && h > 0) return Size(w, h);
    } catch (_) {}
    return null;
  }

  Future<void> _loadClaim([String? overrideId]) async {
    final id = (overrideId ?? _claimIdCtrl.text).trim();
    if (id.isEmpty) return;

    setState(() {
      _loadingClaim = true;
      _bannerError = null;
    });

    try {
      final res = await http.get(
        Uri.parse('$kApiBaseUrl/api/claims/$id/'),
        headers: _jsonHeaders,
      );
      final data = _safeJson(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          data is Map<String, dynamic> &&
          data['_non_json'] == null) {
        setState(() {
          _activeClaim = data;
          _claimIdCtrl.text = id;
          final loc = (data['location'] ?? data['address'] ?? '').toString();
          if (loc.isNotEmpty) _locationCtrl.text = loc;
          final desc =
              (data['description'] ?? data['circumstances'] ?? '').toString();
          if (desc.isNotEmpty) _descriptionCtrl.text = desc;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingClaim = false);
    }
  }

  Future<void> _loadVehiclesAndContracts() async {
    setState(() => _loadingFleet = true);
    try {
      final vRes = await http.get(
        Uri.parse('$kApiBaseUrl/api/vehicles/'),
        headers: _jsonHeaders,
      );
      final cRes = await http.get(
        Uri.parse('$kApiBaseUrl/api/contracts/'),
        headers: _jsonHeaders,
      );
      final vData = _safeJson(vRes.body);
      final cData = _safeJson(cRes.body);
      if (mounted) {
        setState(() {
          if (vData is List) _vehicles = vData;
          if (cData is List) _contracts = cData;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingFleet = false);
    }
  }

  Future<void> _pickAnglePhoto(String angle) async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file != null && mounted) {
      final bytes = await file.readAsBytes();
      final size = await _decodeImageSize(bytes);
      if (!mounted) return;
      setState(() {
        _guidedPhotos[angle] = file;
        _lastAnalyzedBytes = Uint8List.fromList(bytes);
        _lastImagePixelSize = size;
        _bannerError = null;
      });
    }
  }

  MediaType _resolveImageMediaType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return MediaType('image', 'jpeg');
    }
    if (lower.endsWith('.webp')) {
      return MediaType('image', 'webp');
    }
    return MediaType('image', 'png');
  }

  Future> testAiEstimate(
    XFile imageFile, {
    String brand = '',
    String model = '',
    Uint8List? preloadedBytes,
  }) async {
    final uri = Uri.parse('$kApiBaseUrl/api/pricing/ai-estimate/');
    final request = http.MultipartRequest('POST', uri);

    if (widget.token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer ${widget.token}';
    }

    final cleanBrand = brand.trim();
    final cleanModel = model.trim();
    if (cleanBrand.isNotEmpty) {
      request.fields['brand'] = cleanBrand;
    }
    if (cleanModel.isNotEmpty) {
      request.fields['model'] = cleanModel;
    }

    final bytes = preloadedBytes ?? await imageFile.readAsBytes();
    final rawName = imageFile.name.trim();
    final mediaType = _resolveImageMediaType(rawName);
    final safeFilename =
        rawName.isNotEmpty ? rawName : 'accident.${mediaType.subtype}';

    request.files.add(
      http.MultipartFile.fromBytes(
        'photos',
        bytes,
        filename: safeFilename,
        contentType: mediaType,
      ),
    );

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erreur IA (${response.statusCode}) : $bodyText');
    }

    final decoded = jsonDecode(bodyText);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Réponse IA invalide.');
    }
    debugPrint('AI_JSON: ${jsonEncode(decoded)}');
    return decoded;
  }

  Future<void> _submitAndRunAi() async {
    final selectedEntry = _guidedPhotos.entries.firstWhere(
      (e) => e.value != null,
      orElse: () => const MapEntry('', null),
    );

    if (selectedEntry.value == null) {
      setState(() {
        _bannerError =
            'Ajoutez au moins une photo (ex. Avant ou Zoom dégâts) avant de lancer l\'analyse IA.';
      });
      return;
    }

    setState(() {
      _analyzingAi = true;
      _bannerError = null;
      _bannerSuccess = null;
    });

    try {
      final bytes = await selectedEntry.value!.readAsBytes();
      final decodedSize = await _decodeImageSize(bytes);

      final result = await testAiEstimate(
        selectedEntry.value!,
        brand: _brandCtrl.text,
        model: _modelCtrl.text,
        preloadedBytes: bytes,
      );

      Size? backendSize;
      if (result['photos'] is List && (result['photos'] as List).isNotEmpty) {
        final firstPhoto = (result['photos'] as List).first;
        if (firstPhoto is Map) {
          final w = _toDouble(firstPhoto['image_width']);
          final h = _toDouble(firstPhoto['image_height']);
          if (w != null && h != null && w > 0 && h > 0) {
            backendSize = Size(w, h);
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _lastAnalyzedBytes = Uint8List.fromList(bytes);
        _lastImagePixelSize = backendSize ?? decodedSize;
        _aiResult = result;
        _bannerSuccess =
            'Analyse IA terminée (${result['total_damages'] ?? 0} dégât(s) détecté(s)).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _analyzingAi = false);
    }
  }

  List<dynamic> _extractDetectionsList(Map<String, dynamic> result) {
    if (result['photos'] is List && (result['photos'] as List).isNotEmpty) {
      final firstPhoto = (result['photos'] as List).first;
      if (firstPhoto is Map && firstPhoto['damages'] is List) {
        return List<dynamic>.from(firstPhoto['damages'] as List);
      }
    }

    final estimation = result['estimation'] is Map
        ? Map<String, dynamic>.from(result['estimation'] as Map)
        : <String, dynamic>{};

    for (final candidate in [
      estimation['items'],
      result['detections'],
      result['damages'],
      result['boxes'],
      result['items'],
    ]) {
      if (candidate is List && candidate.isNotEmpty) {
        return List<dynamic>.from(candidate);
      }
    }
    return const [];
  }

  Widget _buildAnnotatedDamageImage(List<dynamic> items) {
    if (_lastAnalyzedBytes == null) {
      return const SizedBox.shrink();
    }

    final aspect = (_lastImagePixelSize != null &&
            _lastImagePixelSize!.width > 0 &&
            _lastImagePixelSize!.height > 0)
        ? _lastImagePixelSize!.width / _lastImagePixelSize!.height
        : 16 / 10;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        const Text(
          'Zones endommagées détectées :',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            color: Colors.black12,
            child: AspectRatio(
              aspectRatio: aspect.clamp(0.6, 2.2),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    _lastAnalyzedBytes!,
                    fit: BoxFit.fill,
                  ),
                  CustomPaint(
                    painter: _DamageBoxesPainter(
                      detections: items,
                      imagePixelSize: _lastImagePixelSize,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAiResultCard() {
    if (_aiResult == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Aucun résultat IA disponible pour le moment.'),
        ),
      );
    }

    final estimation = _aiResult!['estimation'] is Map
        ? Map<String, dynamic>.from(_aiResult!['estimation'] as Map)
        : <String, dynamic>{};
    final items = _extractDetectionsList(_aiResult!);

    final vehicleLabel = [
      _brandCtrl.text.trim(),
      _modelCtrl.text.trim(),
    ].where((s) => s.isNotEmpty).join(' ');

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Résultat de l\'analyse IA',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            if (vehicleLabel.isNotEmpty) Text('Véhicule : $vehicleLabel'),
            Text('Photos analysées : ${_aiResult!['photos_count'] ?? 1}'),
            Text('Dommages détectés : ${_aiResult!['total_damages'] ?? 0}'),
            _buildAnnotatedDamageImage(items),
            if (estimation.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                'Estimation : ${estimation['estimated_min'] ?? '-'} - ${estimation['estimated_max'] ?? '-'} (Moyenne : ${estimation['estimated_average'] ?? '-'})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (estimation['note'] != null) ...[
                const SizedBox(height: 4),
                Text(
                  estimation['note'].toString(),
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ],
            ],
            if (items.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Détail par dommage :',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              ...items.map((raw) {
                final item = raw is Map ? Map<String, dynamic>.from(raw) : {};
                final est = item['estimation'] is Map
                    ? Map<String, dynamic>.from(item['estimation'] as Map)
                    : <String, dynamic>{};
                final found = est['found'] == true;
                final rawClass =
                    (item['class'] ?? item['label'] ?? 'Dégât').toString();
                final displayTitle = friendlyDamageLabel(rawClass);
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    est.isEmpty
                        ? Icons.report_problem_outlined
                        : (found
                            ? Icons.check_circle
                            : Icons.warning_amber_rounded),
                    color: est.isEmpty
                        ? Colors.red
                        : (found ? Colors.green : Colors.red),
                  ),
                  title: Text(
                    '$displayTitle ($rawClass) • confiance : ${item['confidence'] ?? '-'}',
                  ),
                  subtitle: Text(
                    est.isEmpty
                        ? 'Surface : ${item['area_px'] ?? '-'} px'
                        : (found
                            ? '${est['matched_model'] ?? ''} • ${est['part'] ?? ''} : ${est['min']} - ${est['max']}'
                            : (est['reason'] ?? 'Hors barème').toString()),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSinistreAiTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Déclaration du sinistre & analyse IA',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Lieu / Adresse de l\'accident',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _brandCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Marque (optionnel)',
                          hintText: 'Ex. Renault, VW, Toyota...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Modèle (optionnel)',
                          hintText: 'Ex. Clio, Golf, Yaris...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _descriptionCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Circonstances / Description',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Photos de l\'accident',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _guidedPhotos.entries.map((entry) {
                    final picked = entry.value;
                    return OutlinedButton.icon(
                      onPressed: () => _pickAnglePhoto(entry.key),
                      icon: Icon(
                        picked == null
                            ? Icons.add_a_photo_outlined
                            : Icons.check_circle_outline,
                      ),
                      label: Text(
                        picked == null
                            ? entry.key
                            : '${entry.key} (${picked.name})',
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _analyzingAi ? null : _submitAndRunAi,
                  icon: _analyzingAi
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(
                    _analyzingAi
                        ? 'Analyse IA en cours...'
                        : 'Envoyer & analyser par IA',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _buildAiResultCard(),
      ],
    );
  }

  Widget _buildSecondaryTab(String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center),
            if (_activeClaim != null) ...[
              const SizedBox(height: 16),
              Text('Dossier chargé : #${_activeClaim!['id']}'),
            ],
            if (_loadingClaim || _loadingFleet) ...[
              const SizedBox(height: 16),
              const CircularProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildSecondaryTab('Suivi dossier', 'Dossier #${_claimIdCtrl.text}'),
      _buildSinistreAiTab(),
      _buildSecondaryTab(
        'Véhicules & Contrats',
        'Véhicules : ${_vehicles.length} • Contrats : ${_contracts.length}',
      ),
      _buildSecondaryTab(
        'Profil vérifié',
        '${_firstNameCtrl.text} ${_lastNameCtrl.text}'.trim().isEmpty
            ? (widget.user['email'] ?? 'Assuré').toString()
            : '${_firstNameCtrl.text} ${_lastNameCtrl.text}'.trim(),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Assurance IA — Espace Assuré'),
        actions: [
          IconButton(
            tooltip: 'Déconnexion',
            icon: const Icon(Icons.logout),
            onPressed: () {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (_) =>
                      LoginPage(baseUrl: kApiBaseUrl, onLoggedIn: afterLogin),
                ),
                (_) => false,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_bannerError != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(12),
              child: Text(
                _bannerError!,
                style: TextStyle(color: Colors.red.shade900),
              ),
            ),
          if (_bannerSuccess != null)
            Container(
              width: double.infinity,
              color: Colors.green.shade50,
              padding: const EdgeInsets.all(12),
              child: Text(
                _bannerSuccess!,
                style: TextStyle(color: Colors.green.shade900),
              ),
            ),
          Expanded(child: pages[_tabIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          setState(() => _tabIndex = idx);
          if (idx == 2 && _vehicles.isEmpty && _contracts.isEmpty) {
            _loadVehiclesAndContracts();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.folder_open),
            label: 'Dossier',
          ),
          NavigationDestination(
            icon: Icon(Icons.car_crash),
            label: 'Sinistre & IA',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car),
            label: 'Véhicules',
          ),
          NavigationDestination(
            icon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

class _DamageBoxesPainter extends CustomPainter {
  final List<dynamic> detections;
  final Size? imagePixelSize;

  _DamageBoxesPainter({
    required this.detections,
    this.imagePixelSize,
  });

  double? _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = Colors.red.withOpacity(0.14)
      ..style = PaintingStyle.fill;

    final tagBgPaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.fill;

    final imgW = (imagePixelSize != null && imagePixelSize!.width > 0)
        ? imagePixelSize!.width
        : 1366.0;
    final imgH = (imagePixelSize != null && imagePixelSize!.height > 0)
        ? imagePixelSize!.height
        : 768.0;

    for (final raw in detections) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);

      final polyRaw = map['polygon'];
      if (polyRaw is List && polyRaw.length >= 3) {
        final points = <Offset>[];
        double? minX, minY, maxX, maxY;

        for (final pt in polyRaw) {
          if (pt is List && pt.length >= 2) {
            final px = _toDouble(pt[0]);
            final py = _toDouble(pt[1]);
            if (px == null || py == null) continue;

            final isNorm = px <= 1.0 && py <= 1.0 && imgW > 1.0 && imgH > 1.0;
            final sx = isNorm ? (px * size.width) : (px / imgW) * size.width;
            final sy = isNorm ? (py * size.height) : (py / imgH) * size.height;

            points.add(Offset(sx, sy));
            minX = minX == null ? sx : (sx < minX ? sx : minX);
            minY = minY == null ? sy : (sy < minY ? sy : minY);
            maxX = maxX == null ? sx : (sx > maxX ? sx : maxX);
            maxY = maxY == null ? sy : (sy > maxY ? sy : maxY);
          }
        }

        if (points.length >= 3) {
          final path = Path()..moveTo(points.first.dx, points.first.dy);
          for (var i = 1; i < points.length; i++) {
            path.lineTo(points[i].dx, points[i].dy);
          }
          path.close();

          canvas.drawPath(path, fillPaint);
          canvas.drawPath(path, strokePaint);

          final labelText =
              (map['class'] ?? map['label'] ?? 'Dégât').toString();
          final tp = TextPainter(
            text: TextSpan(
              text: ' $labelText ',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: ui.TextDirection.ltr,
          )..layout();

          final left = (minX ?? 0.0)
              .clamp(0.0, (size.width - tp.width).clamp(0.0, size.width));
          final top = ((minY ?? 0.0) - tp.height)
              .clamp(0.0, (size.height - tp.height).clamp(0.0, size.height));
          final tagRect = Rect.fromLTWH(left, top, tp.width, tp.height);
          canvas.drawRect(tagRect, tagBgPaint);
          tp.paint(canvas, tagRect.topLeft);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DamageBoxesPainter oldDelegate) => true;
}
"""

Path("lib/main.dart").write_text(CODE.lstrip(), encoding="utf-8")
print("lib/main.dart mis a jour.")
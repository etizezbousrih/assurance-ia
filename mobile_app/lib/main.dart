import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_ui.dart';
import 'contracts/contracts_screen.dart';
import 'screens/assistant_screen.dart';
import 'screens/claims_history_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/profile_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/app_widgets.dart';
import 'widgets/camera_capture_screen.dart';

import 'screens/splash_screen.dart';

// Adresse du serveur Django, choisie automatiquement :
//  - Chrome sur le PC            : http://127.0.0.1:8000
//  - Chrome sur un téléphone     : même adresse que la page web, port 8000
//  - Émulateur Android           : http://10.0.2.2:8000
//  - Téléphone réel (appli)      : flutter run --dart-define=API_URL=http://IP_DU_PC:8000
const String _apiFromEnv = String.fromEnvironment('API_URL');


String _resolveApiBaseUrl() {
  if (_apiFromEnv.isNotEmpty) return _apiFromEnv;
  if (kIsWeb) {
    final host = Uri.base.host;
    return 'http://${host.isEmpty ? '127.0.0.1' : host}:8000';
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}

final String kApiBaseUrl = _resolveApiBaseUrl();

enum InsuranceCompany {
  star('STAR', 'STAR Assurances'),
  comar('COMAR', 'COMAR Assurances'),
  gat('GAT', 'GAT Assurances'),
  ami('AMI', 'AMI Assurances'),
  maghrebia('MAGHREBIA', 'Assurances Maghrebia'),
  lloyd('LLOYD', 'Lloyd Tunisien'),
  carte('CARTE', 'CARTE Assurances'),
  zitounaTakaful('ZITOUNA_TAKAFUL', 'Zitouna Takaful'),
  astree('ASTREE', 'Astrée Assurances'),
  biat('BIAT', 'Assurances BIAT'),
  autre('AUTRE', 'Autre');

  final String code;
  final String label;
  const InsuranceCompany(this.code, this.label);
}

const Map<String, String> kDamageClassLabels = {
  'scratches': 'Rayures',
  'paint-chips': 'Éclats de peinture',
  'minor-deformation': 'Déformation légère',
  'moderate-deformation': 'Déformation modérée',
  'severe-deformation': 'Déformation sévère',
  'detachment': 'Détachement',
  'car-part-crack': 'Fissure de carrosserie',
  'glass-crack': 'Fissure de vitrage',
  'lamp-crack': 'Phare / feu fissuré',
  'side-mirror-crack': 'Rétroviseur fissuré',
  'flat-tire': 'Pneu endommagé',
};

const Map<String, String> kPossibleDamageParts = {
  'scratches': 'Carrosserie, portière ou pare-chocs',
  'paint-chips': 'Carrosserie ou pare-chocs',
  'minor-deformation': 'Carrosserie, aile ou pare-chocs',
  'moderate-deformation': 'Pare-chocs, capot, aile ou portière',
  'severe-deformation': 'Capot, pare-chocs, aile ou portière',
  'detachment': 'Pare-chocs ou rétroviseur',
  'car-part-crack': 'Pare-chocs, capot ou aile',
  'glass-crack': 'Pare-brise ou vitre',
  'lamp-crack': 'Phare ou feu arrière',
  'side-mirror-crack': 'Rétroviseur',
  'flat-tire': 'Pneu ou roue',
};

String friendlyDamageLabel(String rawClass) {
  final key = rawClass.trim().toLowerCase();
  return kDamageClassLabels[key] ?? rawClass;
}

String friendlyPartLabel(String rawClass) {
  final key = rawClass.trim().toLowerCase();
  return kPossibleDamageParts[key] ?? 'Pièce à identifier';
}

/// Correspondance entre une classe détectée par l'IA et les valeurs que le
/// backend (modèle Damage) et la page de l'expert comprennent.
class _DamageMapping {
  final String type; // rayure, bosse, fissure, vitre, phare, pneu
  final String severity; // legere, moyenne, grave
  final String part; // pièce proposée si le barème n'est pas disponible
  final String keyword; // mot-clé pour retrouver la pièce dans le barème

  const _DamageMapping(this.type, this.severity, this.part, this.keyword);
}

const Map<String, _DamageMapping> _kDamageMappings = {
  'scratches': _DamageMapping('rayure', 'legere', 'Pare-chocs avant', 'pare-chocs'),
  'paint-chips': _DamageMapping('rayure', 'legere', 'Pare-chocs avant', 'pare-chocs'),
  'minor-deformation': _DamageMapping('bosse', 'legere', 'Pare-chocs avant', 'pare-chocs'),
  'moderate-deformation': _DamageMapping('bosse', 'moyenne', 'Pare-chocs avant', 'pare-chocs'),
  'severe-deformation': _DamageMapping('bosse', 'grave', 'Capot', 'capot'),
  'detachment': _DamageMapping('bosse', 'grave', 'Pare-chocs avant', 'pare-chocs'),
  'car-part-crack': _DamageMapping('fissure', 'moyenne', 'Pare-chocs avant', 'pare-chocs'),
  'glass-crack': _DamageMapping('vitre', 'moyenne', 'Pare-brise', 'pare-brise'),
  'lamp-crack': _DamageMapping('phare', 'moyenne', 'Phare avant', 'phare'),
  'side-mirror-crack': _DamageMapping('fissure', 'moyenne', 'Rétroviseur', 'retroviseur'),
  'flat-tire': _DamageMapping('pneu', 'moyenne', 'Pneu avant', 'pneu'),
};

/// Une photo du sinistre avec son analyse IA.
class _ClaimPhoto {
  final XFile file;
  final Uint8List bytes;
  final Size size;
  Map<String, dynamic>? result;
  String? error;
  bool analyzing = false;

  _ClaimPhoto({required this.file, required this.bytes, required this.size});

  /// Nom de fichier toujours non vide, avec extension : une photo prise avec
  /// la caméra d'un navigateur peut n'avoir aucun nom, et le serveur
  /// ignorerait alors le fichier.
  String get name {
    final n = file.name.trim();
    if (n.isEmpty) {
      return 'photo_${size.width.toInt()}x${size.height.toInt()}.jpg';
    }
    if (!n.contains('.')) return '$n.jpg';
    return n;
  }

  List<dynamic> get damages {
    final r = result;
    if (r == null) return const <dynamic>[];
    final photos = r['photos'];
    if (photos is List && photos.isNotEmpty && photos.first is Map) {
      final first = Map<String, dynamic>.from(photos.first as Map);
      if (first['damages'] is List) {
        return List<dynamic>.from(first['damages'] as List);
      }
    }
    if (r['damages'] is List) return List<dynamic>.from(r['damages'] as List);
    return const <dynamic>[];
  }
}

/// Prochain rendez-vous d'expertise à afficher sur l'accueil.
class _NextAppointment {
  final DateTime when;
  final String location;
  final String key; // identifie ce rendez-vous (pour pouvoir masquer l'alerte)

  const _NextAppointment({
    required this.when,
    required this.location,
    required this.key,
  });
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Liste déroulante qui reprend le style des champs de saisie.
class _DropdownField<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const _DropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      isEmpty: value == null,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

extension _StringFallback on String {
  String ifEmpty(String Function() fallback) =>
      trim().isEmpty ? fallback() : this;
}

Widget afterLogin(
  BuildContext context,
  String token,
  Map<String, dynamic> user,
) {
  return AssureMainShell(token: token, user: user);
}

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      runApp(const AssuranceIaApp());
    },
    (error, stack) {
      debugPrint('RUNTIME_ERROR: $error');
      debugPrint('$stack');
    },
  );
}

class AssuranceIaApp extends StatelessWidget {
  const AssuranceIaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Assurance Auto IA',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: SplashScreen(
        next: LoginPage(baseUrl: kApiBaseUrl, onLoggedIn: afterLogin),
      ),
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

class _AssureMainShellState extends State<AssureMainShell>
    with SingleTickerProviderStateMixin {
  // 0 Accueil, 1 Véhicules, 2 Sinistres, 3 Contrats, 4 Profil
  int _tabIndex = 0;

  final ImagePicker _picker = ImagePicker();

  // Sous-onglets de « Sinistres » : 0 Déclarer, 1 Mon historique
  late final TabController _claimsTabs = TabController(length: 2, vsync: this);
  // Incrémenté pour demander le rechargement de l'historique
  final ValueNotifier<int> _historyReload = ValueNotifier<int>(0);

  // Dernier sinistre (liste) et son détail complet (avec les rendez-vous)
  Map<String, dynamic>? _activeClaim;
  Map<String, dynamic>? _claimDetail;
  List<Map<String, dynamic>> _claimsList = [];
  bool _sendingToExpert = false;

  // Alerte « rendez-vous » de l'accueil : masquable, et retirée dès que la
  // date est passée (l'horloge est vérifiée toutes les 30 secondes).
  String? _dismissedAppointmentKey;
  final ValueNotifier<DateTime> _clock = ValueNotifier<DateTime>(DateTime.now());
  Timer? _clockTimer;

  // Nombre de notifications non lues (pastille de la cloche)
  int _unreadNotifications = 0;

  final _locationCtrl = TextEditingController();
  final _gpsCtrl = TextEditingController();
  final _shockTypeCtrl = TextEditingController();
  final _involvedVehiclesCtrl = TextEditingController(text: '1');
  final _accidentDateCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  final _tiersNameCtrl = TextEditingController();
  final _tiersPlateCtrl = TextEditingController();
  final _tiersInsuranceCtrl = TextEditingController();
  final _signatureCtrl = TextEditingController();

  DateTime? _accidentDateTime;
  int _claimVehicleIndex = 0;

  InsuranceCompany? _selectedInsuranceCompany;
  final _newVehAgencyCtrl = TextEditingController();

  // Photos du sinistre (jointes au dossier) et leur analyse IA
  final List<_ClaimPhoto> _photos = [];
  int _selectedPhoto = 0;
  bool _analyzingAi = false;

  // Noms de pièces du barème de tarification (pour les dommages enregistrés)
  List<String> _tariffParts = [];

  List<dynamic> _vehicles = [];
  List<dynamic> _contracts = [];
  bool _loadingFleet = false;

  final _newVehBrandCtrl = TextEditingController();
  final _newVehModelCtrl = TextEditingController();
  final _newVehPlateCtrl = TextEditingController();
  final _newVehYearCtrl = TextEditingController();
  final _newVehChassisCtrl = TextEditingController();
  bool _addingVehicle = false;
  XFile? _registrationCard;

  late Map<String, dynamic> _profileData =
      Map<String, dynamic>.from(widget.user);

  String? _bannerError;
  String? _bannerSuccess;

  @override
  void initState() {
    super.initState();
    _loadVehiclesAndContracts();
    _loadProfile();
    _loadTariffParts();
    // Charge les sinistres dès le départ : l'accueil (statut du dossier,
    // alerte de rendez-vous) n'attend plus l'ouverture de « Mon historique ».
    _bootstrapClaims();
    _loadUnreadNotifications();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _clock.value = DateTime.now();
      _loadUnreadNotifications();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _clock.dispose();
    _claimsTabs.dispose();
    _historyReload.dispose();
    _locationCtrl.dispose();
    _gpsCtrl.dispose();
    _shockTypeCtrl.dispose();
    _involvedVehiclesCtrl.dispose();
    _accidentDateCtrl.dispose();
    _descriptionCtrl.dispose();
    _brandCtrl.dispose();
    _modelCtrl.dispose();
    _tiersNameCtrl.dispose();
    _tiersPlateCtrl.dispose();
    _tiersInsuranceCtrl.dispose();
    _signatureCtrl.dispose();
    _newVehBrandCtrl.dispose();
    _newVehModelCtrl.dispose();
    _newVehPlateCtrl.dispose();
    _newVehYearCtrl.dispose();
    _newVehChassisCtrl.dispose();
    _newVehAgencyCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------
  // Utilitaires
  // ---------------------------------------------------------------
  String _formatAuthHeader() {
    final token = widget.token.trim();
    if (token.isEmpty) return '';
    return 'Bearer $token';
  }

  Map<String, String> get _jsonHeaders {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final auth = _formatAuthHeader();
    if (auth.isNotEmpty) headers['Authorization'] = auth;
    return headers;
  }

  String _firstNonEmpty(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
    }
    return '';
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  // Accepte une liste DRF directe ou une réponse paginée {count, results}.
  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['results'] is List) {
      return List<dynamic>.from(decoded['results'] as List);
    }
    return [];
  }

  MediaType _resolveImageMediaType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  String _formatDateFr(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    final dateOnly = value.split('T').first.split(' ').first;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateOnly);
    if (match != null) {
      return '${match.group(3)}/${match.group(2)}/${match.group(1)}';
    }
    return dateOnly;
  }

  String _formatDateTimeFr(DateTime d) {
    return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
  }

  String _normalizeText(String s) => s
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ô', 'o')
      .replaceAll('î', 'i')
      .replaceAll('ç', 'c');

  /// Message lisible pour une réponse d'erreur de l'API.
  String _apiErrorText(http.Response response) {
    final text = utf8.decode(response.bodyBytes, allowMalformed: true);
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        if (decoded['detail'] != null) return decoded['detail'].toString();
        return decoded.entries.map((e) {
          final v = e.value is List ? (e.value as List).join(', ') : e.value;
          return '${e.key} : $v';
        }).join('\n');
      }
    } catch (_) {}
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }

  String _formatFormulaLabel(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return '—';
    switch (clean.toLowerCase().replaceAll('_', ' ')) {
      case 'tous risques':
        return 'Tous risques';
      case 'tiers':
        return 'Tiers';
      case 'intermediaire':
      case 'intermédiaire':
        return 'Tiers + vol et incendie';
      default:
        return clean;
    }
  }

  String _formatContractState(Map<String, dynamic> contract) {
    final raw = _firstNonEmpty(
      contract,
      ['status', 'etat', 'state', 'status_label'],
    ).toLowerCase();

    if (raw == 'pending' || raw == 'en attente') return 'En attente';
    if (raw == 'active' || raw == 'actif') return 'Actif';
    if (raw == 'inactive' ||
        raw == 'inactif' ||
        raw == 'expired' ||
        raw == 'expire') {
      return 'Inactif';
    }

    if (contract['is_active'] == true) return 'Actif';
    if (contract['is_active'] == false) return 'Inactif';
    return raw.isEmpty ? 'État non renseigné' : raw;
  }

  String _formatValidityRange(Map<String, dynamic> contract) {
    final start = _formatDateFr(
      _firstNonEmpty(contract, ['start_date', 'date_debut', 'valid_from']),
    );
    final end = _formatDateFr(
      _firstNonEmpty(contract, ['end_date', 'date_fin', 'valid_to']),
    );
    if (start.isEmpty && end.isEmpty) return '—';
    if (start.isEmpty) return end;
    if (end.isEmpty) return start;
    return '$start → $end';
  }

  String _formatInsuranceCompany(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    for (final company in InsuranceCompany.values) {
      if (company.code.toUpperCase() == trimmed.toUpperCase() ||
          company.name.toUpperCase() == trimmed.toUpperCase()) {
        return company.label;
      }
    }
    return trimmed;
  }

  Map<String, dynamic>? _resolveDisplayVehicle() {
    if (_vehicles.isEmpty) return null;
    return _asMap(_vehicles.first);
  }

  Map<String, dynamic>? _resolveDisplayContract() {
    if (_contracts.isEmpty) return null;
    return _asMap(_contracts.first);
  }

  /// Véhicule choisi dans le formulaire de déclaration.
  Map<String, dynamic>? _selectedVehicle() {
    if (_vehicles.isEmpty) return null;
    final i = _claimVehicleIndex < _vehicles.length ? _claimVehicleIndex : 0;
    return _asMap(_vehicles[i]);
  }

  String _vehicleLabel(Map<String, dynamic> vehicle) {
    final name =
        '${_firstNonEmpty(vehicle, ['brand', 'marque'])} ${_firstNonEmpty(vehicle, ['model', 'modele'])}'
            .trim();
    final plate = _firstNonEmpty(
      vehicle,
      ['plate_number', 'plate', 'immatriculation', 'registration'],
    );
    return [name, plate].where((s) => s.isNotEmpty).join(' · ');
  }

  // ---------------------------------------------------------------
  // Chargements API
  // ---------------------------------------------------------------
  Future<void> _loadProfile() async {
    try {
      final response = await http.get(
        Uri.parse('$kApiBaseUrl/api/auth/me/'),
        headers: _jsonHeaders,
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map && mounted) {
          setState(() => _profileData = Map<String, dynamic>.from(decoded));
        }
      } else {
        debugPrint('PROFILE ${response.statusCode}: ${response.body}');
      }
    } catch (error) {
      debugPrint('PROFILE_ERROR: $error');
    }
  }

  /// Liste des pièces du barème (utilisée pour nommer les dommages enregistrés).
  Future<void> _loadTariffParts() async {
    try {
      final response = await http.get(
        Uri.parse('$kApiBaseUrl/api/pricing/parts/'),
        headers: _jsonHeaders,
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final parts = _extractList(decoded)
            .map((e) => e is Map
                ? (e['name'] ?? e['part'] ?? '').toString()
                : e.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList();
        if (mounted) setState(() => _tariffParts = parts);
      }
    } catch (error) {
      debugPrint('PARTS_ERROR: $error');
    }
  }

  Future<void> _loadVehiclesAndContracts() async {
    if (mounted) setState(() => _loadingFleet = true);

    try {
      final vehicleResponse = await http.get(
        Uri.parse('$kApiBaseUrl/api/vehicles/'),
        headers: _jsonHeaders,
      );

      if (vehicleResponse.statusCode >= 200 &&
          vehicleResponse.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(vehicleResponse.bodyBytes));
        if (mounted) {
          setState(() {
            _vehicles = _extractList(decoded);
            _prefillClaimVehicle();
          });
        }
      } else {
        debugPrint(
          'VEHICLES ${vehicleResponse.statusCode}: ${vehicleResponse.body}',
        );
      }

      final contractResponse = await http.get(
        Uri.parse('$kApiBaseUrl/api/contracts/'),
        headers: _jsonHeaders,
      );

      final contractBody =
          utf8.decode(contractResponse.bodyBytes, allowMalformed: true);

      if (contractResponse.statusCode >= 200 &&
          contractResponse.statusCode < 300) {
        final decoded = jsonDecode(contractBody);
        final parsedContracts = _extractList(decoded);
        debugPrint(
          'CONTRACTS ${contractResponse.statusCode} (count=${parsedContracts.length}): $contractBody',
        );
        if (mounted) {
          setState(() => _contracts = parsedContracts);
        }
      } else {
        debugPrint(
          'CONTRACTS ${contractResponse.statusCode}: $contractBody',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError =
            'Erreur de chargement des véhicules/contrats : $error');
      }
    } finally {
      if (mounted) setState(() => _loadingFleet = false);
    }
  }

  /// Charge la liste des sinistres au démarrage (sans attendre l'onglet
  /// « Mon historique »), pour l'accueil et l'alerte de rendez-vous.
  Future<void> _bootstrapClaims() async {
    try {
      final res = await http.get(
        Uri.parse('$kApiBaseUrl/api/claims/'),
        headers: _jsonHeaders,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final list = _extractList(jsonDecode(utf8.decode(res.bodyBytes)))
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _claimsList = list;
        _activeClaim = list.isEmpty ? null : list.first;
      });
      unawaited(_loadActiveClaimDetail());
    } catch (error) {
      debugPrint('CLAIMS_BOOTSTRAP_ERROR: $error');
    }
  }

  // ---------------------------------------------------------------
  // Notifications et assistant
  // ---------------------------------------------------------------
  Future<void> _loadUnreadNotifications() async {
    try {
      final res = await http.get(
        Uri.parse('$kApiBaseUrl/api/assistant/notifications/unread-count/'),
        headers: _jsonHeaders,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is Map && mounted) {
        final count = (body['count'] as num?)?.toInt() ?? 0;
        if (count != _unreadNotifications) {
          setState(() => _unreadNotifications = count);
        }
      }
    } catch (_) {}
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          baseUrl: kApiBaseUrl,
          token: widget.token,
        ),
      ),
    );
    _loadUnreadNotifications();
  }

  void _openAssistant() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AssistantScreen(
          baseUrl: kApiBaseUrl,
          token: widget.token,
        ),
      ),
    );
  }

  Widget _bellButton() => IconButton(
        tooltip: 'Notifications',
        onPressed: _openNotifications,
        icon: Badge(
          isLabelVisible: _unreadNotifications > 0,
          label: Text('$_unreadNotifications'),
          child: const Icon(Icons.notifications_outlined),
        ),
      );

  Widget _assistantButton() => IconButton(
        tooltip: 'Assistant',
        onPressed: _openAssistant,
        icon: const Icon(Icons.smart_toy_outlined),
      );

  // ---------------------------------------------------------------
  // Véhicules
  // ---------------------------------------------------------------
  Future<void> _pickRegistrationCard() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file != null && mounted) {
        setState(() {
          _registrationCard = file;
          _bannerError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
            () => _bannerError = 'Erreur sélection carte grise : $error');
      }
    }
  }

  Future<void> _addVehicle() async {
    final brand = _newVehBrandCtrl.text.trim();
    final model = _newVehModelCtrl.text.trim();
    final plate = _newVehPlateCtrl.text.trim();
    final yearText = _newVehYearCtrl.text.trim();
    final vin = _newVehChassisCtrl.text.trim();
    final agency = _newVehAgencyCtrl.text.trim();
    final year = int.tryParse(yearText);

    if (brand.isEmpty ||
        model.isEmpty ||
        plate.isEmpty ||
        year == null ||
        vin.isEmpty) {
      setState(() {
        _bannerError =
            'Remplissez la marque, le modèle, l’immatriculation, l’année et le VIN.';
      });
      return;
    }

    if (_registrationCard == null) {
      setState(() {
        _bannerError = 'Veuillez sélectionner la carte grise du véhicule.';
      });
      return;
    }

    setState(() {
      _addingVehicle = true;
      _bannerError = null;
      _bannerSuccess = null;
    });

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$kApiBaseUrl/api/vehicles/'),
      );

      final auth = _formatAuthHeader();
      if (auth.isNotEmpty) request.headers['Authorization'] = auth;
      request.headers['Accept'] = 'application/json';

      // Noms correspondant au serializer Django Vehicle.
      request.fields['brand'] = brand;
      request.fields['model'] = model;
      request.fields['plate_number'] = plate;
      request.fields['year'] = year.toString();
      request.fields['vin'] = vin;
      if (_selectedInsuranceCompany != null) {
        request.fields['insurance_company'] = _selectedInsuranceCompany!.code;
      }
      if (agency.isNotEmpty) {
        request.fields['insurance_agency'] = agency;
      }

      final card = _registrationCard!;
      final bytes = await card.readAsBytes();
      final cardName = card.name.trim().isEmpty ? 'carte_grise.jpg' : card.name;
      request.files.add(
        http.MultipartFile.fromBytes(
          'registration_card',
          bytes,
          filename: cardName,
          contentType: _resolveImageMediaType(cardName),
        ),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final responseText =
          utf8.decode(response.bodyBytes, allowMalformed: true);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        _newVehBrandCtrl.clear();
        _newVehModelCtrl.clear();
        _newVehPlateCtrl.clear();
        _newVehYearCtrl.clear();
        _newVehChassisCtrl.clear();
        _newVehAgencyCtrl.clear();

        if (mounted) {
          setState(() {
            _selectedInsuranceCompany = null;
            _registrationCard = null;
            _bannerSuccess = 'Véhicule enregistré avec succès.';
          });
        }
        await _loadVehiclesAndContracts();
      } else {
        if (mounted) {
          setState(() {
            _bannerError =
                'Erreur ajout véhicule (${response.statusCode}) : $responseText';
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError = 'Erreur réseau véhicule : $error');
      }
    } finally {
      if (mounted) setState(() => _addingVehicle = false);
    }
  }

  // ---------------------------------------------------------------
  // Analyse IA
  // ---------------------------------------------------------------
  Future<Map<String, dynamic>> testAiEstimate(
    XFile imageFile, {
    String brand = '',
    String model = '',
    Uint8List? preloadedBytes,
    String? filename,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$kApiBaseUrl/api/pricing/ai-estimate/'),
    );

    final auth = _formatAuthHeader();
    if (auth.isNotEmpty) {
      request.headers['Authorization'] = auth;
    }

    if (brand.trim().isNotEmpty) {
      request.fields['brand'] = brand.trim();
    }

    if (model.trim().isNotEmpty) {
      request.fields['model'] = model.trim();
    }

    final bytes = preloadedBytes ?? await imageFile.readAsBytes();
    final name = (filename != null && filename.trim().isNotEmpty)
        ? filename
        : (imageFile.name.trim().isEmpty ? 'photo.jpg' : imageFile.name);

    request.files.add(
      http.MultipartFile.fromBytes(
        'photos',
        bytes,
        filename: name,
        contentType: _resolveImageMediaType(name),
      ),
    );

    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);

    final body = utf8.decode(
      response.bodyBytes,
      allowMalformed: true,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Erreur IA (${response.statusCode}) : $body');
    }

    final decoded = jsonDecode(body);

    if (decoded is! Map) {
      throw Exception('Réponse IA invalide.');
    }

    return Map<String, dynamic>.from(decoded);
  }

  /// Menu « Ajouter des photos » : appareil photo (webcam du PC ou caméra du
  /// téléphone) ou galerie (plusieurs photos d'un coup).
  Future<void> _addPhotosAndAnalyze() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              subtitle: Text(
                kIsWeb
                    ? 'Ouvre la caméra de cet ordinateur ou de ce téléphone'
                    : 'Ouvre l’appareil photo',
              ),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choisir dans la galerie'),
              subtitle: const Text('Vous pouvez sélectionner plusieurs photos'),
              onTap: () => Navigator.of(ctx).pop('gallery'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (choice == null || !mounted) return;
    if (choice == 'camera') {
      await _takePhotos();
    } else {
      await _pickFromGallery();
    }
  }

  /// Un navigateur n'autorise la caméra intégrée qu'en HTTPS ou sur localhost.
  /// Sur un téléphone qui ouvre l'app par http://IP_DU_PC:5555, on passe donc
  /// directement par l'appareil photo du système.
  bool get _webCameraBlocked {
    if (!kIsWeb) return false;
    final host = Uri.base.host;
    final secure = Uri.base.scheme == 'https' ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '[::1]';
    return !secure;
  }

  /// Écran caméra (plusieurs photos de suite, puis « Terminer »), ou appareil
  /// photo du système quand le navigateur bloque la caméra intégrée.
  Future<void> _takePhotos() async {
    if (_webCameraBlocked) {
      await _takeWithSystemCamera();
      return;
    }
    try {
      final shots = await Navigator.of(context).push<List<XFile>>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const CameraCaptureScreen(),
        ),
      );
      if (shots == null || shots.isEmpty || !mounted) return;
      await _addImages(shots);
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError = 'Erreur appareil photo : $error');
      }
    }
  }

  /// Appareil photo du système : s'ouvre sur un téléphone, même en http.
  /// Sur un PC, le navigateur ouvre un sélecteur de fichiers.
  Future<void> _takeWithSystemCamera() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        maxWidth: 2000,
      );
      if (file == null || !mounted) return;
      await _addImages([file]);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Photo ajoutée.'),
          action: SnackBarAction(
            label: 'Prendre une autre',
            onPressed: _takeWithSystemCamera,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError =
            'Appareil photo indisponible sur cet appareil. '
            'Utilisez « Choisir dans la galerie ». ($error)');
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final images = await _picker.pickMultiImage(
        imageQuality: 90,
        maxWidth: 2000,
      );
      if (images.isEmpty || !mounted) return;
      await _addImages(images);
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError = 'Erreur sélection des photos : $error');
      }
    }
  }

  /// Ajoute des photos au dossier puis les analyse.
  /// Une photo reste jointe au dossier même si l'analyse IA échoue.
  Future<void> _addImages(List<XFile> images) async {
    try {
      final added = <_ClaimPhoto>[];
      for (final image in images) {
        final bytes = await image.readAsBytes();
        final decoded = await decodeImageFromList(bytes);
        final size = Size(decoded.width.toDouble(), decoded.height.toDouble());
        decoded.dispose();
        added.add(_ClaimPhoto(file: image, bytes: bytes, size: size));
      }
      if (!mounted) return;

      setState(() {
        _selectedPhoto = _photos.length;
        _photos.addAll(added);
        _bannerError = null;
        _bannerSuccess = null;
      });

      await _analyzePhotos(added);
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError = 'Erreur lecture des photos : $error');
      }
    }
  }

  Future<void> _analyzePhotos(List<_ClaimPhoto> list) async {
    if (mounted) setState(() => _analyzingAi = true);
    var failures = 0;

    for (final photo in list) {
      if (!mounted) return;
      setState(() {
        photo.analyzing = true;
        photo.error = null;
      });
      try {
        final result = await testAiEstimate(
          photo.file,
          brand: _brandCtrl.text,
          model: _modelCtrl.text,
          preloadedBytes: photo.bytes,
          filename: photo.name,
        );
        if (!mounted) return;
        setState(() {
          photo.result = result;
          photo.analyzing = false;
        });
      } catch (error) {
        failures++;
        debugPrint('AI_ERROR: $error');
        if (!mounted) return;
        setState(() {
          photo.error = 'Analyse IA indisponible pour cette photo. '
              'Elle sera quand même jointe au dossier.';
          photo.analyzing = false;
        });
      }
    }

    if (mounted) {
      setState(() {
        _analyzingAi = false;
        if (failures == 0) {
          _bannerSuccess = 'Analyse IA terminée.';
        } else {
          _bannerError =
              'L’analyse IA a échoué pour $failures photo(s). Vous pouvez réessayer ou envoyer le dossier : l’expert complétera.';
        }
      });
    }
  }

  void _removePhoto(int index) {
    if (index < 0 || index >= _photos.length) return;
    setState(() {
      _photos.removeAt(index);
      if (_selectedPhoto >= _photos.length) {
        _selectedPhoto = _photos.isEmpty ? 0 : _photos.length - 1;
      }
    });
  }

  /// Pièce du barème la plus proche de la classe détectée.
  String _resolvePart(_DamageMapping mapping) {
    final key = _normalizeText(mapping.keyword);
    final matches = _tariffParts
        .where((p) => _normalizeText(p).contains(key))
        .toList();
    if (matches.isEmpty) return mapping.part;
    for (final p in matches) {
      if (_normalizeText(p).contains('avant')) return p;
    }
    return matches.first;
  }

  /// Dommages détectés par l'IA, au format attendu par le backend (modèle Damage).
  List<Map<String, dynamic>> _buildDamagesPayload() {
    final out = <Map<String, dynamic>>[];
    for (final photo in _photos) {
      for (final raw in photo.damages) {
        if (raw is! Map) continue;
        final d = Map<String, dynamic>.from(raw);
        final cls = _firstNonEmpty(d, ['class', 'damage_class']).toLowerCase();
        final mapping = _kDamageMappings[cls];

        final explicitPart = _firstNonEmpty(d, ['part', 'piece']);
        final part = explicitPart.isNotEmpty
            ? explicitPart
            : (mapping != null ? _resolvePart(mapping) : 'Carrosserie');

        var confidence = (d['confidence'] as num?)?.toDouble() ?? 0.0;
        if (confidence > 1) confidence = 1;
        if (confidence < 0) confidence = 0;

        out.add({
          'part': part,
          'damage_type': mapping?.type ?? 'bosse',
          'severity': mapping?.severity ?? 'moyenne',
          'confidence': confidence,
        });
      }
    }
    return out;
  }

  // ---------------------------------------------------------------
  // Sinistre
  // ---------------------------------------------------------------
  // Pré-remplit marque / modèle avec le véhicule choisi.
  void _prefillClaimVehicle() {
    final vehicle = _selectedVehicle();
    if (vehicle == null) return;
    if (_brandCtrl.text.trim().isNotEmpty ||
        _modelCtrl.text.trim().isNotEmpty) {
      return;
    }
    _brandCtrl.text = _firstNonEmpty(vehicle, ['brand', 'marque']);
    _modelCtrl.text = _firstNonEmpty(vehicle, ['model', 'modele']);
  }

  // Vide le formulaire après l'envoi d'une déclaration.
  void _resetClaimForm() {
    _locationCtrl.clear();
    _gpsCtrl.clear();
    _shockTypeCtrl.clear();
    _involvedVehiclesCtrl.text = '1';
    _accidentDateCtrl.clear();
    _accidentDateTime = null;
    _descriptionCtrl.clear();
    _brandCtrl.clear();
    _modelCtrl.clear();
    _tiersNameCtrl.clear();
    _tiersPlateCtrl.clear();
    _tiersInsuranceCtrl.clear();
    _signatureCtrl.clear();
    _photos.clear();
    _selectedPhoto = 0;
    _prefillClaimVehicle();
  }

  Future<void> _pickAccidentDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _accidentDateTime ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_accidentDateTime ?? now),
    );
    if (time == null || !mounted) return;

    var picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isAfter(now)) picked = now;
    setState(() {
      _accidentDateTime = picked;
      _accidentDateCtrl.text = _formatDateTimeFr(picked);
    });
  }

  Future<void> _sendToExpert() async {
    if (_vehicles.isEmpty) {
      setState(() => _bannerError =
          'Ajoutez d’abord votre véhicule dans l’onglet « Véhicules ».');
      return;
    }
    if (_descriptionCtrl.text.trim().isEmpty) {
      setState(() =>
          _bannerError = 'Veuillez décrire les circonstances de l’accident.');
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _bannerError =
          'Ajoutez au moins une photo des dégâts : l’expert en a besoin pour étudier le dossier.');
      return;
    }
    if (_analyzingAi) {
      setState(() => _bannerError = 'Patientez : l’analyse IA est en cours.');
      return;
    }

    setState(() {
      _sendingToExpert = true;
      _bannerError = null;
      _bannerSuccess = null;
    });

    try {
      // « 36.80, 10.18 » -> latitude / longitude
      double? lat;
      double? lng;
      final gpsParts = _gpsCtrl.text.split(',');
      if (gpsParts.length == 2) {
        lat = double.tryParse(gpsParts[0].trim());
        lng = double.tryParse(gpsParts[1].trim());
      }
      final vehicleId = _selectedVehicle()?['id'];

      var description = _descriptionCtrl.text.trim();
      final signature = _signatureCtrl.text.trim();
      if (signature.isNotEmpty) {
        description = '$description\n\nSignature : $signature';
      }

      // Envoi en multipart : champs du sinistre + photos + dommages détectés.
      // Le backend enregistre ClaimPhoto (champ « photos ») et Damage (champ « damages »).
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$kApiBaseUrl/api/claims/'),
      );
      final auth = _formatAuthHeader();
      if (auth.isNotEmpty) request.headers['Authorization'] = auth;
      request.headers['Accept'] = 'application/json';

      void putField(String key, String value) {
        if (value.trim().isNotEmpty) request.fields[key] = value.trim();
      }

      if (vehicleId != null) {
        request.fields['vehicle_id'] = vehicleId.toString();
      }
      request.fields['accident_date'] =
          (_accidentDateTime ?? DateTime.now()).toIso8601String();
      putField('collision_type', _shockTypeCtrl.text);
      request.fields['vehicles_involved'] =
          (int.tryParse(_involvedVehiclesCtrl.text.trim()) ?? 1).toString();
      putField('address', _locationCtrl.text);
      if (lat != null && lng != null) {
        request.fields['latitude'] = lat.toString();
        request.fields['longitude'] = lng.toString();
      }
      request.fields['description'] = description;
      putField('third_party_name', _tiersNameCtrl.text);
      putField('third_party_plate', _tiersPlateCtrl.text);
      putField('third_party_insurer', _tiersInsuranceCtrl.text);

      request.fields['damages'] = jsonEncode(_buildDamagesPayload());
      request.fields['angles'] = jsonEncode(
        [for (var i = 0; i < _photos.length; i++) 'photo ${i + 1}'],
      );

      for (final photo in _photos) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'photos',
            photo.bytes,
            filename: photo.name,
            contentType: _resolveImageMediaType(photo.name),
          ),
        );
      }

      final streamed =
          await request.send().timeout(const Duration(seconds: 120));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        Map<String, dynamic>? createdClaim;
        try {
          final decoded = jsonDecode(utf8.decode(response.bodyBytes));
          if (decoded is Map) createdClaim = Map<String, dynamic>.from(decoded);
        } catch (_) {}

        final claimNumber = createdClaim == null
            ? ''
            : _firstNonEmpty(createdClaim, ['number', 'reference', 'id']);
        final message = claimNumber.isEmpty
            ? 'Votre sinistre a été déclaré. Il est en attente d’affectation à un expert.'
            : 'Sinistre n° $claimNumber déclaré. Il est en attente d’affectation à un expert.';

        if (mounted) {
          setState(() {
            if (createdClaim != null) _activeClaim = createdClaim;
            _claimDetail = null;
            _resetClaimForm();
            _bannerSuccess = message;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
          // Affiche tout de suite le nouveau dossier dans l'historique
          _claimsTabs.animateTo(1);
          _historyReload.value++;
          _bootstrapClaims();
        }
      } else {
        if (mounted) {
          setState(() {
            _bannerError =
                'Échec de l’envoi (${response.statusCode}) :\n${_apiErrorText(response)}';
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _bannerError = 'Erreur envoi du dossier : $error');
      }
    } finally {
      if (mounted) setState(() => _sendingToExpert = false);
    }
  }

  // ---------------------------------------------------------------
  // Rendez-vous d'expertise
  // ---------------------------------------------------------------
  /// Charge le détail du dernier sinistre : c'est lui qui contient les rendez-vous.
  Future<void> _loadActiveClaimDetail() async {
    final active = _activeClaim;
    final id = active == null ? '' : _firstNonEmpty(active, ['id']);
    if (id.isEmpty) {
      if (mounted && _claimDetail != null) {
        setState(() => _claimDetail = null);
      }
      return;
    }
    try {
      final response = await http.get(
        Uri.parse('$kApiBaseUrl/api/claims/$id/'),
        headers: _jsonHeaders,
      );
      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map) {
          setState(() => _claimDetail = Map<String, dynamic>.from(decoded));
        }
      } else {
        debugPrint('CLAIM_DETAIL ${response.statusCode}: ${response.body}');
      }
    } catch (error) {
      debugPrint('CLAIM_DETAIL_ERROR: $error');
    }
  }

  /// Détail du sinistre s'il est chargé (il contient les rendez-vous),
  /// sinon l'élément de la liste.
  Map<String, dynamic> _claimWithDetail(Map<String, dynamic> claim) {
    final detail = _claimDetail;
    if (detail != null &&
        _firstNonEmpty(detail, ['id']) == _firstNonEmpty(claim, ['id'])) {
      return detail;
    }
    return claim;
  }

  /// Extraction sécurisée : clé « appointments » (liste) ou « appointment » (objet ou liste).
  List<Map<String, dynamic>> _extractAppointments(Map<String, dynamic>? claim) {
    final out = <Map<String, dynamic>>[];
    if (claim == null) return out;
    for (final key in const ['appointments', 'appointment']) {
      final raw = claim[key];
      if (raw is List) {
        for (final item in raw) {
          if (item is Map) out.add(Map<String, dynamic>.from(item));
        }
      } else if (raw is Map) {
        out.add(Map<String, dynamic>.from(raw));
      }
      if (out.isNotEmpty) break;
    }
    return out;
  }

  DateTime? _parseAppointmentDate(Map<String, dynamic> appointment) {
    final raw = _firstNonEmpty(appointment, ['scheduled_at', 'datetime', 'date']);
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  String _weekdayFr(int weekday) {
    const days = [
      'Lundi',
      'Mardi',
      'Mercredi',
      'Jeudi',
      'Vendredi',
      'Samedi',
      'Dimanche',
    ];
    return days[(weekday - 1) % 7];
  }

  String _formatAppointmentDate(DateTime d) =>
      '${_weekdayFr(d.weekday)} ${_two(d.day)}/${_two(d.month)}/${d.year}';

  String _formatTimeFr(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

  /// « Aujourd'hui », « Demain » ou « Dans N jours ».
  String _dayCountdownLabel(DateTime when, DateTime now) {
    final days = DateTime.utc(when.year, when.month, when.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;
    if (days <= 0) return 'Aujourd’hui';
    if (days == 1) return 'Demain';
    return 'Dans $days jours';
  }

  /// Prochain rendez-vous à venir parmi tous les sinistres de l'assuré.
  /// Les rendez-vous passés, annulés ou terminés sont ignorés : l'alerte
  /// disparaît donc toute seule quand la date est dépassée.
  _NextAppointment? _nextAppointment(DateTime now) {
    _NextAppointment? best;
    for (final claim in _claimsList) {
      final source = _claimWithDetail(claim);
      final number = _firstNonEmpty(source, ['number', 'reference', 'id']);
      for (final appointment in _extractAppointments(source)) {
        final when = _parseAppointmentDate(appointment);
        if (when == null || when.isBefore(now)) continue;

        final status = _normalizeText(
          _firstNonEmpty(appointment, ['status', 'status_label']),
        );
        if (status.contains('annul') ||
            status.contains('cancel') ||
            status.contains('termin') ||
            status.contains('done') ||
            status.contains('complet')) {
          continue;
        }

        if (best == null || when.isBefore(best.when)) {
          best = _NextAppointment(
            when: when,
            location: _firstNonEmpty(
              appointment,
              ['location', 'address', 'place'],
            ),
            key: '$number|${when.toIso8601String()}',
          );
        }
      }
    }
    return best;
  }

  void _openAppointmentClaims() {
    setState(() => _tabIndex = 2);
    _claimsTabs.animateTo(1);
    _historyReload.value++;
  }

  /// Alerte de l'accueil : date, heure et lieu du prochain rendez-vous.
  Widget _buildAppointmentAlert(DateTime now) {
    final next = _nextAppointment(now);
    if (next == null || next.key == _dismissedAppointmentKey) {
      return const SizedBox.shrink();
    }

    return Material(
      elevation: 6,
      color: Colors.white,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openAppointmentClaims,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.event_available, color: Colors.orange.shade800),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Flexible(
                          child: Text(
                            'Rendez-vous d’expertise',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _dayCountdownLabel(next.when, now),
                            style: TextStyle(
                              color: Colors.orange.shade900,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatAppointmentDate(next.when)} à ${_formatTimeFr(next.when)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (next.location.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.place_outlined,
                              size: 15,
                              color: AppColors.muted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                next.location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Masquer',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () =>
                    setState(() => _dismissedAppointmentKey = next.key),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // Déconnexion
  // ---------------------------------------------------------------
  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Vous devrez vous reconnecter pour accéder à votre espace.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );

    if (confirmed == true) await _logout();
  }

  Future<void> _logout() async {
    // Invalide le refresh token côté serveur (si on l'a), sans bloquer
    // la déconnexion en cas d'erreur réseau.
    final refresh = (widget.user['refresh_token'] ??
            widget.user['refresh'] ??
            '')
        .toString()
        .trim();
    if (refresh.isNotEmpty) {
      try {
        await http
            .post(
              Uri.parse('$kApiBaseUrl/api/auth/logout/'),
              headers: _jsonHeaders,
              body: jsonEncode({'refresh': refresh}),
            )
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }

    if (!mounted) return;

    // Retour à la page de connexion et suppression de tout l'historique.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginPage(baseUrl: kApiBaseUrl, onLoggedIn: afterLogin),
      ),
      (route) => false,
    );
  }

  // ---------------------------------------------------------------
  // Widgets communs
  // ---------------------------------------------------------------
  Widget _buildInfoLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 14),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '—' : value.trim(),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBanners() {
    final items = <Widget>[];

    if (_bannerError != null && _bannerError!.trim().isNotEmpty) {
      items.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.red.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline, color: Colors.red.shade700),
              const SizedBox(width: 10),
              Expanded(child: Text(_bannerError!)),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _bannerError = null),
              ),
            ],
          ),
        ),
      );
    }

    if (_bannerSuccess != null && _bannerSuccess!.trim().isNotEmpty) {
      items.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.green.shade700),
              const SizedBox(width: 10),
              Expanded(child: Text(_bannerSuccess!)),
              IconButton(
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _bannerSuccess = null),
              ),
            ],
          ),
        ),
      );
    }

    return Column(children: items);
  }

  // ---------------------------------------------------------------
  // Onglet VÉHICULES (sans contrat)
  // ---------------------------------------------------------------
  Widget _buildVehicleCard(Map<String, dynamic> vehicle) {
    final brand = _firstNonEmpty(vehicle, ['brand', 'marque']);
    final model = _firstNonEmpty(vehicle, ['model', 'modele']);
    final plate = _firstNonEmpty(
      vehicle,
      ['plate_number', 'plate', 'immatriculation', 'registration'],
    );
    final year = _firstNonEmpty(vehicle, ['year', 'annee']);
    final vin = _firstNonEmpty(
      vehicle,
      ['vin', 'chassis_number', 'chassis'],
    );
    final companyRaw = _firstNonEmpty(
      vehicle,
      ['insurance_company', 'compagnie_assurance', 'insuranceCompany'],
    );
    final agency = _firstNonEmpty(
      vehicle,
      ['insurance_agency', 'agence_assurance', 'insuranceAgency'],
    );
    final companyLabel = _formatInsuranceCompany(companyRaw);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              icon: Icons.directions_car_outlined,
              title: 'Véhicule',
            ),
            const SizedBox(height: 12),
            _buildInfoLine('Marque / modèle', '$brand $model'.trim()),
            const Divider(height: 1),
            _buildInfoLine('Immatriculation', plate),
            const Divider(height: 1),
            _buildInfoLine('Année', year),
            const Divider(height: 1),
            _buildInfoLine('N° de châssis', vin),
            if (companyLabel.isNotEmpty) ...[
              const Divider(height: 1),
              _buildInfoLine("Compagnie d'assurance", companyLabel),
            ],
            if (agency.isNotEmpty) ...[
              const Divider(height: 1),
              _buildInfoLine('Agence', agency),
            ],
          ],
        ),
      ),
    );
  }

  /// Liste de tous les véhicules (chacun dans sa carte).
  Widget _buildVehicleList() {
    if (_vehicles.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Text('Aucun véhicule enregistré pour le moment.'),
        ),
      );
    }

    return Column(
      children: [
        for (final v in _vehicles)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildVehicleCard(_asMap(v)),
          ),
      ],
    );
  }

  Widget _buildVehiclesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PageIntroBanner(
          icon: Icons.directions_car_filled_outlined,
          title: 'Mes véhicules',
          subtitle: 'Consultez votre véhicule et ajoutez-en un nouveau.',
        ),
        const SizedBox(height: 16),
        _buildBanners(),
        if (_loadingFleet)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          _buildVehicleList(),
        const SizedBox(height: 4),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(
                  icon: Icons.add_circle_outline,
                  title: 'Ajouter un véhicule',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newVehBrandCtrl,
                  decoration: const InputDecoration(labelText: 'Marque'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newVehModelCtrl,
                  decoration: const InputDecoration(labelText: 'Modèle'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newVehPlateCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Immatriculation'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newVehYearCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Année'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _newVehChassisCtrl,
                        decoration: const InputDecoration(labelText: 'VIN'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _DropdownField<InsuranceCompany>(
                  label: "Compagnie d'assurance",
                  value: _selectedInsuranceCompany,
                  items: InsuranceCompany.values
                      .map(
                        (company) => DropdownMenuItem<InsuranceCompany>(
                          value: company,
                          child: Text(company.label),
                        ),
                      )
                      .toList(),
                  onChanged: _addingVehicle
                      ? null
                      : (value) {
                          setState(() => _selectedInsuranceCompany = value);
                        },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newVehAgencyCtrl,
                  enabled: !_addingVehicle,
                  decoration: const InputDecoration(
                    labelText: 'Agence / Ville (ex. Agence Zarzis)',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _addingVehicle ? null : _pickRegistrationCard,
                  icon: const Icon(Icons.upload_file),
                  label: Text(
                    _registrationCard == null
                        ? 'Choisir la carte grise'
                        : 'Carte grise : ${_registrationCard!.name}',
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _addingVehicle ? null : _addVehicle,
                  icon: const Icon(Icons.add),
                  label: Text(
                    _addingVehicle
                        ? 'Ajout en cours...'
                        : 'Enregistrer véhicule',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------
  // Onglet SINISTRES
  // ---------------------------------------------------------------
  Widget _buildPhotoStrip(int selectedIndex) {
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _photos.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final photo = _photos[i];
          final selected = i == selectedIndex;
          return GestureDetector(
            onTap: () => setState(() => _selectedPhoto = i),
            child: Stack(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected ? AppColors.blue : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(photo.bytes, fit: BoxFit.cover),
                  ),
                ),
                Positioned(
                  top: 3,
                  right: 3,
                  child: InkWell(
                    onTap: _analyzingAi || _sendingToExpert
                        ? null
                        : () => _removePhoto(i),
                    child: const CircleAvatar(
                      radius: 10,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.close, size: 13, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDamageCard(int index, Map<String, dynamic> damage) {
    final damageClass = damage['class']?.toString() ?? '';
    final confidence = (damage['confidence'] as num?)?.toDouble() ?? 0;
    final areaRatio = (damage['area_ratio'] as num?)?.toDouble() ?? 0;

    return Card(
      color: Colors.red.shade50,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: Colors.red.shade100,
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    friendlyDamageLabel(damageClass),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text('Pièce possible : ${friendlyPartLabel(damageClass)}'),
                  const SizedBox(height: 4),
                  Text(
                    'Confiance IA : ${(confidence * 100).toStringAsFixed(1)} %',
                  ),
                  Text(
                    'Surface du dommage : ${(areaRatio * 100).toStringAsFixed(2)} %',
                  ),
                ],
              ),
            ),
            const Icon(Icons.error_outline, color: Colors.red),
          ],
        ),
      ),
    );
  }

  Widget _buildAiAnalysisSection() {
    final hasPhotos = _photos.isNotEmpty;
    final idx = !hasPhotos
        ? 0
        : (_selectedPhoto >= _photos.length
            ? _photos.length - 1
            : _selectedPhoto);
    final sel = hasPhotos ? _photos[idx] : null;
    final damages = sel?.damages ?? const <dynamic>[];
    final result = sel?.result;
    final estimation = result != null && result['estimation'] is Map
        ? Map<String, dynamic>.from(result['estimation'] as Map)
        : <String, dynamic>{};
    final totalDamages =
        _photos.fold<int>(0, (sum, p) => sum + p.damages.length);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              icon: Icons.photo_camera_outlined,
              title: 'Photos et analyse intelligente',
            ),
            const SizedBox(height: 8),
            const Text(
              'Ajoutez des photos des dégâts : elles sont jointes au dossier '
              'et analysées par l’IA. L’expert les étudiera.',
              style: TextStyle(color: AppColors.muted, height: 1.35),
            ),
            const SizedBox(height: 12),
            if (hasPhotos) ...[
              _buildPhotoStrip(idx),
              const SizedBox(height: 12),
            ],
            if (sel != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: sel.size.width / sel.size.height,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.memory(sel.bytes, fit: BoxFit.fill),
                      CustomPaint(
                        painter: _DamageBoxesPainter(
                          detections: damages,
                          imagePixelSize: sel.size,
                        ),
                      ),
                      if (sel.analyzing)
                        const ColoredBox(
                          color: Color(0x66000000),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (sel.error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sel.error!),
                      TextButton.icon(
                        onPressed:
                            _analyzingAi ? null : () => _analyzePhotos([sel]),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer l’analyse'),
                      ),
                    ],
                  ),
                ),
              if (result != null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Dommages détectés',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Chip(
                      avatar: const Icon(
                        Icons.warning_amber,
                        color: Colors.white,
                        size: 18,
                      ),
                      backgroundColor: Colors.red,
                      label: Text(
                        '${result['total_damages'] ?? damages.length}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
                if (damages.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'Aucun dommage détecté par le modèle IA sur cette photo.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (var i = 0; i < damages.length; i++)
                  if (damages[i] is Map)
                    _buildDamageCard(
                      i,
                      Map<String, dynamic>.from(damages[i] as Map),
                    ),
                const Divider(height: 24),
                const Text(
                  'Estimation des réparations',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 10),
                Text('Minimum : ${estimation['estimated_min'] ?? 0} DT'),
                Text('Maximum : ${estimation['estimated_max'] ?? 0} DT'),
                Text('Moyenne : ${estimation['estimated_average'] ?? 0} DT'),
                const SizedBox(height: 8),
                Text(
                  estimation['note']?.toString() ??
                      'Estimation indicative à confirmer par un expert.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                '$totalDamages dommage(s) détecté(s) sur ${_photos.length} photo(s) : '
                'tout sera transmis à l’expert.',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _analyzingAi ? null : _addPhotosAndAnalyze,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(
                _analyzingAi
                    ? 'Analyse en cours...'
                    : (hasPhotos
                        ? 'Ajouter d’autres photos'
                        : 'Ajouter des photos'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSendToExpertButton() {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.blue,
        minimumSize: const Size.fromHeight(54),
      ),
      onPressed: (_sendingToExpert || _analyzingAi) ? null : _sendToExpert,
      icon: const Icon(Icons.send),
      label: Text(
        _sendingToExpert ? 'Envoi en cours...' : 'Transmettre à l’expert',
      ),
    );
  }

  /// Onglet « Sinistres » : formulaire de déclaration + historique.
  Widget _buildClaimsTab() {
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _claimsTabs,
            tabs: const [
              Tab(icon: Icon(Icons.edit_note), text: 'Déclarer'),
              Tab(icon: Icon(Icons.history), text: 'Mon historique'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _claimsTabs,
            children: [
              _buildClaimForm(),
              ClaimsHistoryScreen(
                baseUrl: kApiBaseUrl,
                token: widget.token,
                reload: _historyReload,
                onDeclare: () => _claimsTabs.animateTo(0),
                onLoaded: (list) {
                  if (!mounted) return;
                  setState(() {
                    _claimsList = list;
                    _activeClaim = list.isEmpty ? null : list.first;
                  });
                  unawaited(_loadActiveClaimDetail());
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildClaimForm() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PageIntroBanner(
          icon: Icons.car_crash_outlined,
          title: 'Déclarer un sinistre',
          subtitle:
              'Renseignez les faits, ajoutez des photos : l’IA analyse les dégâts.',
        ),
        const SizedBox(height: 16),
        _buildBanners(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(
                  icon: Icons.assignment_outlined,
                  title: 'Déclaration de sinistre',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Remplissez ce formulaire après un accident. '
                  'Votre dossier est créé automatiquement.',
                  style: TextStyle(color: AppColors.muted, height: 1.35),
                ),
                const FormSectionTitle(
                  icon: Icons.directions_car_outlined,
                  title: 'Véhicule concerné',
                ),
                if (_vehicles.length > 1) ...[
                  _DropdownField<int>(
                    label: 'Choisir le véhicule',
                    value: _claimVehicleIndex < _vehicles.length
                        ? _claimVehicleIndex
                        : 0,
                    items: [
                      for (var i = 0; i < _vehicles.length; i++)
                        DropdownMenuItem<int>(
                          value: i,
                          child: Text(
                            _vehicleLabel(_asMap(_vehicles[i])),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (i) {
                      if (i == null) return;
                      final vehicle = _asMap(_vehicles[i]);
                      setState(() {
                        _claimVehicleIndex = i;
                        _brandCtrl.text =
                            _firstNonEmpty(vehicle, ['brand', 'marque']);
                        _modelCtrl.text =
                            _firstNonEmpty(vehicle, ['model', 'modele']);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _brandCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Marque véhicule',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Modèle véhicule',
                        ),
                      ),
                    ),
                  ],
                ),
                const FormSectionTitle(
                  icon: Icons.event_note_outlined,
                  title: 'Circonstances de l’accident',
                ),
                TextField(
                  controller: _accidentDateCtrl,
                  readOnly: true,
                  onTap: _pickAccidentDateTime,
                  decoration: const InputDecoration(
                    labelText: 'Date & heure de l’accident',
                    hintText: 'Appuyez pour choisir',
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _shockTypeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Type de choc',
                          hintText: 'Ex. choc arrière',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _involvedVehiclesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Véhicules impliqués',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _locationCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Lieu de l’accident'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _gpsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Coordonnées GPS (optionnel)',
                    hintText: '36.8065, 10.1815',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _descriptionCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Circonstances / Description',
                  ),
                ),
                const FormSectionTitle(
                  icon: Icons.group_outlined,
                  title: 'Tiers impliqué (optionnel)',
                ),
                TextField(
                  controller: _tiersNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nom conducteur tiers',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tiersPlateCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Immatriculation tiers',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _tiersInsuranceCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Assurance tiers',
                        ),
                      ),
                    ),
                  ],
                ),
                const FormSectionTitle(
                  icon: Icons.draw_outlined,
                  title: 'Validation',
                ),
                TextField(
                  controller: _signatureCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Signature (votre nom)',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _buildAiAnalysisSection(),
        const SizedBox(height: 16),
        _buildSendToExpertButton(),
        const SizedBox(height: 24),
      ],
    );
  }

  // ---------------------------------------------------------------
  // Accueil
  // ---------------------------------------------------------------
  String _userFirstName() {
    final full = _firstNonEmpty(
      _profileData,
      ['first_name', 'prenom', 'full_name', 'name', 'username'],
    );
    return full.split(' ').first;
  }

  Widget _buildDashboard() {
    final vehicle = _resolveDisplayVehicle();
    final contract = _resolveDisplayContract();

    final brand =
        vehicle == null ? '' : _firstNonEmpty(vehicle, ['brand', 'marque']);
    final model =
        vehicle == null ? '' : _firstNonEmpty(vehicle, ['model', 'modele']);

    final claimId = _activeClaim == null
        ? null
        : _firstNonEmpty(_activeClaim!, ['id']).ifEmpty(() => '');
    // « En attente » tant qu'aucun expert n'est affecté,
    // « En cours de traitement » dès que l'admin l'a affecté.
    final claimStatus =
        _activeClaim == null ? null : claimStatusInfo(_activeClaim!).label;

    return DashboardScreen(
      userName: _userFirstName(),
      loading: _loadingFleet,
      hasVehicle: vehicle != null,
      vehicleTitle: '$brand $model'.trim(),
      plate: vehicle == null
          ? ''
          : _firstNonEmpty(
              vehicle,
              ['plate_number', 'plate', 'immatriculation', 'registration'],
            ),
      year: vehicle == null ? '' : _firstNonEmpty(vehicle, ['year', 'annee']),
      hasContract: contract != null,
      contractNumber: contract == null
          ? ''
          : _firstNonEmpty(
              contract,
              ['number', 'policy_number', 'numero', 'id'],
            ),
      formula: contract == null
          ? ''
          : _formatFormulaLabel(
              _firstNonEmpty(contract, ['formula', 'formule', 'plan']),
            ),
      contractState: contract == null ? '' : _formatContractState(contract),
      validity: contract == null ? '' : _formatValidityRange(contract),
      premium: contract == null || contract['premium'] == null
          ? ''
          : '${contract['premium']}',
      claimId: (claimId == null || claimId.isEmpty) ? null : claimId,
      claimStatus: claimStatus,
      onRefresh: () async {
        await Future.wait([
          _loadProfile(),
          _loadVehiclesAndContracts(),
          _bootstrapClaims(),
          _loadUnreadNotifications(),
        ]);
        _historyReload.value++;
      },
      onDeclareClaim: () => setState(() => _tabIndex = 2),
      onOpenVehicles: () => setState(() => _tabIndex = 1),
      onOpenProfile: () => setState(() => _tabIndex = 4),
      onOpenContracts: () {
        setState(() => _tabIndex = 3);
        _loadVehiclesAndContracts();
      },
      onLogout: _confirmLogout,
    );
  }

  static const List<String> _tabTitles = [
    'Accueil',
    'Mes véhicules',
    'Mes sinistres',
    'Mes contrats',
    'Mon profil',
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      Stack(
        fit: StackFit.expand,
        children: [
          _buildDashboard(),
          // Assistant et notifications (l'accueil n'a pas de barre d'application)
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: Material(
                color: Colors.white,
                elevation: 3,
                borderRadius: BorderRadius.circular(30),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _assistantButton(),
                    _bellButton(),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 12,
            child: ValueListenableBuilder<DateTime>(
              valueListenable: _clock,
              builder: (_, now, __) => _buildAppointmentAlert(now),
            ),
          ),
        ],
      ),
      _buildVehiclesTab(),
      _buildClaimsTab(),
      ContractsScreen(
        contracts: _contracts,
        vehicles: _vehicles,
        isLoading: _loadingFleet,
        onRefresh: _loadVehiclesAndContracts,
      ),
      Column(
        children: [
          Expanded(
            child: ProfileScreen(
              token: widget.token,
              baseUrl: kApiBaseUrl,
              // Met à jour « identité vérifiée » dans toute l'application
              onSaved: _loadProfile,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: BorderSide(
                  color: AppColors.danger.withValues(alpha: 0.5),
                ),
              ),
              onPressed: _confirmLogout,
              icon: const Icon(Icons.logout),
              label: const Text('Se déconnecter'),
            ),
          ),
        ],
      ),
    ];

    return Scaffold(
      // L'accueil affiche l'image de voiture jusque sous la barre d'état.
      appBar: _tabIndex == 0
          ? null
          : AppBar(
              title: Text(_tabTitles[_tabIndex]),
              actions: [
                _assistantButton(),
                _bellButton(),
                IconButton(
                  tooltip: 'Recharger',
                  onPressed: () {
                    _loadProfile();
                    _loadVehiclesAndContracts();
                    _bootstrapClaims();
                    _loadUnreadNotifications();
                    _historyReload.value++;
                  },
                  icon: const Icon(Icons.sync),
                ),
                IconButton(
                  tooltip: 'Se déconnecter',
                  onPressed: _confirmLogout,
                  icon: const Icon(Icons.logout),
                ),
              ],
            ),
      body: SafeArea(
        top: _tabIndex != 0,
        child: IndexedStack(
          index: _tabIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (index) {
          setState(() => _tabIndex = index);
          if (index == 2) {
            _historyReload.value++;
          }
          if (index == 3) {
            _loadVehiclesAndContracts();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Accueil',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'Véhicules',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Sinistres',
          ),
          NavigationDestination(
            icon: Icon(Icons.description_outlined),
            selectedIcon: Icon(Icons.description),
            label: 'Contrats',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

class _DamageBoxesPainter extends CustomPainter {
  final List<dynamic> detections;
  final Size imagePixelSize;

  _DamageBoxesPainter({
    required this.detections,
    required this.imagePixelSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detections.isEmpty ||
        imagePixelSize.width <= 0 ||
        imagePixelSize.height <= 0) {
      return;
    }

    final scaleX = size.width / imagePixelSize.width;
    final scaleY = size.height / imagePixelSize.height;

    final contourPaint = Paint()
      ..color = const Color(0xFFFF0000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = Colors.red.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    for (final raw in detections) {
      if (raw is! Map) continue;

      final damage = Map<String, dynamic>.from(raw);

      final polygon = damage['polygon'];

      if (polygon is! List || polygon.length < 3) {
        continue;
      }

      final path = Path();
      bool valid = true;

      for (int i = 0; i < polygon.length; i++) {
        final point = polygon[i];

        if (point is! List || point.length < 2) {
          valid = false;
          break;
        }

        final x = (point[0] as num?)?.toDouble();
        final y = (point[1] as num?)?.toDouble();

        if (x == null || y == null) {
          valid = false;
          break;
        }

        final scaledX = x * scaleX;
        final scaledY = y * scaleY;

        if (i == 0) {
          path.moveTo(scaledX, scaledY);
        } else {
          path.lineTo(scaledX, scaledY);
        }
      }

      if (!valid) continue;

      path.close();

      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, contourPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DamageBoxesPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.imagePixelSize != imagePixelSize;
  }
}
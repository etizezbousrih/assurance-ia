import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';

import '../theme/app_theme.dart';

// ---------------------------------------------------------------------------
//  État d'un sinistre vu par l'assuré
// ---------------------------------------------------------------------------

enum ClaimPhase { waiting, inProgress, done, rejected }

class ClaimStatusInfo {
  final ClaimPhase phase;
  final String label;
  final String hint;
  final Color color;
  final Color background;

  const ClaimStatusInfo({
    required this.phase,
    required this.label,
    required this.hint,
    required this.color,
    required this.background,
  });
}

const _amberFg = Color(0xFFB45309);
const _amberBg = Color(0xFFFEF3C7);
const _blueFg = Color(0xFF1D4ED8);
const _blueBg = Color(0xFFDBEAFE);
const _greenFg = Color(0xFF15803D);
const _greenBg = Color(0xFFDCFCE7);
const _redFg = Color(0xFFB91C1C);
const _redBg = Color(0xFFFEE2E2);

const _doneStatuses = {
  'processed', 'traite', 'completed', 'closed', 'cloture', 'validated',
  'valide', 'approved', 'accepted', 'done', 'finished', 'termine',
  'validation', 'indemnisation',
};
const _rejectedStatuses = {
  'rejected', 'rejete', 'refused', 'refuse', 'declined', 'cancelled',
  'canceled', 'annule',
};
const _progressStatuses = {
  'in_progress', 'en_cours', 'en_cours_de_traitement', 'processing',
  'assigned', 'affecte', 'under_review', 'in_review',
};

String _norm(String s) => s
    .toLowerCase()
    .trim()
    .replaceAll('é', 'e')
    .replaceAll('è', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('à', 'a')
    .replaceAll(RegExp(r'[\s\-]+'), '_');

String _first(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key]?.toString().trim() ?? '';
    if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
  }
  return '';
}

String _formatDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  final datePart = value.split('T').first.split(' ').first;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(datePart);
  if (m == null) return datePart;
  return '${m.group(3)}/${m.group(2)}/${m.group(1)}';
}

/// Date + heure locales : « 12/12/2026 à 10h00 ».
String _formatDateTime(String raw) {
  final d = DateTime.tryParse(raw.trim())?.toLocal();
  if (d == null) return raw.trim().isEmpty ? '—' : raw.trim();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} à ${two(d.hour)}h${two(d.minute)}';
}

/// Rendez-vous d'un sinistre, triés du plus ancien au plus récent.
List<Map<String, dynamic>> _appointmentsOf(Map<String, dynamic> claim) {
  final raw = claim['appointments'];
  if (raw is! List) return [];
  final list = raw
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
  list.sort((a, b) => _first(a, ['scheduled_at', 'date'])
      .compareTo(_first(b, ['scheduled_at', 'date'])));
  return list;
}

/// Un expert est-il affecté au dossier ?
bool claimHasExpert(Map<String, dynamic> claim) {
  for (final key in const ['expert', 'expert_id', 'expert_name', 'assigned_expert']) {
    final v = claim[key];
    if (v == null) continue;
    if (v is Map) {
      if (v.isNotEmpty) return true;
      continue;
    }
    final s = v.toString().trim();
    if (s.isNotEmpty && s.toLowerCase() != 'null' && s != '0') return true;
  }
  return false;
}

String claimExpertName(Map<String, dynamic> claim) {
  final e = claim['expert'];
  if (e is Map) {
    final m = Map<String, dynamic>.from(e);
    final full = '${_first(m, ['first_name'])} ${_first(m, ['last_name'])}'.trim();
    if (full.isNotEmpty) return full;
    return _first(m, ['full_name', 'name', 'email']);
  }
  return _first(claim, ['expert_name', 'expert_full_name']);
}

/// Règle : tant qu'aucun expert n'est affecté -> « En attente » ;
/// dès que l'admin affecte un expert -> « En cours de traitement ».
ClaimStatusInfo claimStatusInfo(Map<String, dynamic> claim) {
  final raw = _norm(claim['status']?.toString() ?? '');
  final hasExpert = claimHasExpert(claim);
  final expert = claimExpertName(claim);

  if (_rejectedStatuses.contains(raw)) {
    return const ClaimStatusInfo(
      phase: ClaimPhase.rejected,
      label: 'Refusé',
      hint: 'Votre dossier n’a pas été retenu.',
      color: _redFg,
      background: _redBg,
    );
  }
  if (_doneStatuses.contains(raw)) {
    return const ClaimStatusInfo(
      phase: ClaimPhase.done,
      label: 'Traité',
      hint: 'Votre dossier a été traité.',
      color: _greenFg,
      background: _greenBg,
    );
  }
  if (hasExpert || _progressStatuses.contains(raw)) {
    return ClaimStatusInfo(
      phase: ClaimPhase.inProgress,
      label: 'En cours de traitement',
      hint: expert.isEmpty
          ? 'Un expert est en charge de votre dossier.'
          : 'Pris en charge par $expert.',
      color: _blueFg,
      background: _blueBg,
    );
  }
  return const ClaimStatusInfo(
    phase: ClaimPhase.waiting,
    label: 'En attente',
    hint: 'En attente d’affectation à un expert.',
    color: _amberFg,
    background: _amberBg,
  );
}

class _StatusChip extends StatelessWidget {
  final ClaimStatusInfo info;
  const _StatusChip(this.info);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: info.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        info.label,
        style: TextStyle(
          color: info.color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
//  Accès API
// ---------------------------------------------------------------------------

dynamic _decode(http.Response res) {
  try {
    return jsonDecode(utf8.decode(res.bodyBytes));
  } catch (_) {
    return null;
  }
}

Map<String, String> _headers(String token) => {
      'Accept': 'application/json',
      if (token.trim().isNotEmpty) 'Authorization': 'Bearer ${token.trim()}',
    };

String _errorText(http.Response res, dynamic body) {
  if (body is Map && body['detail'] != null) return body['detail'].toString();
  switch (res.statusCode) {
    case 401:
      return 'Session expirée, reconnectez-vous.';
    case 403:
      return 'Accès refusé.';
    case 404:
      return 'Dossier introuvable.';
    default:
      return 'Erreur du serveur (HTTP ${res.statusCode}).';
  }
}

String _vehicleLabel(Map<String, dynamic> c) {
  final v = c['vehicle'];
  if (v is Map) {
    final m = Map<String, dynamic>.from(v);
    final name = '${_first(m, ['brand', 'marque'])} ${_first(m, ['model', 'modele'])}'.trim();
    final plate = _first(m, ['plate_number', 'plate', 'immatriculation']);
    return [name, plate].where((s) => s.isNotEmpty).join(' · ');
  }
  return _first(c, ['vehicle_label', 'vehicle_name', 'vehicle_display']);
}

// ---------------------------------------------------------------------------
//  Historique
// ---------------------------------------------------------------------------

class ClaimsHistoryScreen extends StatefulWidget {
  final String baseUrl;
  final String token;

  /// Incrémenté par le parent pour demander un rechargement.
  final Listenable? reload;

  /// Appelé après chaque chargement (liste triée du plus récent au plus ancien).
  final void Function(List<Map<String, dynamic>> claims)? onLoaded;

  final VoidCallback? onDeclare;

  const ClaimsHistoryScreen({
    super.key,
    required this.baseUrl,
    required this.token,
    this.reload,
    this.onLoaded,
    this.onDeclare,
  });

  @override
  State<ClaimsHistoryScreen> createState() => _ClaimsHistoryScreenState();
}

class _ClaimsHistoryScreenState extends State<ClaimsHistoryScreen> {
  List<Map<String, dynamic>> _claims = [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.reload?.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.reload?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await http.get(
        Uri.parse('${widget.baseUrl}/api/claims/'),
        headers: _headers(widget.token),
      );
      final body = _decode(res);
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final raw = body is List
            ? body
            : (body is Map && body['results'] is List
                ? body['results'] as List
                : <dynamic>[]);
        final list = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        setState(() => _claims = list);
        widget.onLoaded?.call(list);
      } else {
        setState(() => _error = _errorText(res, body));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _line(IconData icon, String text, {Color? color, FontWeight? weight}) =>
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: color ?? AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color ?? AppColors.muted,
                  fontSize: 14,
                  fontWeight: weight,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _count(String label, int n, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Text('$n $label',
            style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
      );

  Widget _summary() {
    final counts = {for (final p in ClaimPhase.values) p: 0};
    for (final c in _claims) {
      final p = claimStatusInfo(c).phase;
      counts[p] = (counts[p] ?? 0) + 1;
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _count('en attente', counts[ClaimPhase.waiting] ?? 0, _amberFg, _amberBg),
        _count('en cours', counts[ClaimPhase.inProgress] ?? 0, _blueFg, _blueBg),
        _count('traités', counts[ClaimPhase.done] ?? 0, _greenFg, _greenBg),
      ],
    );
  }

  Widget _claimCard(Map<String, dynamic> c) {
    final info = claimStatusInfo(c);
    final number = _first(c, ['number', 'reference', 'id']);
    final date = _formatDate(_first(c, ['created_at', 'accident_date']));
    final vehicle = _vehicleLabel(c);
    final appointments = _appointmentsOf(c);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ClaimDetailPage(
              baseUrl: widget.baseUrl,
              token: widget.token,
              initial: c,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      number.isEmpty ? 'Sinistre' : 'Sinistre n° $number',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                  _StatusChip(info),
                ],
              ),
              if (date.isNotEmpty) _line(Icons.event_outlined, 'Déclaré le $date'),
              if (vehicle.isNotEmpty) _line(Icons.directions_car_outlined, vehicle),
              _line(
                info.phase == ClaimPhase.inProgress
                    ? Icons.engineering_outlined
                    : Icons.hourglass_empty,
                info.hint,
              ),
              if (appointments.isNotEmpty)
                _line(
                  Icons.event_available,
                  'RDV d’expertise : ${_formatDateTime(_first(appointments.last, ['scheduled_at', 'date']))}',
                  color: _blueFg,
                  weight: FontWeight.w700,
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _redBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: _redFg),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_error!)),
                ],
              ),
            ),
          if (_loading && _claims.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_claims.isEmpty && _error == null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                children: [
                  const Icon(Icons.inbox_outlined, size: 56, color: AppColors.muted),
                  const SizedBox(height: 12),
                  const Text('Aucun sinistre pour le moment.',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  const Text(
                    'Vos déclarations apparaîtront ici avec leur état.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                  if (widget.onDeclare != null) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: widget.onDeclare,
                      icon: const Icon(Icons.add),
                      label: const Text('Déclarer un sinistre'),
                    ),
                  ],
                ],
              ),
            )
          else ...[
            _summary(),
            const SizedBox(height: 12),
            for (final c in _claims) _claimCard(c),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
//  Détail d'un sinistre
// ---------------------------------------------------------------------------

class ClaimDetailPage extends StatefulWidget {
  final String baseUrl;
  final String token;
  final Map<String, dynamic> initial;

  const ClaimDetailPage({
    super.key,
    required this.baseUrl,
    required this.token,
    required this.initial,
  });

  @override
  State<ClaimDetailPage> createState() => _ClaimDetailPageState();
}

class _ClaimDetailPageState extends State<ClaimDetailPage> {
  late Map<String, dynamic> _claim = widget.initial;
  bool _loading = true;
  bool _openingPdf = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = _first(widget.initial, ['id']);
    if (id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final res = await http.get(
        Uri.parse('${widget.baseUrl}/api/claims/$id/'),
        headers: _headers(widget.token),
      );
      final body = _decode(res);
      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300 && body is Map) {
        setState(() => _claim = Map<String, dynamic>.from(body));
      } else {
        setState(() => _error = _errorText(res, body));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Télécharge le rapport d'expertise (PDF) puis l'affiche / l'imprime.
  Future<void> _openReportPdf(String claimRef) async {
    final id = _first(_claim, ['id']);
    if (id.isEmpty) return;

    setState(() => _openingPdf = true);
    try {
      final uri =
          Uri.parse('${widget.baseUrl}/api/claims/$id/expertise-report/pdf/');
      final res = await http.get(
        uri,
        headers: {
          'Accept': 'application/pdf, */*',
          if (widget.token.trim().isNotEmpty)
            'Authorization': 'Bearer ${widget.token.trim()}',
        },
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        final decoded = _decode(res);
        throw Exception(_errorText(res, decoded));
      }

      final Uint8List bytes = res.bodyBytes;
      final isPdf = bytes.length >= 4 &&
          bytes[0] == 0x25 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x44 &&
          bytes[3] == 0x46;
      if (!isPdf) {
        throw Exception('Le fichier reçu n’est pas un PDF valide.');
      }

      final safeRef = claimRef.isEmpty ? id : claimRef;
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'rapport_expertise_$safeRef.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: _redFg,
        ),
      );
    } finally {
      if (mounted) setState(() => _openingPdf = false);
    }
  }

  List<Map<String, dynamic>> _list(String key) {
    final raw = _claim[key];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String _resolveUrl(Map<String, dynamic> photo) {
    final value = _first(photo, ['image', 'url', 'file']);
    if (value.isEmpty) return '';
    if (value.startsWith('http://') || value.startsWith('https://')) return value;
    return '${widget.baseUrl}${value.startsWith('/') ? '' : '/'}$value';
  }

  /// « Lieu » : l'API renvoie un objet {latitude, longitude, address, timestamp}.
  String _locationText() {
    final loc = _claim['location'];
    if (loc is Map) {
      final address = (loc['address'] ?? '').toString().trim();
      if (address.isNotEmpty) return address;
    }
    final direct = _first(_claim, ['address']);
    if (direct.isNotEmpty) return direct;
    return loc is Map ? '' : _first(_claim, ['location']);
  }

  Widget _infoRow(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          ),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        ],
      ),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );

  Widget _appointmentCard(Map<String, dynamic> a) {
    final when = _formatDateTime(_first(a, ['scheduled_at', 'date']));
    final place = _first(a, ['location', 'address']);
    final status = _first(a, ['status_label', 'status']);

    return Card(
      color: _blueBg,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.event_available, color: _blueFg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    when,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Lieu : $place'),
                  ],
                  if (status.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text('Statut : $status'),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _decisionCard(String amount, String claimRef, bool showPdfButton) {
    return Card(
      color: _greenBg,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.fact_check_outlined, color: _greenFg),
                SizedBox(width: 8),
                Text(
                  'Décision de l’expert',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            if (amount.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Montant final retenu : $amount DT',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ],
            if (showPdfButton) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _openingPdf ? null : () => _openReportPdf(claimRef),
                style: FilledButton.styleFrom(
                  backgroundColor: _greenFg,
                  foregroundColor: Colors.white,
                ),
                icon: _openingPdf
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: Text(
                  _openingPdf
                      ? 'Ouverture du PDF...'
                      : 'Afficher / Télécharger le rapport PDF',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = claimStatusInfo(_claim);
    final number = _first(_claim, ['number', 'reference', 'id']);
    final appointments = _appointmentsOf(_claim);
    final photos = _list('photos');
    final amount = _first(_claim, ['final_amount', 'montant_final']);
    final showDecision = amount.isNotEmpty || info.phase == ClaimPhase.done;

    return Scaffold(
      appBar: AppBar(
        title: Text(number.isEmpty ? 'Sinistre' : 'Sinistre n° $number'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: _redFg)),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('État du dossier',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                        ),
                        _StatusChip(info),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _Timeline(info: info, expertName: claimExpertName(_claim)),
                  ],
                ),
              ),
            ),
            if (showDecision) ...[
              _title('Décision de l’expert'),
              _decisionCard(
                amount,
                number,
                info.phase == ClaimPhase.done || amount.isNotEmpty,
              ),
            ],
            if (appointments.isNotEmpty) ...[
              _title('Rendez-vous d’expertise (${appointments.length})'),
              for (final a in appointments.reversed) _appointmentCard(a),
            ],
            _title('Informations'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoRow('Déclaré le', _formatDate(_first(_claim, ['created_at']))),
                    _infoRow('Date accident',
                        _formatDate(_first(_claim, ['accident_date']))),
                    _infoRow('Lieu', _locationText()),
                    _infoRow('Type de choc', _first(_claim, ['collision_type'])),
                    _infoRow('Véhicules', _first(_claim, ['vehicles_involved'])),
                    _infoRow('Véhicule', _vehicleLabel(_claim)),
                    _infoRow('Tiers', _first(_claim, ['third_party_name'])),
                    _infoRow('Assurance tiers', _first(_claim, ['third_party_insurer'])),
                    if (_first(_claim, ['description']).isNotEmpty) ...[
                      const Divider(height: 20),
                      Text(_first(_claim, ['description']),
                          style: const TextStyle(height: 1.4)),
                    ],
                    if (photos.isNotEmpty) ...[
                      const Divider(height: 24),
                      Text('Photos (${photos.length})',
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 96,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: photos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final url = _resolveUrl(photos[i]);
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 96,
                                height: 96,
                                child: url.isEmpty
                                    ? const Icon(Icons.image_not_supported_outlined)
                                    : Image.network(
                                        url,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(Icons.broken_image_outlined),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  final ClaimStatusInfo info;
  final String expertName;

  const _Timeline({required this.info, required this.expertName});

  Widget _step(IconData icon, Color color, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = info.phase;
    const grey = Color(0xFF9CA3AF);

    final step2 = p == ClaimPhase.waiting
        ? _step(Icons.hourglass_top, _amberFg, 'En attente d’affectation',
            'L’administration va affecter un expert à votre dossier.')
        : _step(Icons.check_circle, _greenFg, 'Expert affecté',
            expertName.isEmpty ? 'Un expert est en charge de votre dossier.' : 'Expert : $expertName');

    final Widget step3;
    switch (p) {
      case ClaimPhase.waiting:
        step3 = _step(Icons.radio_button_unchecked, grey, 'Traitement du dossier',
            'Commence dès qu’un expert est affecté.');
        break;
      case ClaimPhase.inProgress:
        step3 = _step(Icons.autorenew, _blueFg, 'En cours de traitement',
            'L’expert analyse votre dossier.');
        break;
      case ClaimPhase.done:
        step3 = _step(Icons.check_circle, _greenFg, 'Dossier traité',
            'Le traitement de votre dossier est terminé.');
        break;
      case ClaimPhase.rejected:
        step3 = _step(Icons.cancel, _redFg, 'Dossier refusé',
            'Votre dossier n’a pas été retenu.');
        break;
    }

    return Column(
      children: [
        _step(Icons.check_circle, _greenFg, 'Dossier déclaré',
            'Votre déclaration a bien été enregistrée.'),
        step2,
        step3,
      ],
    );
  }
}
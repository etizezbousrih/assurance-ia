import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class ContractPdfService {
  static const String appName = 'Assurance IA';
  static const String defaultBackgroundAsset = 'assets/assurance.png';
  static const List<String> _backgroundCandidates = [
    'assets/images/assurance.jfif',
    'assets/assurance.jfif',
    'assets/images/car_scene.jpg',
    'assets/images/car_scene.png',
    'assets/car_scene.jpg',
    'assets/car_scene.png',
  ];

  static String buildFileName(Map<String, dynamic> contract) {
    final number = (contract['number'] ??
            contract['policy_number'] ??
            contract['numero'] ??
            contract['id'] ??
            'contrat')
        .toString()
        .trim();
    final safe = number.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${safe.isEmpty ? 'contrat' : safe}.pdf';
  }

  static Future<pw.ThemeData> _buildUnicodeTheme() async {
    try {
      final baseFont = await PdfGoogleFonts.notoSansRegular();
      final boldFont = await PdfGoogleFonts.notoSansBold();
      return pw.ThemeData.withFont(
        base: baseFont,
        bold: boldFont,
      );
    } catch (_) {
      return pw.ThemeData.base();
    }
  }

  static Future<pw.MemoryImage?> _loadBackgroundImage(
    String? backgroundAssetPath,
  ) async {
    final paths = <String>[
      if (backgroundAssetPath != null && backgroundAssetPath.trim().isNotEmpty)
        backgroundAssetPath.trim(),
      ..._backgroundCandidates,
    ];

    for (final path in paths) {
      try {
        final data = await rootBundle.load(path);
        final bytes = data.buffer.asUint8List();
        if (bytes.isNotEmpty) {
          return pw.MemoryImage(bytes);
        }
      } catch (_) {
        // Essaie le chemin suivant si indisponible
      }
    }
    return null;
  }

  static String _resolveInsuredName({
    required Map<String, dynamic> contract,
    Map<String, dynamic>? profile,
    String? insuredName,
  }) {
    final direct = (insuredName ?? '').trim();
    if (direct.isNotEmpty) return direct;

    final source = profile ?? <String, dynamic>{};
    final firstName = (source['first_name'] ??
            source['prenom'] ??
            source['firstName'] ??
            '')
        .toString()
        .trim();
    final lastName = (source['last_name'] ??
            source['nom'] ??
            source['lastName'] ??
            '')
        .toString()
        .trim();

    final fullName = '$firstName $lastName'.trim();
    if (fullName.isNotEmpty) return fullName;

    final fallbackProfile = (source['full_name'] ??
            source['name'] ??
            source['username'] ??
            contract['holder_name'] ??
            contract['insured_name'] ??
            '')
        .toString()
        .trim();
    if (fallbackProfile.isNotEmpty) return fallbackProfile;

    return 'Assuré';
  }

  static String _formatStatusLabel(String rawStatus) {
    switch (rawStatus.trim().toLowerCase()) {
      case 'pending':
      case 'en_attente':
      case 'en attente':
        return 'En attente';
      case 'active':
      case 'actif':
        return 'Actif';
      case 'expired':
      case 'expire':
      case 'expiré':
      case 'inactive':
      case 'inactif':
        return 'Inactif';
      default:
        return rawStatus.trim().isEmpty ? '—' : rawStatus.trim();
    }
  }

  static Future<Uint8List> buildContractPdfBytes({
    required Map<String, dynamic> contract,
    Map<String, dynamic>? vehicle,
    Map<String, dynamic>? profile,
    String? insuredName,
    String? backgroundAssetPath = defaultBackgroundAsset,
  }) async {
    final theme = await _buildUnicodeTheme();
    final bgImage = await _loadBackgroundImage(backgroundAssetPath);
    final doc = pw.Document(theme: theme);

    final resolvedInsuredName = _resolveInsuredName(
      contract: contract,
      profile: profile,
      insuredName: insuredName,
    );

    final number = (contract['number'] ??
            contract['policy_number'] ??
            contract['numero'] ??
            contract['id'] ??
            'CONTRAT')
        .toString();
    final formula = (contract['formula_label'] ??
            contract['formula'] ??
            contract['formule'] ??
            '—')
        .toString();
    final rawStatus =
        (contract['status'] ?? contract['etat'] ?? 'Actif').toString();
    final status = _formatStatusLabel(rawStatus);
    final startDate =
        (contract['start_date'] ?? contract['date_debut'] ?? '—').toString();
    final endDate =
        (contract['end_date'] ?? contract['date_fin'] ?? '—').toString();
    final premium =
        contract['premium'] != null ? '${contract['premium']} TND' : '—';

    final rawGuarantees = contract['guarantees'] ?? contract['garanties'];
    final guaranteesList = rawGuarantees is List
        ? rawGuarantees
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : (rawGuarantees != null && rawGuarantees.toString().trim().isNotEmpty
            ? rawGuarantees
                .toString()
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : <String>[]);

    final vehicleLabel = vehicle == null
        ? '—'
        : '${vehicle['brand'] ?? ''} ${vehicle['model'] ?? ''} (${vehicle['plate_number'] ?? vehicle['plate'] ?? ''})'
            .trim();

    final navy = PdfColor.fromHex('#101D35');
    final gold = PdfColor.fromHex('#D6B36A');
    final borderGrey = PdfColor.fromHex('#C8D2E0');
    final softBg = PdfColor.fromInt(0xB8F8FAFC);
    final cardBg = PdfColor.fromInt(0xCCFFFFFF);
    final pillBg = PdfColor.fromInt(0xE0FFFFFF);
    final headerOverlay = PdfColor.fromInt(0x88101D35);
    final badgeBg = PdfColor.fromInt(0x33D6B36A);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.all(24),
        build: (context) {
          return pw.Stack(
            children: [
              if (bgImage != null)
                pw.Positioned.fill(
                  child: pw.Opacity(
                    opacity: 0.26,
                    child: pw.Image(bgImage, fit: pw.BoxFit.cover),
                  ),
                ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Container(
                    height: 138,
                    decoration: pw.BoxDecoration(
                      color: navy,
                      borderRadius: pw.BorderRadius.circular(14),
                    ),
                    child: pw.Stack(
                      fit: pw.StackFit.expand,
                      children: [
                        if (bgImage != null)
                          pw.ClipRRect(
                            horizontalRadius: 14,
                            verticalRadius: 14,
                            child: pw.Opacity(
                              opacity: 0.35,
                              child: pw.Image(bgImage, fit: pw.BoxFit.cover),
                            ),
                          ),
                        pw.Container(
                          padding: pw.EdgeInsets.all(18),
                          decoration: pw.BoxDecoration(
                            borderRadius: pw.BorderRadius.circular(14),
                            color: headerOverlay,
                          ),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Row(
                                mainAxisAlignment:
                                    pw.MainAxisAlignment.spaceBetween,
                                children: [
                                  pw.Text(
                                    appName.toUpperCase(),
                                    style: pw.TextStyle(
                                      color: gold,
                                      fontSize: 13,
                                      fontWeight: pw.FontWeight.bold,
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                  pw.Container(
                                    padding: pw.EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: pw.BoxDecoration(
                                      color: badgeBg,
                                      borderRadius:
                                          pw.BorderRadius.circular(20),
                                      border: pw.Border.all(color: gold),
                                    ),
                                    child: pw.Text(
                                      'Réf. $number',
                                      style: pw.TextStyle(
                                        color: PdfColors.white,
                                        fontSize: 10,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text(
                                    'ATTESTATION & DÉTAIL DE CONTRAT',
                                    style: pw.TextStyle(
                                      color: PdfColors.white,
                                      fontSize: 18,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  pw.SizedBox(height: 5),
                                  pw.RichText(
                                    text: pw.TextSpan(
                                      children: [
                                        pw.TextSpan(
                                          text: 'Assuré : ',
                                          style: pw.TextStyle(
                                            color: PdfColors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                        pw.TextSpan(
                                          text: resolvedInsuredName,
                                          style: pw.TextStyle(
                                            color: gold,
                                            fontSize: 13,
                                            fontWeight: pw.FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  pw.Container(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: pw.BoxDecoration(
                      color: cardBg,
                      borderRadius: pw.BorderRadius.circular(10),
                      border: pw.Border.all(color: borderGrey),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Nom et prénom de l\'assuré',
                          style: pw.TextStyle(
                            color: PdfColors.grey700,
                            fontSize: 12,
                          ),
                        ),
                        pw.Text(
                          resolvedInsuredName,
                          style: pw.TextStyle(
                            color: navy,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 14),
                  pw.Container(
                    padding: pw.EdgeInsets.all(16),
                    decoration: pw.BoxDecoration(
                      color: cardBg,
                      borderRadius: pw.BorderRadius.circular(12),
                      border: pw.Border.all(color: borderGrey),
                    ),
                    child: pw.Column(
                      children: [
                        _pdfRow('Assuré', resolvedInsuredName, boldValue: true),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow('Numéro de contrat', number, boldValue: true),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow('Formule', formula),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow('État', status),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow(
                          'Période de validité',
                          '$startDate -> $endDate',
                        ),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow('Prime', premium, boldValue: true),
                        pw.Divider(color: borderGrey, height: 10),
                        _pdfRow(
                          'Véhicule couvert',
                          vehicleLabel.isEmpty ? '—' : vehicleLabel,
                          boldValue: true,
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  pw.Text(
                    'Garanties incluses',
                    style: pw.TextStyle(
                      color: navy,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Container(
                    width: double.infinity,
                    padding: pw.EdgeInsets.all(14),
                    decoration: pw.BoxDecoration(
                      color: softBg,
                      borderRadius: pw.BorderRadius.circular(12),
                      border: pw.Border.all(color: borderGrey),
                    ),
                    child: guaranteesList.isEmpty
                        ? pw.Text('—')
                        : pw.Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: guaranteesList
                                .map(
                                  (g) => pw.Container(
                                    padding: pw.EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: pw.BoxDecoration(
                                      color: pillBg,
                                      borderRadius:
                                          pw.BorderRadius.circular(20),
                                      border: pw.Border.all(color: borderGrey),
                                    ),
                                    child: pw.Text(
                                      g,
                                      style: pw.TextStyle(
                                        fontSize: 11,
                                        color: navy,
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                  ),
                  pw.Spacer(),
                  pw.Divider(color: borderGrey),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        appName,
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      pw.Text(
                        'Document généré par Assurance IA',
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfRow(
    String label,
    String value, {
    bool boldValue = false,
  }) {
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(color: PdfColors.grey700, fontSize: 12),
          ),
          pw.Flexible(
            child: pw.Text(
              value.isEmpty ? '—' : value,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<Uint8List> generateContractPdf({
    required Map<String, dynamic> contract,
    Map<String, dynamic>? vehicle,
    Map<String, dynamic>? profile,
    String? insuredName,
    String? backgroundAssetPath = defaultBackgroundAsset,
  }) async {
    return buildContractPdfBytes(
      contract: contract,
      vehicle: vehicle,
      profile: profile,
      insuredName: insuredName,
      backgroundAssetPath: backgroundAssetPath,
    );
  }

  static Future<void> downloadOrPrintContractPdf({
    required Map<String, dynamic> contract,
    Map<String, dynamic>? vehicle,
    Map<String, dynamic>? profile,
    String? insuredName,
    String? backgroundAssetPath = defaultBackgroundAsset,
  }) async {
    final bytes = await buildContractPdfBytes(
      contract: contract,
      vehicle: vehicle,
      profile: profile,
      insuredName: insuredName,
      backgroundAssetPath: backgroundAssetPath,
    );
    final fileName = buildFileName(contract);
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }
}
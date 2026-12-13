import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import 'contract_pdf_service.dart';

class ContractsScreen extends StatelessWidget {
  final List<dynamic> contracts;
  final List<dynamic> vehicles;
  final bool isLoading;
  final Future<void> Function() onRefresh;

  const ContractsScreen({
    super.key,
    required this.contracts,
    required this.vehicles,
    required this.isLoading,
    required this.onRefresh,
  });

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  List<String> _extractGuaranteesList(Map<String, dynamic> contract) {
    final raw = contract['guarantees'] ??
        contract['garanties'] ??
        contract['coverages'];
    if (raw is List) {
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return const [];
    return text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

 Map<String, dynamic>? _findVehicleForContract(
    Map<String, dynamic> contract,
    List<Map<String, dynamic>> normalizedVehicles,
  ) {
    if (normalizedVehicles.isEmpty) return null;

    final embeddedVehicle = contract['vehicle'] ?? contract['vehicule'];
    if (embeddedVehicle is Map) {
      return _asMap(embeddedVehicle);
    }

    final targetId =
        (contract['vehicle_id'] ?? contract['vehicule_id'] ?? '')
            .toString()
            .trim();
    if (targetId.isNotEmpty) {
      for (final v in normalizedVehicles) {
        final vId = (v['id'] ?? v['_id'] ?? '').toString().trim();
        if (vId.isNotEmpty && vId == targetId) {
          return v;
        }
      }
    }

    return normalizedVehicles.first;
  }

  static Future<void> triggerPdfDownload(
    BuildContext context, {
    required Map<String, dynamic> contract,
    required Map<String, dynamic>? vehicle,
  }) async {
    try {
      await ContractPdfService.downloadOrPrintContractPdf(
        contract: contract,
        vehicle: vehicle,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Impossible de générer ou télécharger le PDF : $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalizedContracts = contracts.map(_asMap).toList();
    final normalizedVehicles = vehicles.map(_asMap).toList();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const PageIntroBanner(
            icon: Icons.verified_user_outlined,
            title: 'Mes contrats',
            subtitle:
                'Consultez les détails de votre contrat, vos garanties et téléchargez votre attestation en PDF.',
          ),
          const SizedBox(height: 16),
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (normalizedContracts.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.description_outlined,
                        size: 40, color: AppColors.muted),
                    const SizedBox(height: 10),
                    const Text(
                      'Aucun contrat trouvé pour le moment.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualiser'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...normalizedContracts.map((contract) {
              final number = (contract['number'] ??
                      contract['policy_number'] ??
                      contract['numero'] ??
                      contract['id'] ??
                      'Contrat')
                  .toString();
              final formula = (contract['formula'] ??
                      contract['formule'] ??
                      'Formule standard')
                  .toString();
              final status = (contract['status'] ??
                      contract['etat'] ??
                      (contract['is_active'] == true ? 'Actif' : 'Actif'))
                  .toString();
              final startDate = (contract['start_date'] ??
                      contract['date_debut'] ??
                      '')
                  .toString();
              final endDate =
                  (contract['end_date'] ?? contract['date_fin'] ?? '')
                      .toString();
              final guarantees = _extractGuaranteesList(contract);
              final matchedVehicle =
                  _findVehicleForContract(contract, normalizedVehicles);

              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Card(
                  elevation: 1.5,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    number,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    formula,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(status),
                            ),
                          ],
                        ),
                        if (startDate.isNotEmpty || endDate.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Validité : $startDate → $endDate',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                        const Divider(height: 24),
                        const Text(
                          'Garanties couvertes',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (guarantees.isEmpty)
                          const Text(
                            'Aucune garantie détaillée.',
                            style: TextStyle(color: AppColors.muted),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: guarantees
                                .map(
                                  (g) => Chip(
                                    avatar: const Icon(
                                      Icons.check_circle_outline,
                                      size: 16,
                                    ),
                                    label: Text(g),
                                  ),
                                )
                                .toList(),
                          ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ContractDetailScreen(
                                        contract: contract,
                                        vehicle: matchedVehicle,
                                        guarantees: guarantees,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.visibility_outlined),
                                label: const Text('Détails'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => triggerPdfDownload(
                                  context,
                                  contract: contract,
                                  vehicle: matchedVehicle,
                                ),
                                icon: const Icon(Icons.picture_as_pdf_outlined),
                                label: const Text('Télécharger PDF'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class ContractDetailScreen extends StatelessWidget {
  final Map<String, dynamic> contract;
  final Map<String, dynamic>? vehicle;
  final List<String> guarantees;

  const ContractDetailScreen({
    super.key,
    required this.contract,
    required this.vehicle,
    required this.guarantees,
  });

  @override
  Widget build(BuildContext context) {
    final number = (contract['number'] ??
            contract['policy_number'] ??
            contract['numero'] ??
            contract['id'] ??
            'Contrat')
        .toString();
    final formula =
        (contract['formula'] ?? contract['formule'] ?? '—').toString();
    final status =
        (contract['status'] ?? contract['etat'] ?? 'Actif').toString();
    final premium =
        contract['premium'] != null ? '${contract['premium']} TND' : '—';

    return Scaffold(
      appBar: AppBar(
        title: Text('Contrat $number'),
        actions: [
          IconButton(
            tooltip: 'Télécharger en PDF',
            onPressed: () => ContractsScreen.triggerPdfDownload(
              context,
              contract: contract,
              vehicle: vehicle,
            ),
            icon: const Icon(Icons.picture_as_pdf),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Informations générales',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 20),
                  Text('Numéro : $number'),
                  const SizedBox(height: 8),
                  Text('Formule : $formula'),
                  const SizedBox(height: 8),
                  Text('État : $status'),
                  const SizedBox(height: 8),
                  Text('Prime : $premium'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Garanties incluses',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 20),
                  if (guarantees.isEmpty)
                    const Text('Aucune garantie listée.')
                  else
                    ...guarantees.map(
                      (g) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.shield_outlined),
                        title: Text(g),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => ContractsScreen.triggerPdfDownload(
              context,
              contract: contract,
              vehicle: vehicle,
            ),
            icon: const Icon(Icons.download),
            label: const Text('Télécharger le contrat en PDF'),
          ),
        ],
      ),
    );
  }
}
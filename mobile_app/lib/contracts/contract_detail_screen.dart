import 'contracts_screen.dart';

import 'package:flutter/material.dart';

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
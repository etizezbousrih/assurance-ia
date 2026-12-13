import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// Adapte l'URL de base ou ton helper HTTP selon ton projet
const String _baseUrl = 'http://10.0.2.2:8000/api';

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

class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key});

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends State<VehiclesScreen> {
  Future<void> _openAddVehicle() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddVehicleScreen()),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Véhicule ajouté avec succès.')),
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes véhicules'),
      ),
      body: const Center(
        child: Text('Liste de mes véhicules'),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddVehicle,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class AddVehicleScreen extends StatefulWidget {
  const AddVehicleScreen({super.key});

  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  final _formKey = GlobalKey<FormState>();

  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _plateController = TextEditingController();
  final _yearController = TextEditingController();
  final _vinController = TextEditingController();
  final _agencyController = TextEditingController();

  InsuranceCompany? _selectedInsuranceCompany;
  bool _submitting = false;

  @override
  void dispose() {
    _brandController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _yearController.dispose();
    _vinController.dispose();
    _agencyController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);

    final payload = <String, dynamic>{
      'brand': _brandController.text.trim(),
      'model': _modelController.text.trim(),
      'plate_number': _plateController.text.trim().toUpperCase(),
      'year': int.parse(_yearController.text.trim()),
      'vin': _vinController.text.trim().toUpperCase(),
      if (_selectedInsuranceCompany != null)
        'insurance_company': _selectedInsuranceCompany!.code,
      if (_agencyController.text.trim().isNotEmpty)
        'insurance_agency': _agencyController.text.trim(),
    };

    try {
      // Remplace cet appel par ton service API existant (ex: ApiService.post('/vehicles/', payload))
      final response = await http.post(
        Uri.parse('$_baseUrl/vehicles/'),
        headers: {
          'Content-Type': 'application/json',
          // 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(payload),
      );

      if (!mounted) return;

      if (response.statusCode == 200 || response.statusCode == 201) {
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur (${response.statusCode}) : ${response.body}'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur réseau : $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajouter un véhicule'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _brandController,
                decoration: const InputDecoration(
                  labelText: 'Marque *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _modelController,
                decoration: const InputDecoration(
                  labelText: 'Modèle *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _plateController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Immatriculation *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _yearController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Année *',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final year = int.tryParse((v ?? '').trim());
                  if (year == null || year < 1950 || year > 2030) {
                    return 'Année invalide';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _vinController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Numéro de châssis (VIN)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Assurance du véhicule',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<InsuranceCompany>(
                value: _selectedInsuranceCompany,
                decoration: const InputDecoration(
                  labelText: "Compagnie d'assurance",
                  border: OutlineInputBorder(),
                ),
                items: InsuranceCompany.values
                    .map(
                      (company) => DropdownMenuItem<InsuranceCompany>(
                        value: company,
                        child: Text(company.label),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  setState(() => _selectedInsuranceCompany = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _agencyController,
                decoration: const InputDecoration(
                  labelText: 'Agence / Ville (ex. Agence Zarzis)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _submitting ? null : _submitForm,
                child: Text(_submitting ? 'Enregistrement...' : 'Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
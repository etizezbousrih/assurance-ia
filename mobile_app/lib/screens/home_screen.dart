
import 'package:flutter/material.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon Assurance'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bienvenue dans votre espace assuré',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: const Icon(Icons.directions_car),
              title: const Text('Mes véhicules'),
              subtitle: const Text('Gérer mes véhicules assurés'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.shield),
              title: const Text('Mes contrats'),
              subtitle: const Text('Consulter mes assurances'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.car_crash),
              title: const Text('Mes sinistres'),
              subtitle: const Text('Déclarer et suivre un accident'),
            ),
          ),
        ],
      ),
    );
  }
}


import 'package:flutter/material.dart';

class ClaimDetailScreen extends StatelessWidget {
  const ClaimDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Suivi du sinistre'),
      ),
      body: const Center(
        child: Text('Détails et progression du sinistre'),
      ),
    );
  }
}


import 'package:flutter/material.dart';
import '../models/contract_model.dart';

class ContractCard extends StatelessWidget {
  final ContractModel contract;
  final VoidCallback? onTap;

  const ContractCard({
    super.key,
    required this.contract,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 8,
      ),
      child: ListTile(
        leading: const CircleAvatar(
          child: Icon(Icons.shield),
        ),
        title: Text(contract.number),
        subtitle: Text(contract.formulaLabel),
        trailing: Text(
          '${contract.premium.toStringAsFixed(2)} DT',
        ),
        onTap: onTap,
      ),
    );
  }
}

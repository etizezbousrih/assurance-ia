
class ContractModel {
  final int id;
  final String number;
  final int vehicle;
  final String formula;
  final String formulaLabel;
  final String guarantees;
  final double premium;
  final String startDate;
  final String endDate;
  final bool isActive;
  final String status;

  ContractModel({
    required this.id,
    required this.number,
    required this.vehicle,
    required this.formula,
    required this.formulaLabel,
    required this.guarantees,
    required this.premium,
    required this.startDate,
    required this.endDate,
    required this.isActive,
    required this.status,
  });

  factory ContractModel.fromJson(Map<String, dynamic> json) {
    return ContractModel(
      id: json['id'] ?? 0,
      number: json['number'] ?? '',
      vehicle: json['vehicle'] ?? 0,
      formula: json['formula'] ?? '',
      formulaLabel: json['formula_label'] ?? '',
      guarantees: json['guarantees'] ?? '',
      premium: double.tryParse(
        json['premium'].toString(),
      ) ?? 0,
      startDate: json['start_date'] ?? '',
      endDate: json['end_date'] ?? '',
      isActive: json['is_active'] ?? false,
      status: json['status'] ?? '',
    );
  }
}

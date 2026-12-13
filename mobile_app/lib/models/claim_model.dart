
class ClaimModel {
  final int id;
  final String status;
  final String description;
  final String date;
  final int? vehicle;
  final String? location;

  ClaimModel({
    required this.id,
    required this.status,
    required this.description,
    required this.date,
    this.vehicle,
    this.location,
  });

  factory ClaimModel.fromJson(Map<String, dynamic> json) {
    return ClaimModel(
      id: json['id'] ?? 0,
      status: json['status'] ?? '',
      description: json['description'] ?? '',
      date: json['date'] ?? json['created_at'] ?? '',
      vehicle: json['vehicle'],
      location: json['location'],
    );
  }
}

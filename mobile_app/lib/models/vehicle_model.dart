class VehicleModel {
  final int id;
  final String brand;
  final String model;
  final String plateNumber;
  final int year;
  final String vin;
  final String insuranceCompany;
  final String insuranceCompanyDisplay;
  final String insuranceAgency;
  final String? registrationCard;

  VehicleModel({
    required this.id,
    required this.brand,
    required this.model,
    required this.plateNumber,
    required this.year,
    required this.vin,
    this.insuranceCompany = '',
    this.insuranceCompanyDisplay = '',
    this.insuranceAgency = '',
    this.registrationCard,
  });

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    final rawCompany = (json['insurance_company'] ?? '').toString();
    final rawDisplay = (json['insurance_company_display'] ?? '').toString();

    return VehicleModel(
      id: json['id'] ?? 0,
      brand: (json['brand'] ?? '').toString(),
      model: (json['model'] ?? '').toString(),
      plateNumber: (json['plate_number'] ?? '').toString(),
      year: json['year'] is int
          ? json['year']
          : int.tryParse((json['year'] ?? '0').toString()) ?? 0,
      vin: (json['vin'] ?? '').toString(),
      insuranceCompany: rawCompany,
      insuranceCompanyDisplay: rawDisplay.isNotEmpty ? rawDisplay : rawCompany,
      insuranceAgency: (json['insurance_agency'] ?? '').toString(),
      registrationCard: json['registration_card']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    final data = <String, dynamic>{
      'brand': brand,
      'model': model,
      'plate_number': plateNumber,
      'year': year,
      'vin': vin,
    };

    if (insuranceCompany.isNotEmpty) {
      data['insurance_company'] = insuranceCompany;
    }
    if (insuranceAgency.trim().isNotEmpty) {
      data['insurance_agency'] = insuranceAgency.trim();
    }

    return data;
  }

  VehicleModel copyWith({
    int? id,
    String? brand,
    String? model,
    String? plateNumber,
    int? year,
    String? vin,
    String? insuranceCompany,
    String? insuranceCompanyDisplay,
    String? insuranceAgency,
    String? registrationCard,
  }) {
    return VehicleModel(
      id: id ?? this.id,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      plateNumber: plateNumber ?? this.plateNumber,
      year: year ?? this.year,
      vin: vin ?? this.vin,
      insuranceCompany: insuranceCompany ?? this.insuranceCompany,
      insuranceCompanyDisplay:
          insuranceCompanyDisplay ?? this.insuranceCompanyDisplay,
      insuranceAgency: insuranceAgency ?? this.insuranceAgency,
      registrationCard: registrationCard ?? this.registrationCard,
    );
  }
}
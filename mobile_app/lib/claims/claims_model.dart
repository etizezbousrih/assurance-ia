class ClaimModel {
  final int id;
  final String reference;
  final String description;
  final String date;
  final String location;
  final String status;
  final List<String> images;

  ClaimModel({
    required this.id,
    required this.reference,
    required this.description,
    required this.date,
    required this.location,
    required this.status,
    required this.images,
  });

  factory ClaimModel.fromJson(Map<String, dynamic> json) {
    final parsedId = json['id'] is int
        ? json['id'] as int
        : int.tryParse(json['id']?.toString() ?? '') ?? 0;

    final rawRef = (json['reference'] ??
            json['dossier_number'] ??
            json['claim_number'] ??
            json['number'] ??
            json['code'] ??
            '')
        .toString()
        .trim();

    return ClaimModel(
      id: parsedId,
      reference: rawRef.isNotEmpty
          ? rawRef
          : (parsedId > 0 ? 'Dossier #$parsedId' : 'Nouveau dossier'),
      description: (json['description'] ?? json['circonstances'] ?? '').toString(),
      date: (json['date'] ?? json['accident_date'] ?? json['created_at'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      status: (json['status'] ?? 'pending').toString(),
      images: json['images'] is List
          ? List<String>.from(json['images'].map((e) => e.toString()))
          : <String>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'reference': reference,
      'description': description,
      'date': date,
      'location': location,
      'status': status,
      'images': images,
    };
  }

  String get statusLabel {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'en_attente':
        return 'En attente';
      case 'in_progress':
      case 'processing':
      case 'en_cours':
        return 'En cours';
      case 'approved':
      case 'accepted':
      case 'accepte':
        return 'Accepté';
      case 'rejected':
      case 'refused':
      case 'refuse':
        return 'Rejeté';
      case 'closed':
      case 'close':
        return 'Clôturé';
      default:
        return status;
    }
  }
}
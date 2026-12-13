class UserModel {
  final int id;
  final String email;
  final String firstName;
  final String lastName;
  final String phone;
  final String role;

  final String? photo;
  final String? cinFront;
  final String? cinBack;
  final String? permisImage;

  final bool isVerified;
  final bool profileComplete;

  const UserModel({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.role,
    this.photo,
    this.cinFront,
    this.cinBack,
    this.permisImage,
    this.isVerified = false,
    this.profileComplete = false,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] is int
          ? json['id']
          : int.tryParse('${json['id']}') ?? 0,
      email: json['email']?.toString() ?? '',
      firstName: json['first_name']?.toString() ?? '',
      lastName: json['last_name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      role: json['role']?.toString() ?? '',
      photo: json['photo']?.toString(),
      cinFront: json['cin_front']?.toString(),
      cinBack: json['cin_back']?.toString(),
      permisImage: json['permis_image']?.toString(),
      isVerified: json['is_verified'] == true,
      profileComplete: json['profile_complete'] == true,
    );
  }

  String get fullName => '$firstName $lastName'.trim();

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'first_name': firstName,
      'last_name': lastName,
      'phone': phone,
      'role': role,
      'photo': photo,
      'cin_front': cinFront,
      'cin_back': cinBack,
      'permis_image': permisImage,
      'is_verified': isVerified,
      'profile_complete': profileComplete,
    };
  }

  UserModel copyWith({
    String? firstName,
    String? lastName,
    String? phone,
    String? photo,
    String? cinFront,
    String? cinBack,
    String? permisImage,
    bool? profileComplete,
  }) {
    return UserModel(
      id: id,
      email: email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phone: phone ?? this.phone,
      role: role,
      photo: photo ?? this.photo,
      cinFront: cinFront ?? this.cinFront,
      cinBack: cinBack ?? this.cinBack,
      permisImage: permisImage ?? this.permisImage,
      isVerified: isVerified,
      profileComplete: profileComplete ?? this.profileComplete,
    );
  }
}
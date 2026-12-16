class Student {
  final int? id;
  final String name;
  final String nis;
  final String nisn;
  final String className;
  final int? classId;
  final String qrCode;
  final String gender;
  final String birthPlace;
  final String birthDate;
  final String address;
  final String phone;
  final String email;
  final String parentName;
  final String parentPhone;
  final bool parentWhatsappOptIn;
  final String status;
  final String registrationType;
  final int? admissionAcademicYearId;
  final String admissionYear;
  final String enrollmentAcademicYear;

  const Student({
    this.id,
    required this.name,
    required this.nis,
    this.nisn = '',
    required this.className,
    this.classId,
    required this.qrCode,
    this.gender = '',
    this.birthPlace = '',
    this.birthDate = '',
    this.address = '',
    this.phone = '',
    this.email = '',
    this.parentName = '',
    this.parentPhone = '',
    this.parentWhatsappOptIn = false,
    this.status = 'aktif',
    this.registrationType = 'Siswa Baru',
    this.admissionAcademicYearId,
    this.admissionYear = '',
    this.enrollmentAcademicYear = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'nis': nis,
      'nisn': nisn,
      'class_name': className,
      'class_id': classId,
      'qr_code': qrCode,
      'gender': gender,
      'birth_place': birthPlace,
      'birth_date': birthDate,
      'address': address,
      'phone': phone,
      'email': email,
      'parent_name': parentName,
      'parent_phone': parentPhone,
      'parent_whatsapp_opt_in': parentWhatsappOptIn,
      'status': status,
      'registration_type': registrationType,
      'admission_academic_year_id': admissionAcademicYearId,
      'admission_year': admissionYear,
      'enrollment_academic_year': enrollmentAcademicYear,
    };
  }

  factory Student.fromMap(Map<String, dynamic> map) {
    return Student(
      id: map['id'] as int?,
      name: map['name'] as String,
      nis: map['nis'] as String,
      nisn: map['nisn']?.toString() ?? '',
      className: map['class_name'] as String,
      classId: (map['class_id'] as num?)?.toInt(),
      qrCode: map['qr_code'] as String,
      gender: map['gender']?.toString() ?? '',
      birthPlace: map['birth_place']?.toString() ?? '',
      birthDate: map['birth_date']?.toString() ?? '',
      address: map['address']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      parentName: map['parent_name']?.toString() ?? '',
      parentPhone: map['parent_phone']?.toString() ?? '',
      parentWhatsappOptIn:
          map['parent_whatsapp_opt_in'] == true ||
          map['parent_whatsapp_opt_in'] == 1 ||
          map['parent_whatsapp_opt_in']?.toString().toLowerCase() == 'true',
      status: map['status']?.toString() ?? 'aktif',
      registrationType: map['registration_type']?.toString() ?? 'Siswa Baru',
      admissionAcademicYearId: (map['admission_academic_year_id'] as num?)
          ?.toInt(),
      admissionYear: map['admission_year']?.toString() ?? '',
      enrollmentAcademicYear: map['enrollment_academic_year']?.toString() ?? '',
    );
  }

  Student copyWith({
    int? id,
    String? name,
    String? nis,
    String? nisn,
    String? className,
    int? classId,
    String? qrCode,
    String? gender,
    String? birthPlace,
    String? birthDate,
    String? address,
    String? phone,
    String? email,
    String? parentName,
    String? parentPhone,
    bool? parentWhatsappOptIn,
    String? status,
    String? registrationType,
    int? admissionAcademicYearId,
    String? admissionYear,
    String? enrollmentAcademicYear,
  }) {
    return Student(
      id: id ?? this.id,
      name: name ?? this.name,
      nis: nis ?? this.nis,
      nisn: nisn ?? this.nisn,
      className: className ?? this.className,
      classId: classId ?? this.classId,
      qrCode: qrCode ?? this.qrCode,
      gender: gender ?? this.gender,
      birthPlace: birthPlace ?? this.birthPlace,
      birthDate: birthDate ?? this.birthDate,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      parentName: parentName ?? this.parentName,
      parentPhone: parentPhone ?? this.parentPhone,
      parentWhatsappOptIn: parentWhatsappOptIn ?? this.parentWhatsappOptIn,
      status: status ?? this.status,
      registrationType: registrationType ?? this.registrationType,
      admissionAcademicYearId:
          admissionAcademicYearId ?? this.admissionAcademicYearId,
      admissionYear: admissionYear ?? this.admissionYear,
      enrollmentAcademicYear:
          enrollmentAcademicYear ?? this.enrollmentAcademicYear,
    );
  }
}

class AcademicYear {
  final int id;
  final String name;
  final String startDate;
  final String endDate;
  final bool isActive;

  const AcademicYear({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.isActive,
  });

  factory AcademicYear.fromMap(Map<String, dynamic> map) {
    return AcademicYear(
      id: (map['id'] as num).toInt(),
      name: map['name']?.toString() ?? '',
      startDate: map['start_date']?.toString() ?? '',
      endDate: map['end_date']?.toString() ?? '',
      isActive: map['is_active'] == true,
    );
  }
}

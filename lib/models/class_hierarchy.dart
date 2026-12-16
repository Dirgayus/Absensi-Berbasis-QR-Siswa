class ClassLevel {
  final int id;
  final String name;
  final int? gradeNumber;
  final List<ClassMajor> majors;

  const ClassLevel({
    required this.id,
    required this.name,
    this.gradeNumber,
    this.majors = const [],
  });

  factory ClassLevel.fromMap(Map<String, dynamic> map) {
    return ClassLevel(
      id: (map['id'] as num).toInt(),
      name: map['name']?.toString() ?? '',
      gradeNumber: (map['grade_number'] as num?)?.toInt(),
      majors: (map['majors'] as List<dynamic>? ?? const [])
          .map((item) => ClassMajor.fromMap(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ClassMajor {
  final int id;
  final String name;
  final List<ClassRombel> rombels;

  const ClassMajor({
    required this.id,
    required this.name,
    this.rombels = const [],
  });

  factory ClassMajor.fromMap(Map<String, dynamic> map) {
    return ClassMajor(
      id: (map['id'] as num).toInt(),
      name: map['name']?.toString() ?? '',
      rombels: (map['rombels'] as List<dynamic>? ?? const [])
          .map((item) => ClassRombel.fromMap(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ClassRombel {
  final int id;
  final String name;
  final String schoolYear;
  final int? homeroomTeacherId;
  final String? homeroomTeacherName;

  const ClassRombel({
    required this.id,
    required this.name,
    required this.schoolYear,
    this.homeroomTeacherId,
    this.homeroomTeacherName,
  });

  factory ClassRombel.fromMap(Map<String, dynamic> map) {
    return ClassRombel(
      id: (map['id'] as num).toInt(),
      name: map['name']?.toString() ?? '',
      schoolYear: map['school_year']?.toString() ?? '',
      homeroomTeacherId: (map['homeroom_teacher_id'] as num?)?.toInt(),
      homeroomTeacherName: map['homeroom_teacher_name']?.toString(),
    );
  }
}

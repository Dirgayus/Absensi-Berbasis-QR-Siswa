class StudentEnrollment {
  final int studentId;
  final String studentName;
  final String nis;
  final String nisn;
  final int academicYearId;
  final String academicYear;
  final int? classId;
  final String className;
  final String gradeLevel;
  final String major;
  final String status;

  const StudentEnrollment({
    required this.studentId,
    required this.studentName,
    required this.nis,
    required this.nisn,
    required this.academicYearId,
    required this.academicYear,
    required this.classId,
    required this.className,
    required this.gradeLevel,
    required this.major,
    required this.status,
  });

  factory StudentEnrollment.fromMap(Map<String, dynamic> map) {
    return StudentEnrollment(
      studentId: (map['student_id'] as num).toInt(),
      studentName: map['student_name']?.toString() ?? '',
      nis: map['nis']?.toString() ?? '',
      nisn: map['nisn']?.toString() ?? '',
      academicYearId: (map['academic_year_id'] as num).toInt(),
      academicYear: map['academic_year']?.toString() ?? '',
      classId: (map['class_id'] as num?)?.toInt(),
      className: map['class_name']?.toString() ?? '',
      gradeLevel: map['grade_level']?.toString() ?? '',
      major: map['major']?.toString() ?? '',
      status: map['status']?.toString() ?? '',
    );
  }
}

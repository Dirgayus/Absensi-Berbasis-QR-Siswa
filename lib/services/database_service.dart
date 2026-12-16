import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'api_service.dart';
import '../models/attendance.dart';
import '../models/academic_year.dart';
import '../models/class_hierarchy.dart';
import '../models/student.dart';
import '../models/student_enrollment.dart';
import '../models/session.dart';
import '../models/schedule.dart';

class DatabaseService {
  DatabaseService._();

  static final DatabaseService instance = DatabaseService._();

  static const _dbName = 'absensi_qr.db';
  static const _dbVersion = 7;

  Database? _database;
  final StreamController<void> _dataChangesController =
      StreamController<void>.broadcast();
  final List<Student> _memoryStudents = [];
  final List<Attendance> _memoryAttendance = [];
  int _studentIdCounter = 1;
  int _attendanceIdCounter = 1;

  Stream<void> get dataChanges => _dataChangesController.stream;

  bool get _useApi => ApiService.instance.isConfigured;

  Future<void> init() async {
    if (kIsWeb) {
      return;
    }

    await database;
  }

  Future<Database> get database async {
    // Priority 2: Web gunakan in-memory
    if (kIsWeb) {
      throw UnsupportedError(
        'SQLite native tidak digunakan di web. Gunakan metode memory fallback.',
      );
    }

    if (_database != null) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, _dbName);

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE students (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            nis TEXT NOT NULL UNIQUE,
            nisn TEXT UNIQUE,
            class_name TEXT NOT NULL,
            class_id INTEGER,
            qr_code TEXT NOT NULL UNIQUE,
            gender TEXT,
            birth_place TEXT,
            birth_date TEXT,
            address TEXT,
            phone TEXT,
            email TEXT,
            parent_name TEXT,
            parent_phone TEXT,
            parent_whatsapp_opt_in INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL DEFAULT 'aktif',
            registration_type TEXT NOT NULL DEFAULT 'Siswa Baru',
            admission_academic_year_id INTEGER
          )
        ''');

        await db.execute('''
          CREATE TABLE attendance (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            student_id INTEGER NOT NULL,
            student_name TEXT NOT NULL,
            date TEXT NOT NULL,
            time TEXT NOT NULL,
            status TEXT NOT NULL,
            session_id INTEGER,
            notes TEXT,
            recorded_by INTEGER,
            FOREIGN KEY (student_id) REFERENCES students(id)
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE attendance ADD COLUMN session_id INTEGER',
          );
          await db.execute('ALTER TABLE attendance ADD COLUMN notes TEXT');
          await db.execute(
            'ALTER TABLE attendance ADD COLUMN recorded_by INTEGER',
          );
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE students ADD COLUMN parent_name TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN parent_phone TEXT');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE students ADD COLUMN gender TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN birth_place TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN birth_date TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN address TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN phone TEXT');
          await db.execute('ALTER TABLE students ADD COLUMN email TEXT');
        }
        if (oldVersion < 5) {
          await db.execute('ALTER TABLE students ADD COLUMN class_id INTEGER');
        }
        if (oldVersion < 6) {
          await db.execute('ALTER TABLE students ADD COLUMN nisn TEXT');
          await db.execute(
            "ALTER TABLE students ADD COLUMN status TEXT NOT NULL DEFAULT 'aktif'",
          );
          await db.execute(
            "ALTER TABLE students ADD COLUMN registration_type TEXT NOT NULL DEFAULT 'Siswa Baru'",
          );
          await db.execute(
            'ALTER TABLE students ADD COLUMN admission_academic_year_id INTEGER',
          );
          await db.execute(
            "CREATE UNIQUE INDEX IF NOT EXISTS uq_students_nisn_nonempty ON students(nisn) WHERE nisn IS NOT NULL AND TRIM(nisn) <> ''",
          );
        }
        if (oldVersion < 7) {
          await db.execute(
            'ALTER TABLE students ADD COLUMN parent_whatsapp_opt_in INTEGER NOT NULL DEFAULT 0',
          );
        }
      },
    );
  }

  Future<List<Student>> getStudents({String status = 'aktif'}) async {
    if (_useApi) {
      return ApiService.instance.getStudents(status: status);
    }

    if (kIsWeb) {
      final result =
          List<Student>.from(
              _memoryStudents,
            ) //pencarian siswa berdasarkan QR yang sudah dibuatkan
            ..removeWhere(
              (student) => status != 'all' && student.status != status,
            )
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
      return result;
    }

    final db = await database;
    final result = await db.query(
      'students',
      where: status == 'all' ? null : 'status = ?',
      whereArgs: status == 'all' ? null : [status],
      orderBy: 'name ASC',
    );
    return result.map(Student.fromMap).toList();
  }

  Future<Student?> findStudentByQr(String qrCode) async {
    final normalizedCode = qrCode.trim();

    if (_useApi) {
      return ApiService.instance.findStudentByQr(normalizedCode);
    }

    if (kIsWeb) {
      for (final student in _memoryStudents) {
        if (student.status == 'aktif' &&
            (student.qrCode == normalizedCode ||
                student.nis == normalizedCode)) {
          return student;
        }
      }
      return null;
    }

    final db = await database;
    final result = await db.query(
      'students',
      where: '(qr_code = ? OR nis = ?) AND status = ?',
      whereArgs: [normalizedCode, normalizedCode, 'aktif'],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return Student.fromMap(result.first);
  }

  Future<int> insertStudent(Student student) async {
    if (_useApi) {
      final id = await ApiService.instance.insertStudent(student);
      _dataChangesController.add(null);
      return id;
    }

    if (kIsWeb) {
      final nisExists = _memoryStudents.any((item) => item.nis == student.nis);
      final nisnExists =
          student.nisn.isNotEmpty &&
          _memoryStudents.any((item) => item.nisn == student.nisn);
      final qrExists = _memoryStudents.any(
        (item) => item.qrCode == student.qrCode,
      );
      if (nisExists || nisnExists || qrExists) {
        throw StateError('Duplicate student');
      }

      final newStudent = student.copyWith(id: _studentIdCounter++);
      _memoryStudents.add(newStudent);
      _dataChangesController.add(null);
      return newStudent.id ?? 0;
    }

    final db = await database; // Priority 3: Default gunakan SQLite
    final id = await db.insert('students', _studentToLocalMap(student));
    _dataChangesController.add(null);
    return id;
  }

  Future<int> updateStudent(Student student) async {
    if (_useApi) {
      final result = await ApiService.instance.updateStudent(student);
      _dataChangesController.add(null);
      return result;
    }

    if (kIsWeb) {
      final index = _memoryStudents.indexWhere((item) => item.id == student.id);
      if (index == -1) {
        return 0;
      }

      _memoryStudents[index] = student;
      _dataChangesController.add(null);
      return 1;
    }

    final db = await database;
    final result = await db.update(
      'students',
      _studentToLocalMap(student),
      where: 'id = ?',
      whereArgs: [student.id],
    );
    _dataChangesController.add(null);
    return result;
  } //untuk simpan absensi.

  Map<String, dynamic> _studentToLocalMap(Student student) {
    final values = student.toMap();
    values['parent_whatsapp_opt_in'] = student.parentWhatsappOptIn ? 1 : 0;
    return values;
  }

  Future<void> updateStudentStatus({
    required int id,
    required String status,
  }) async {
    if (_useApi) {
      await ApiService.instance.updateStudentStatus(id: id, status: status);
      _dataChangesController.add(null);
      return;
    }

    if (kIsWeb) {
      final index = _memoryStudents.indexWhere((item) => item.id == id);
      if (index == -1) throw StateError('Siswa tidak ditemukan.');
      _memoryStudents[index] = _memoryStudents[index].copyWith(status: status);
      _dataChangesController.add(null);
      return;
    }

    final db = await database;
    final count = await db.update(
      'students',
      {'status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Siswa tidak ditemukan.');
    _dataChangesController.add(null);
  }

  Future<int> deleteStudent(int id) async {
    if (_useApi) {
      final result = await ApiService.instance.deleteStudent(id);
      _dataChangesController.add(null);
      return result;
    }

    if (kIsWeb) {
      final index = _memoryStudents.indexWhere((item) => item.id == id);
      if (index == -1) return 0;
      _memoryStudents[index] = _memoryStudents[index].copyWith(
        status: 'nonaktif',
      );
      _dataChangesController.add(null);
      return 1;
    }

    final db = await database;
    final result = await db.update(
      'students',
      {'status': 'nonaktif'},
      where: 'id = ? AND status = ?',
      whereArgs: [id, 'aktif'],
    );
    _dataChangesController.add(null);
    return result;
  }

  Future<bool> hasAttendanceToday(int studentId, String date) async {
    if (_useApi) {
      return ApiService.instance.hasAttendanceToday(studentId, date);
    }

    if (kIsWeb) {
      return _memoryAttendance.any(
        (item) => item.studentId == studentId && item.date == date,
      );
    }

    final db = await database;
    final result = await db.query(
      'attendance',
      where: 'student_id = ? AND date = ?',
      whereArgs: [studentId, date],
      limit: 1,
    );

    return result.isNotEmpty;
  }

  Future<bool> hasAttendanceForSession(int studentId, int sessionId) async {
    if (_useApi) {
      return ApiService.instance.hasAttendanceForSession(studentId, sessionId);
    }
    if (kIsWeb) {
      return _memoryAttendance.any(
        (item) => item.studentId == studentId && item.sessionId == sessionId,
      );
    }
    final db = await database;
    final result = await db.query(
      'attendance',
      where: 'student_id = ? AND session_id = ?',
      whereArgs: [studentId, sessionId],
      limit: 1,
    );
    return result.isNotEmpty;
  }

  Future<List<AttendanceSession>> getSessions({String? date}) async {
    if (!_useApi) {
      return const [];
    }

    return ApiService.instance.getSessions(date: date);
  }

  Future<List<SchoolClass>> getClasses({
    int? academicYearId,
    bool includeInactive = false,
  }) async {
    if (!_useApi) return const [];
    return ApiService.instance.getClasses(
      academicYearId: academicYearId,
      includeInactive: includeInactive,
    );
  }

  Future<List<AcademicYear>> getAcademicYears() async {
    if (!_useApi) {
      throw StateError('Daftar tahun ajaran membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getAcademicYears();
  }

  Future<AcademicYear> createNextAcademicYear({
    required int sourceYearId,
  }) async {
    if (!_useApi) {
      throw StateError('Tahun ajaran membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.createNextAcademicYear(
      sourceYearId: sourceYearId,
    );
  }

  Future<List<Student>> getAlumni() async {
    if (!_useApi) {
      return getStudents(status: 'lulus');
    }
    return ApiService.instance.getAlumni();
  }

  Future<List<StudentEnrollment>> getStudentEnrollments({
    required int academicYearId,
    int? classId,
    String? major,
  }) async {
    if (!_useApi) {
      throw StateError('Riwayat penempatan membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getStudentEnrollments(
      academicYearId: academicYearId,
      classId: classId,
      major: major,
    );
  }

  Future<List<StudentEnrollment>> getStudentClassHistory(int studentId) async {
    if (!_useApi) {
      throw StateError('Riwayat kelas membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getStudentClassHistory(studentId);
  }

  Future<Map<String, dynamic>> previewClassPromotion(
    Map<String, dynamic> request,
  ) async {
    if (!_useApi) {
      throw StateError('Kenaikan kelas membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.previewClassPromotion(request);
  }

  Future<Map<String, dynamic>> commitClassPromotion(
    Map<String, dynamic> request,
  ) async {
    if (!_useApi) {
      throw StateError('Kenaikan kelas membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.commitClassPromotion(request);
  }

  Future<List<ClassLevel>> getClassHierarchy() async {
    if (!_useApi) {
      throw StateError('Hierarki kelas membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getClassHierarchy();
  }

  Future<void> createClassLevel({
    required String name,
    required int gradeNumber,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan tingkat kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.createClassLevel(
      name: name,
      gradeNumber: gradeNumber,
    );
  }

  Future<void> updateClassLevel({
    required int id,
    required String name,
    required int gradeNumber,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan tingkat kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.updateClassLevel(
      id: id,
      name: name,
      gradeNumber: gradeNumber,
    );
  }

  Future<void> deleteClassLevel(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan tingkat kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteClassLevel(id);
  }

  Future<void> createMajor({
    required int classLevelId,
    required String name,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan jurusan membutuhkan koneksi API.');
    }
    await ApiService.instance.createMajor(
      classLevelId: classLevelId,
      name: name,
    );
  }

  Future<void> updateMajor({required int id, required String name}) async {
    if (!_useApi) {
      throw StateError('Pengelolaan jurusan membutuhkan koneksi API.');
    }
    await ApiService.instance.updateMajor(id: id, name: name);
  }

  Future<void> deleteMajor(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan jurusan membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteMajor(id);
  }

  Future<int> createRombel({required int majorId, required String name}) async {
    if (!_useApi) {
      throw StateError('Pengelolaan rombel membutuhkan koneksi API.');
    }
    final id = await ApiService.instance.createRombel(
      majorId: majorId,
      name: name,
    );
    _dataChangesController.add(null);
    return id;
  }

  Future<void> updateRombel({required int id, required String name}) async {
    if (!_useApi) {
      throw StateError('Pengelolaan rombel membutuhkan koneksi API.');
    }
    await ApiService.instance.updateRombel(id: id, name: name);
    _dataChangesController.add(null);
  }

  Future<void> deleteRombel(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan rombel membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteRombel(id);
  }

  Future<void> createClass({
    required String name,
    required String gradeLevel,
    required String major,
    required String schoolYear,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan kelas membutuhkan koneksi ke API cloud.');
    }

    await ApiService.instance.createClass(
      name: name,
      gradeLevel: gradeLevel,
      major: major,
      schoolYear: schoolYear,
    );
  }

  Future<void> updateClass({
    required int id,
    required String name,
    required String gradeLevel,
    required String major,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.updateClass(
      id: id,
      name: name,
      gradeLevel: gradeLevel,
      major: major,
    );
  }

  Future<void> deleteClass(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteClass(id);
  }

  Future<void> assignHomeroomTeacher({
    required int classId,
    required int? teacherId,
    bool confirmMultiple = false,
  }) async {
    if (!_useApi) {
      throw StateError('Penugasan wali kelas membutuhkan koneksi API.');
    }
    await ApiService.instance.assignHomeroomTeacher(
      classId: classId,
      teacherId: teacherId,
      confirmMultiple: confirmMultiple,
    );
  }

  Future<Map<String, dynamic>> validateStudentImport(
    List<Map<String, dynamic>> rows,
  ) async {
    if (!_useApi) {
      throw StateError('Import siswa membutuhkan koneksi API.');
    }
    return ApiService.instance.validateStudentImport(rows);
  }

  Future<Map<String, dynamic>> confirmStudentImport(
    List<Map<String, dynamic>> rows,
  ) async {
    if (!_useApi) {
      throw StateError('Import siswa membutuhkan koneksi API.');
    }
    return ApiService.instance.confirmStudentImport(rows);
  }

  Future<void> createUser({
    required String name,
    required String username,
    required String password,
    required String role,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan akun membutuhkan koneksi ke API cloud.');
    }
    await ApiService.instance.createUser(
      name: name,
      username: username,
      password: password,
      role: role,
    );
  }

  Future<List<Map<String, dynamic>>> getUsers() async {
    if (!_useApi) {
      throw StateError('Daftar akun membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getUsers();
  }

  Future<List<Subject>> getSubjects() async {
    if (!_useApi) return const [];
    return ApiService.instance.getSubjects();
  }

  Future<void> createSubject({
    required String code,
    required String name,
  }) async {
    if (!_useApi) {
      throw StateError(
        'Pengelolaan mata pelajaran membutuhkan koneksi ke API cloud.',
      );
    }
    await ApiService.instance.createSubject(code: code, name: name);
  }

  Future<void> updateSubject({
    required int id,
    required String code,
    required String name,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan mata pelajaran membutuhkan koneksi API.');
    }
    await ApiService.instance.updateSubject(id: id, code: code, name: name);
  }

  Future<void> deleteSubject(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan mata pelajaran membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteSubject(id);
  }

  Future<List<Teacher>> getTeachers() async {
    if (!_useApi) return const [];
    return ApiService.instance.getTeachers();
  }

  Future<List<Teacher>> getTeacherDirectory() async {
    if (!_useApi) {
      throw StateError('Data guru membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getTeacherDirectory();
  }

  Future<List<Map<String, dynamic>>> getAvailableTeacherAccounts() async {
    if (!_useApi) {
      throw StateError('Pengelolaan guru membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.getAvailableTeacherAccounts();
  }

  Future<void> createTeacher({
    required String name,
    String? teacherNumber,
    String? email,
    String? phone,
    String? address,
    String? username,
    String? password,
    bool isActive = true,
    int? userId,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan guru membutuhkan koneksi ke API cloud.');
    }
    await ApiService.instance.createTeacher(
      name: name,
      teacherNumber: teacherNumber,
      email: email,
      phone: phone,
      address: address,
      username: username,
      password: password,
      isActive: isActive,
      userId: userId,
    );
  }

  Future<void> updateTeacher({
    required int id,
    required String name,
    required String teacherNumber,
    required String email,
    required String phone,
    required String address,
    required bool isActive,
    String? username,
    String? password,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan guru membutuhkan koneksi API.');
    }
    await ApiService.instance.updateTeacher(
      id: id,
      name: name,
      teacherNumber: teacherNumber,
      email: email,
      phone: phone,
      address: address,
      isActive: isActive,
      username: username,
      password: password,
    );
  }

  Future<void> deleteTeacher(int id) async {
    if (!_useApi) {
      throw StateError('Pengelolaan guru membutuhkan koneksi API.');
    }
    await ApiService.instance.deleteTeacher(id);
  }

  Future<Map<String, dynamic>> validateTeacherImport(
    List<Map<String, dynamic>> rows,
  ) async {
    if (!_useApi) {
      throw StateError('Import guru membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.validateTeacherImport(rows);
  }

  Future<Map<String, dynamic>> confirmTeacherImport(
    List<Map<String, dynamic>> rows,
  ) async {
    if (!_useApi) {
      throw StateError('Import guru membutuhkan koneksi ke API cloud.');
    }
    return ApiService.instance.confirmTeacherImport(rows);
  }

  Future<List<Schedule>> getSchedules() async {
    if (!_useApi) return const [];
    return ApiService.instance.getSchedules();
  }

  Future<void> createSchedule({
    required int classId,
    required int subjectId,
    required int teacherId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    required int lateAfterMinutes,
    required String schoolYear,
  }) async {
    if (!_useApi) {
      throw StateError('Pengelolaan jadwal membutuhkan koneksi ke API cloud.');
    }
    await ApiService.instance.createSchedule(
      classId: classId,
      subjectId: subjectId,
      teacherId: teacherId,
      dayOfWeek: dayOfWeek,
      startTime: startTime,
      endTime: endTime,
      lateAfterMinutes: lateAfterMinutes,
      schoolYear: schoolYear,
    );
  }

  Future<void> updateSessionStatus({
    required int sessionId,
    required String status,
    int? userId,
  }) async {
    if (!_useApi) {
      throw StateError('Sesi pembelajaran membutuhkan koneksi ke API cloud.');
    }
    await ApiService.instance.updateSessionStatus(
      sessionId: sessionId,
      status: status,
      userId: userId,
    );
    _dataChangesController.add(null);
  }

  Future<int> insertAttendance(Attendance attendance) async {
    if (_useApi) {
      final id = await ApiService.instance.insertAttendance(attendance);
      _dataChangesController.add(null);
      return id;
    }

    if (kIsWeb) {
      final newAttendance = Attendance(
        id: _attendanceIdCounter++,
        studentId: attendance.studentId,
        studentName: attendance.studentName,
        date: attendance.date,
        time: attendance.time,
        status: attendance.status,
      );
      _memoryAttendance.add(newAttendance);
      _dataChangesController.add(null);
      return newAttendance.id ?? 0;
    }

    final db = await database;
    final id = await db.insert('attendance', attendance.toMap());
    _dataChangesController.add(null);
    return id;
  }

  Future<List<Attendance>> getAttendance({String? date}) async {
    if (_useApi) {
      return ApiService.instance.getAttendance(date: date);
    }

    if (kIsWeb) {
      final result = date == null
          ? List<Attendance>.from(_memoryAttendance)
          : _memoryAttendance.where((item) => item.date == date).toList();
      result.sort((a, b) {
        final dateCompare = b.date.compareTo(a.date);
        if (dateCompare != 0) {
          return dateCompare;
        }
        return b.time.compareTo(a.time);
      });
      return result;
    }

    final db = await database;

    final result = await db.query(
      'attendance',
      where: date == null ? null : 'date = ?',
      whereArgs: date == null ? null : [date],
      orderBy: 'date DESC, time DESC',
    );

    return result.map(Attendance.fromMap).toList();
  }

  Future<List<Student>> getAttendanceRoster(String date) async {
    if (!_useApi) return getStudents();
    return ApiService.instance.getAttendanceRoster(date);
  }

  Future<int> updateAttendance(Attendance attendance) async {
    if (_useApi) {
      final result = await ApiService.instance.updateAttendance(attendance);
      _dataChangesController.add(null);
      return result;
    }

    if (kIsWeb) {
      final index = _memoryAttendance.indexWhere(
        (item) => item.id == attendance.id,
      );
      if (index == -1) return 0;
      _memoryAttendance[index] = attendance;
      _dataChangesController.add(null);
      return 1;
    }

    final db = await database;
    final result = await db.update(
      'attendance',
      attendance.toMap(),
      where: 'id = ?',
      whereArgs: [attendance.id],
    );
    _dataChangesController.add(null);
    return result;
  }
}

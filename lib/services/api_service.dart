import 'dart:convert';
import 'dart:async';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/academic_year.dart';
import '../models/attendance.dart';
import '../models/class_hierarchy.dart';
import '../models/student.dart';
import '../models/student_enrollment.dart';
import '../models/session.dart';
import '../models/schedule.dart';

class ApiService {
  ApiService._();

  static final ApiService instance = ApiService._();

  bool get isConfigured => AppConfig.useApi;
  String? _token;

  void setToken(String? token) {
    _token = token;
  }

  Map<String, String> _headers({bool json = false}) {
    final headers = <String, String>{
      if (json) 'Content-Type': 'application/json',
    };
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final base = AppConfig.apiBaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    return Uri.parse('$base$path').replace(queryParameters: queryParameters);
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      _uri('/auth/login'),
      headers: _headers(json: true),
      body: jsonEncode({'username': username, 'password': password}),
    );
    if (response.statusCode != 200) {
      throw Exception('Login cloud gagal: ${response.statusCode}');
    }
    final payload = _decodeObject(response.body);
    final token = payload['token']?.toString();
    if (token == null || token.isEmpty) {
      throw StateError('Respons login cloud tidak memiliki token.');
    }
    setToken(token);
    return payload;
  }

  Future<String> sendAiChat({
    required String message,
    required List<Map<String, String>> history,
  }) async {
    final http.Response response;
    try {
      response = await http
          .post(
            _uri('/ai/chat'),
            headers: _headers(json: true),
            body: jsonEncode({'message': message, 'history': history}),
          )
          .timeout(const Duration(seconds: 50));
    } on TimeoutException {
      throw Exception('Permintaan AI melewati batas waktu. Silakan coba lagi.');
    } on http.ClientException {
      throw Exception(
        'Tidak dapat terhubung ke backend. Periksa koneksi dan server.',
      );
    } catch (_) {
      throw Exception('Tidak dapat mengirim pesan ke backend.');
    }

    Map<String, dynamic> payload;
    try {
      payload = _decodeObject(response.body);
    } catch (_) {
      throw Exception('Respons backend tidak valid (${response.statusCode}).');
    }
    if (response.statusCode == 401) {
      throw Exception('Sesi autentikasi berakhir. Silakan login kembali.');
    }
    if (response.statusCode != 200) {
      final message = payload['message']?.toString();
      if (response.statusCode == 503 &&
          message == 'Layanan AI belum dikonfigurasi pada server.') {
        throw Exception(
          'Chat AI belum aktif. Atur GEMINI_API_KEY pada backend/.env untuk '
          'server lokal, atau di environment Vercel lalu deploy backend terbaru.',
        );
      }
      throw Exception(
        message ??
            'AI Assistant gagal digunakan (${response.statusCode}).',
      );
    }

    final answer = payload['answer']?.toString().trim();
    if (answer == null || answer.isEmpty) {
      throw StateError('Respons AI Assistant kosong.');
    }
    return answer;
  }

  Future<void> createUser({
    required String name,
    required String username,
    required String password,
    required String role,
  }) async {
    final response = await http.post(
      _uri('/users'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': name,
        'username': username,
        'password': password,
        'role': role,
      }),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal membuat akun: ${response.statusCode}',
      );
    }
  }

  Future<void> registerTeacher({
    required String username,
    required String password,
  }) async {
    final response = await http.post(
      _uri('/auth/register'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': username.trim(),
        'username': username.trim(),
        'password': password,
      }),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mendaftarkan akun: ${response.statusCode}',
      );
    }
  }

  Future<List<Map<String, dynamic>>> getUsers() async {
    final response = await http.get(_uri('/users'), headers: _headers());
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat akun: ${response.statusCode}',
      );
    }
    return _decodeList(response.body);
  }

  Map<String, dynamic> _decodeObject(String body) {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return Map<String, dynamic>.from(decoded as Map);
  }

  List<Map<String, dynamic>> _decodeList(String body) {
    final decoded = jsonDecode(body);
    if (decoded is List) {
      return decoded
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    }
    return const [];
  }

  Future<List<Student>> getStudents({
    String status = 'aktif',
    String? search,
    int? classId,
    String? gradeLevel,
    String? major,
    int? academicYearId,
  }) async {
    final query = <String, String>{'status': status};
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (classId != null) query['class_id'] = '$classId';
    if (gradeLevel != null) query['grade_level'] = gradeLevel;
    if (major != null) query['major'] = major;
    if (academicYearId != null) {
      query['academic_year_id'] = '$academicYearId';
    }
    final response = await http.get(
      _uri('/students', query),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat siswa: ${response.statusCode}',
      );
    }

    return _decodeList(response.body).map(Student.fromMap).toList();
  }

  Future<Student?> findStudentByQr(String qrCode) async {
    final response = await http.get(
      _uri('/students/lookup', {'qr': qrCode.trim()}),
      headers: _headers(),
    );

    if (response.statusCode == 404) {
      return null;
    }

    if (response.statusCode != 200) {
      throw Exception('Gagal mencari siswa: ${response.statusCode}');
    }

    return Student.fromMap(_decodeObject(response.body));
  }

  Future<int> insertStudent(Student student) async {
    final response = await http.post(
      _uri('/students'),
      headers: _headers(json: true),
      body: jsonEncode(student.toMap()),
    );

    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menambah siswa: ${response.statusCode}',
      );
    }

    final payload = _decodeObject(response.body);
    return payload['id'] as int? ?? 0;
  }

  Future<int> updateStudent(Student student) async {
    final id = student.id;
    if (id == null) {
      throw ArgumentError('Student id is required');
    }

    final response = await http.put(
      _uri('/students/$id'),
      headers: _headers(json: true),
      body: jsonEncode(student.toMap()),
    );

    if (response.statusCode != 200) {
      throw Exception('Gagal mengubah siswa: ${response.statusCode}');
    }

    return 1;
  }

  Future<int> deleteStudent(int id) async {
    final response = await http.delete(
      _uri('/students/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal menghapus siswa: ${response.statusCode}');
    }

    return 1;
  }

  Future<void> updateStudentStatus({
    required int id,
    required String status,
  }) async {
    final response = await http.patch(
      _uri('/students/$id/status'),
      headers: _headers(json: true),
      body: jsonEncode({'status': status}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah status siswa: ${response.statusCode}',
      );
    }
  }

  Future<List<StudentEnrollment>> getStudentClassHistory(int studentId) async {
    final response = await http.get(
      _uri('/students/$studentId/class-history'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat riwayat kelas: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(StudentEnrollment.fromMap).toList();
  }

  Future<List<Student>> getAlumni() async {
    final response = await http.get(_uri('/alumni'), headers: _headers());
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat alumni: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(Student.fromMap).toList();
  }

  Future<List<AcademicYear>> getAcademicYears() async {
    final response = await http.get(
      _uri('/academic-years'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat tahun ajaran: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(AcademicYear.fromMap).toList();
  }

  Future<AcademicYear> createNextAcademicYear({
    required int sourceYearId,
  }) async {
    final response = await http.post(
      _uri('/academic-years/next'),
      headers: _headers(json: true),
      body: jsonEncode({'source_year_id': sourceYearId}),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 201) {
      final message = payload['message']?.toString();
      throw Exception(
        '${message ?? 'Gagal menyiapkan tahun ajaran'} '
        '(HTTP ${response.statusCode})',
      );
    }
    return AcademicYear.fromMap(payload);
  }

  Future<List<StudentEnrollment>> getStudentEnrollments({
    required int academicYearId,
    int? classId,
    String? major,
  }) async {
    final query = <String, String>{'academic_year_id': '$academicYearId'};
    if (classId != null) query['class_id'] = '$classId';
    if (major != null) query['major'] = major;
    final response = await http.get(
      _uri('/student-enrollments', query),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat penempatan siswa: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(StudentEnrollment.fromMap).toList();
  }

  Future<Map<String, dynamic>> previewClassPromotion(
    Map<String, dynamic> request,
  ) async {
    final response = await http.post(
      _uri('/class-promotions/preview'),
      headers: _headers(json: true),
      body: jsonEncode(request),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 200) {
      throw Exception(
        payload['message']?.toString() ??
            'Gagal meninjau kenaikan kelas: ${response.statusCode}',
      );
    }
    return payload;
  }

  Future<Map<String, dynamic>> commitClassPromotion(
    Map<String, dynamic> request,
  ) async {
    final response = await http.post(
      _uri('/class-promotions/commit'),
      headers: _headers(json: true),
      body: jsonEncode(request),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 201) {
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memproses kenaikan kelas: ${response.statusCode}',
      );
    }
    return payload;
  }

  Future<bool> hasAttendanceToday(int studentId, String date) async {
    final response = await http.get(
      _uri('/attendance/exists', {
        'studentId': studentId.toString(),
        'date': date,
      }),
      headers: _headers(),
    );

    if (response.statusCode != 200) {
      throw Exception('Gagal cek absensi: ${response.statusCode}');
    }

    final payload = _decodeObject(response.body);
    return payload['exists'] == true;
  }

  Future<bool> hasAttendanceForSession(int studentId, int sessionId) async {
    final response = await http.get(
      _uri('/attendance/exists', {
        'studentId': studentId.toString(),
        'sessionId': sessionId.toString(),
      }),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal cek absensi sesi: ${response.statusCode}');
    }
    return _decodeObject(response.body)['exists'] == true;
  }

  Future<List<AttendanceSession>> getSessions({String? date}) async {
    final query = <String, String>{};
    if (date != null) query['date'] = date;
    final response = await http.get(
      _uri('/sessions', query.isEmpty ? null : query),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat sesi: ${response.statusCode}');
    }

    return _decodeList(response.body).map(AttendanceSession.fromMap).toList();
  }

  Future<List<SchoolClass>> getClasses({
    int? academicYearId,
    bool includeInactive = false,
  }) async {
    final query = <String, String>{};
    if (academicYearId != null) {
      query['academic_year_id'] = '$academicYearId';
    }
    if (includeInactive) query['include_inactive'] = 'true';
    final response = await http.get(
      _uri('/classes', query.isEmpty ? null : query),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat kelas: ${response.statusCode}');
    }

    return _decodeList(response.body).map(SchoolClass.fromMap).toList();
  }

  Future<List<ClassLevel>> getClassHierarchy() async {
    final response = await http.get(
      _uri('/class-hierarchy'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat hierarki kelas: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(ClassLevel.fromMap).toList();
  }

  Future<void> createClassLevel({
    required String name,
    required int gradeNumber,
  }) async {
    final response = await http.post(
      _uri('/class-levels'),
      headers: _headers(json: true),
      body: jsonEncode({'name': name, 'grade_number': gradeNumber}),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menambah tingkat kelas: ${response.statusCode}',
      );
    }
  }

  Future<void> updateClassLevel({
    required int id,
    required String name,
    required int gradeNumber,
  }) async {
    final response = await http.put(
      _uri('/class-levels/$id'),
      headers: _headers(json: true),
      body: jsonEncode({'name': name, 'grade_number': gradeNumber}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah tingkat kelas: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteClassLevel(int id) async {
    final response = await http.delete(
      _uri('/class-levels/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus tingkat kelas: ${response.statusCode}',
      );
    }
  }

  Future<void> createMajor({
    required int classLevelId,
    required String name,
  }) async {
    final response = await http.post(
      _uri('/majors'),
      headers: _headers(json: true),
      body: jsonEncode({'class_level_id': classLevelId, 'name': name}),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menambah jurusan: ${response.statusCode}',
      );
    }
  }

  Future<void> updateMajor({required int id, required String name}) async {
    final response = await http.put(
      _uri('/majors/$id'),
      headers: _headers(json: true),
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah jurusan: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteMajor(int id) async {
    final response = await http.delete(
      _uri('/majors/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus jurusan: ${response.statusCode}',
      );
    }
  }

  Future<int> createRombel({required int majorId, required String name}) async {
    final response = await http.post(
      _uri('/class-rombels'),
      headers: _headers(json: true),
      body: jsonEncode({'major_id': majorId, 'name': name}),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 201) {
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menambah rombel: ${response.statusCode}',
      );
    }
    return (payload['id'] as num).toInt();
  }

  Future<void> updateRombel({required int id, required String name}) async {
    final response = await http.put(
      _uri('/class-rombels/$id'),
      headers: _headers(json: true),
      body: jsonEncode({'name': name}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah rombel: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteRombel(int id) async {
    final response = await http.delete(
      _uri('/class-rombels/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus rombel: ${response.statusCode}',
      );
    }
  }

  Future<void> createClass({
    required String name,
    required String gradeLevel,
    required String major,
    required String schoolYear,
  }) async {
    final response = await http.post(
      _uri('/classes'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': name,
        'grade_level': gradeLevel,
        'major': major,
        'school_year': schoolYear,
      }),
    );
    if (response.statusCode != 201) {
      throw Exception('Gagal membuat kelas: ${response.statusCode}');
    }
  }

  Future<void> updateClass({
    required int id,
    required String name,
    required String gradeLevel,
    required String major,
  }) async {
    final response = await http.put(
      _uri('/classes/$id'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': name,
        'grade_level': gradeLevel,
        'major': major,
      }),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah kelas: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteClass(int id) async {
    final response = await http.delete(
      _uri('/classes/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus kelas: ${response.statusCode}',
      );
    }
  }

  Future<void> assignHomeroomTeacher({
    required int classId,
    required int? teacherId,
    bool confirmMultiple = false,
  }) async {
    final response = await http.put(
      _uri('/classes/$classId/homeroom-teacher'),
      headers: _headers(json: true),
      body: jsonEncode({
        'teacher_id': teacherId,
        'confirm_multiple': confirmMultiple,
      }),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      if (response.statusCode == 409 &&
          payload['requires_confirmation'] == true) {
        final classes = (payload['classes'] as List<dynamic>? ?? const [])
            .map((item) => item.toString())
            .toList();
        throw HomeroomAssignmentConfirmationRequired(classes);
      }
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menyimpan wali kelas: ${response.statusCode}',
      );
    }
  }

  Future<Map<String, dynamic>> validateStudentImport(
    List<Map<String, dynamic>> rows,
  ) async {
    final response = await http.post(
      _uri('/students/import/validate'),
      headers: _headers(json: true),
      body: jsonEncode({'rows': rows}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memvalidasi data siswa: ${response.statusCode}',
      );
    }
    return _decodeObject(response.body);
  }

  Future<Map<String, dynamic>> confirmStudentImport(
    List<Map<String, dynamic>> rows,
  ) async {
    final response = await http.post(
      _uri('/students/import/confirm'),
      headers: _headers(json: true),
      body: jsonEncode({'rows': rows}),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 201) {
      throw StudentImportConfirmationException(
        payload['message']?.toString() ??
            'Gagal mengimpor data siswa: ${response.statusCode}',
        payload,
      );
    }
    return payload;
  }

  Future<List<Subject>> getSubjects() async {
    final response = await http.get(_uri('/subjects'), headers: _headers());
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat mata pelajaran: ${response.statusCode}');
    }
    return _decodeList(response.body).map(Subject.fromMap).toList();
  }

  Future<void> createSubject({
    required String code,
    required String name,
  }) async {
    final response = await http.post(
      _uri('/subjects'),
      headers: _headers(json: true),
      body: jsonEncode({'code': code, 'name': name}),
    );
    if (response.statusCode != 201) {
      throw Exception('Gagal membuat mata pelajaran: ${response.statusCode}');
    }
  }

  Future<void> updateSubject({
    required int id,
    required String code,
    required String name,
  }) async {
    final response = await http.put(
      _uri('/subjects/$id'),
      headers: _headers(json: true),
      body: jsonEncode({'code': code, 'name': name}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah mata pelajaran: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteSubject(int id) async {
    final response = await http.delete(
      _uri('/subjects/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus mata pelajaran: ${response.statusCode}',
      );
    }
  }

  Future<List<Teacher>> getTeachers() async {
    final response = await http.get(_uri('/teachers'), headers: _headers());
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat guru: ${response.statusCode}');
    }
    return _decodeList(response.body).map(Teacher.fromMap).toList();
  }

  Future<List<Teacher>> getTeacherDirectory() async {
    final response = await http.get(
      _uri('/teachers', {'include_inactive': 'true'}),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat data guru: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(Teacher.fromMap).toList();
  }

  Future<List<Map<String, dynamic>>> getAvailableTeacherAccounts() async {
    final response = await http.get(
      _uri('/teacher-accounts'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      throw Exception(
        'Gagal memuat akun guru yang belum ditautkan: ${response.statusCode}',
      );
    }
    return _decodeList(response.body);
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
    final response = await http.post(
      _uri('/teachers'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': name,
        'teacher_number': teacherNumber,
        'email': email,
        'phone': phone,
        'address': address,
        'username': username,
        'password': password,
        'is_active': isActive,
        'user_id': userId,
      }),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal membuat data guru: ${response.statusCode}',
      );
    }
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
    final response = await http.put(
      _uri('/teachers/$id'),
      headers: _headers(json: true),
      body: jsonEncode({
        'name': name,
        'teacher_number': teacherNumber,
        'email': email,
        'phone': phone,
        'address': address,
        'is_active': isActive,
        if (username != null) 'username': username,
        if (password != null) 'password': password,
      }),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah guru: ${response.statusCode}',
      );
    }
  }

  Future<void> deleteTeacher(int id) async {
    final response = await http.delete(
      _uri('/teachers/$id'),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal menghapus guru: ${response.statusCode}',
      );
    }
  }

  Future<Map<String, dynamic>> validateTeacherImport(
    List<Map<String, dynamic>> rows,
  ) async {
    final response = await http.post(
      _uri('/teachers/import/validate'),
      headers: _headers(json: true),
      body: jsonEncode({'rows': rows}),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 200) {
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memvalidasi data guru: ${response.statusCode}',
      );
    }
    return payload;
  }

  Future<Map<String, dynamic>> confirmTeacherImport(
    List<Map<String, dynamic>> rows,
  ) async {
    final response = await http.post(
      _uri('/teachers/import/confirm'),
      headers: _headers(json: true),
      body: jsonEncode({'rows': rows}),
    );
    final payload = _decodeObject(response.body);
    if (response.statusCode != 201) {
      throw TeacherImportConfirmationException(
        payload['message']?.toString() ??
            'Gagal mengimpor data guru: ${response.statusCode}',
        payload,
      );
    }
    return payload;
  }

  Future<List<Schedule>> getSchedules() async {
    final response = await http.get(_uri('/schedules'), headers: _headers());
    if (response.statusCode != 200) {
      throw Exception('Gagal memuat jadwal: ${response.statusCode}');
    }
    return _decodeList(response.body).map(Schedule.fromMap).toList();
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
    final response = await http.post(
      _uri('/schedules'),
      headers: _headers(json: true),
      body: jsonEncode({
        'class_id': classId,
        'subject_id': subjectId,
        'teacher_id': teacherId,
        'day_of_week': dayOfWeek,
        'start_time': startTime,
        'end_time': endTime,
        'late_after_minutes': lateAfterMinutes,
        'school_year': schoolYear,
      }),
    );
    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal membuat jadwal: ${response.statusCode}',
      );
    }
  }

  Future<void> updateSessionStatus({
    required int sessionId,
    required String status,
    int? userId,
  }) async {
    final response = await http.patch(
      _uri('/sessions/$sessionId/status'),
      headers: _headers(json: true),
      body: jsonEncode({'status': status, 'user_id': userId}),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal mengubah status sesi: ${response.statusCode}',
      );
    }
  }

  Future<int> insertAttendance(Attendance attendance) async {
    final response = await http.post(
      _uri('/attendance'),
      headers: _headers(json: true),
      body: jsonEncode(attendance.toMap()),
    );

    if (response.statusCode != 201) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal simpan absensi: ${response.statusCode}',
      );
    }

    final payload = _decodeObject(response.body);
    return payload['id'] as int? ?? 0;
  }

  Future<int> updateAttendance(Attendance attendance) async {
    final id = attendance.id;
    if (id == null) {
      throw ArgumentError('Attendance id is required');
    }

    final response = await http.put(
      _uri('/attendance/$id'),
      headers: _headers(json: true),
      body: jsonEncode(attendance.toMap()),
    );

    if (response.statusCode != 200) {
      throw Exception('Gagal ubah absensi: ${response.statusCode}');
    }

    return 1;
  }

  Future<List<Attendance>> getAttendance({String? date}) async {
    final queryParameters = date == null
        ? null
        : <String, String>{'date': date};
    final response = await http.get(
      _uri('/attendance', queryParameters),
      headers: _headers(),
    );

    if (response.statusCode != 200) {
      throw Exception('Gagal memuat absensi: ${response.statusCode}');
    }

    return _decodeList(response.body).map(Attendance.fromMap).toList();
  }

  Future<List<Student>> getAttendanceRoster(String date) async {
    final response = await http.get(
      _uri('/attendance/roster', {'date': date}),
      headers: _headers(),
    );
    if (response.statusCode != 200) {
      final payload = _decodeObject(response.body);
      throw Exception(
        payload['message']?.toString() ??
            'Gagal memuat daftar siswa untuk laporan: ${response.statusCode}',
      );
    }
    return _decodeList(response.body).map(Student.fromMap).toList();
  }
}

class HomeroomAssignmentConfirmationRequired implements Exception {
  final List<String> assignedClasses;

  const HomeroomAssignmentConfirmationRequired(this.assignedClasses);
}

class StudentImportConfirmationException implements Exception {
  final String message;
  final Map<String, dynamic> payload;

  const StudentImportConfirmationException(this.message, this.payload);

  @override
  String toString() => message;
}

class TeacherImportConfirmationException implements Exception {
  final String message;
  final Map<String, dynamic> payload;

  const TeacherImportConfirmationException(this.message, this.payload);

  @override
  String toString() => message;
}

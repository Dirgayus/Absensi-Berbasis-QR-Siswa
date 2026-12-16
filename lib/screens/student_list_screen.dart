import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../models/student.dart';
import '../models/student_enrollment.dart';
import '../models/schedule.dart';
import '../services/database_service.dart';
import '../services/auth_service.dart';
import '../services/qr_card_pdf_service.dart';
import 'student_form_screen.dart';
import 'student_import_screen.dart';

class StudentListScreen extends StatefulWidget {
  static const routeName = '/students';

  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  bool _isLoading = true;
  List<Student> _students = [];
  List<SchoolClass> _classes = [];
  String? _loadError;
  final _searchController = TextEditingController();
  String? _selectedClass;
  String? _selectedMajor;
  String? _selectedGrade;
  String _selectedStatus = 'aktif';
  bool get _isAdmin =>
      (AuthService.instance.currentRole ?? '').toLowerCase().contains('admin');

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    setState(() => _isLoading = true);
    try {
      final isAdmin = (AuthService.instance.currentRole ?? '')
          .toLowerCase()
          .contains('admin');
      final values = await Future.wait([
        DatabaseService.instance.getStudents(status: isAdmin ? 'all' : 'aktif'),
        DatabaseService.instance.getClasses(),
      ]);
      final data = values[0] as List<Student>;
      final classes = values[1] as List<SchoolClass>;
      if (!mounted) return;
      setState(() {
        _students = data;
        _classes = classes;
        _loadError = null;
        if (_selectedClass != null &&
            !classes.any((item) => item.name == _selectedClass)) {
          _selectedClass = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openForm({Student? student}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => StudentFormScreen(student: student),
      ),
    );

    if (changed == true) {
      _loadStudents();
    }
  }

  Future<void> _openImport() async {
    final imported = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const StudentImportScreen()),
    );
    if (imported == true) await _loadStudents();
  }

  String _gradeNumber(String gradeLevel) {
    final normalized = gradeLevel.trim().toUpperCase();
    return switch (normalized) {
      'X' => '10',
      'XI' => '11',
      'XII' => '12',
      _ => normalized,
    };
  }

  List<Student> get _filteredStudents {
    final search = _searchController.text.trim().toLowerCase();
    return _students.where((student) {
      if (search.isNotEmpty &&
          !student.name.toLowerCase().contains(search) &&
          !student.nis.toLowerCase().contains(search) &&
          !student.nisn.toLowerCase().contains(search) &&
          !student.className.toLowerCase().contains(search)) {
        return false;
      }
      if (_isAdmin &&
          _selectedStatus != 'all' &&
          student.status != _selectedStatus) {
        return false;
      }
      if (_selectedClass != null && student.className != _selectedClass) {
        return false;
      }
      final classData = _classes.where(
        (item) => item.name == student.className,
      );
      if (_selectedMajor != null &&
          (classData.isEmpty || classData.first.major != _selectedMajor)) {
        return false;
      }
      if (_selectedGrade != null &&
          (classData.isEmpty ||
              _gradeNumber(classData.first.gradeLevel) != _selectedGrade)) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _changeStudentStatus(
    Student student, {
    required String status,
    required String confirmation,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Ubah Status Siswa'),
          content: Text(confirmation),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Konfirmasi'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || student.id == null) {
      return;
    }

    try {
      await DatabaseService.instance.updateStudentStatus(
        id: student.id!,
        status: status,
      );
      await _loadStudents();
    } catch (error) {
      _showMessage('Gagal mengubah status siswa: $error');
    }
  }

  Future<void> _showStudentDetails(Student student) async {
    List<StudentEnrollment> history = const [];
    String? historyError;
    try {
      if (student.id != null) {
        history = await DatabaseService.instance.getStudentClassHistory(
          student.id!,
        );
      }
    } catch (error) {
      historyError = error.toString();
    }
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(student.name),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('NIS: ${student.nis}'),
                if (student.nisn.isNotEmpty) Text('NISN: ${student.nisn}'),
                Text('Kelas: ${student.className}'),
                if (student.gender.isNotEmpty)
                  Text('Jenis kelamin: ${student.gender}'),
                if (student.birthPlace.isNotEmpty ||
                    student.birthDate.isNotEmpty)
                  Text(
                    'Tempat/tanggal lahir: ${student.birthPlace} ${student.birthDate}',
                  ),
                if (student.address.isNotEmpty)
                  Text('Alamat: ${student.address}'),
                if (student.phone.isNotEmpty)
                  Text('Nomor HP: ${student.phone}'),
                if (student.parentName.isNotEmpty)
                  Text('Orang tua/wali: ${student.parentName}'),
                if (student.parentPhone.isNotEmpty)
                  Text('HP orang tua/wali: ${student.parentPhone}'),
                Text('Status: ${student.status}'),
                Text('Jenis pendaftaran: ${student.registrationType}'),
                if (student.admissionYear.isNotEmpty)
                  Text('Tahun masuk: ${student.admissionYear}'),
                const SizedBox(height: 16),
                Text(
                  'Riwayat Kelas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (historyError != null)
                  Text('Riwayat gagal dimuat: $historyError')
                else if (history.isEmpty)
                  const Text('Belum ada riwayat penempatan.')
                else
                  for (final enrollment in history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${enrollment.academicYear} · ${enrollment.gradeLevel} ${enrollment.major}',
                      ),
                      subtitle: Text(
                        '${enrollment.className.isEmpty ? 'Alumni/di luar kelas' : enrollment.className} · ${enrollment.status}',
                      ),
                    ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showQrDialog(Student student) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'QR ${student.name}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: QrImageView(
                    data: student.qrCode,
                    version: QrVersions.auto,
                    size: 180,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(color: Colors.black),
                    dataModuleStyle: const QrDataModuleStyle(
                      color: Colors.black,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'NIS: ${student.qrCode}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  student.name,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: Colors.grey),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Tutup'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _shareQrCards({Student? student}) async {
    final students = student == null ? _students : [student];
    if (students.isEmpty) {
      _showMessage('Belum ada data siswa untuk dicetak.');
      return;
    }

    try {
      final bytes = await QrCardPdfService.generate(students);
      final fileName = student == null
          ? 'kartu_qr_siswa.pdf'
          : 'kartu_qr_${student.nis}.pdf';
      final file = XFile.fromData(
        Uint8List.fromList(bytes),
        name: fileName,
        mimeType: 'application/pdf',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: [file],
          fileNameOverrides: [fileName],
          title: 'Kartu QR Siswa',
        ),
      );
    } catch (error) {
      if (mounted) {
        _showMessage('Gagal membuat kartu QR: $error');
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = (AuthService.instance.currentRole ?? '')
        .toLowerCase()
        .contains('admin');
    final students = _filteredStudents;
    final activeStudents = _students
        .where((student) => student.status == 'aktif')
        .toList();
    final activeByMajor = {
      for (final major in const ['Hotel', 'Multimedia', 'Mesin'])
        major: activeStudents.where((student) {
          final schoolClass = _classes.where(
            (item) => item.id == student.classId,
          );
          return schoolClass.isNotEmpty && schoolClass.first.major == major;
        }).length,
    };
    final activeByGrade = {
      for (final grade in const ['10', '11', '12'])
        grade: activeStudents.where((student) {
          final schoolClass = _classes.where(
            (item) => item.id == student.classId,
          );
          return schoolClass.isNotEmpty &&
              _gradeNumber(schoolClass.first.gradeLevel) == grade;
        }).length,
    };
    final classNames = _classes.map((item) => item.name).toSet().toList()
      ..sort();
    final majors = _classes.map((item) => item.major).toSet().toList()..sort();
    final grades =
        _classes
            .map((item) => _gradeNumber(item.gradeLevel))
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Siswa'),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: 'Import Excel dan download template',
              onPressed: _openImport,
              icon: const Icon(Icons.upload_file),
            ),
          if (_students.isNotEmpty)
            IconButton(
              tooltip: 'Cetak semua kartu QR',
              onPressed: () => _shareQrCards(),
              icon: const Icon(Icons.picture_as_pdf),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Gagal memuat data siswa:\n$_loadError',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _loadStudents,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadStudents,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Cari nama, NIS, NISN, atau kelas',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.clear),
                            ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _statCard('Siswa aktif', '${activeStudents.length}'),
                      for (final entry in activeByMajor.entries)
                        _statCard(entry.key, '${entry.value}'),
                      for (final entry in activeByGrade.entries)
                        _statCard('Kelas ${entry.key}', '${entry.value}'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _filterDropdown(
                        value: _selectedClass,
                        label: 'Semua kelas',
                        values: classNames,
                        onChanged: (value) =>
                            setState(() => _selectedClass = value),
                      ),
                      _filterDropdown(
                        value: _selectedMajor,
                        label: 'Semua jurusan',
                        values: majors,
                        onChanged: (value) =>
                            setState(() => _selectedMajor = value),
                      ),
                      _filterDropdown(
                        value: _selectedGrade,
                        label: 'Semua tingkat',
                        values: grades,
                        onChanged: (value) =>
                            setState(() => _selectedGrade = value),
                      ),
                      if (isAdmin)
                        _filterDropdown(
                          value: _selectedStatus == 'all'
                              ? null
                              : _selectedStatus,
                          label: 'Semua status',
                          values: const [
                            'aktif',
                            'nonaktif',
                            'lulus',
                            'pindah',
                            'keluar',
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedStatus = value ?? 'all'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (students.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          _students.isEmpty
                              ? 'Belum ada data siswa.'
                              : 'Tidak ada siswa yang sesuai dengan pencarian.',
                        ),
                      ),
                    )
                  else
                    for (var index = 0; index < students.length; index++)
                      _studentCard(students[index], index, isAdmin),
                ],
              ),
            ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Siswa'),
            )
          : null,
    );
  }

  Widget _filterDropdown({
    required String? value,
    required String label,
    required List<String> values,
    required ValueChanged<String?> onChanged,
  }) {
    return SizedBox(
      width: 220,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
        items: [
          DropdownMenuItem<String>(value: null, child: Text(label)),
          ...values.map(
            (item) => DropdownMenuItem<String>(
              value: item,
              child: Text(item, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
        onChanged: onChanged,
      ),
    );
  }

  Widget _statCard(String label, String value) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _studentCard(Student student, int index, bool isAdmin) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('${index + 1}')),
        title: Text(student.name),
        subtitle: Text(
          'NIS: ${student.nis}${student.nisn.isEmpty ? '' : ' | NISN: ${student.nisn}'}\n'
          'Kelas: ${student.className} · ${student.status}',
        ),
        isThreeLine: true,
        onTap: () => _showStudentDetails(student),
        trailing: isAdmin
            ? PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _openForm(student: student);
                  if (value == 'detail') _showStudentDetails(student);
                  if (value == 'qr') _showQrDialog(student);
                  if (value == 'print') _shareQrCards(student: student);
                  if (value == 'deactivate') {
                    _changeStudentStatus(
                      student,
                      status: 'nonaktif',
                      confirmation:
                          'Nonaktifkan ${student.name}? Riwayat dan absensinya tetap disimpan.',
                    );
                  }
                  if (value == 'transfer') {
                    _changeStudentStatus(
                      student,
                      status: 'pindah',
                      confirmation:
                          'Tandai ${student.name} sebagai siswa pindah? Riwayat dan absensi tetap disimpan.',
                    );
                  }
                  if (value == 'exit') {
                    _changeStudentStatus(
                      student,
                      status: 'keluar',
                      confirmation:
                          'Tandai ${student.name} sebagai keluar? Riwayat dan absensi tetap disimpan.',
                    );
                  }
                  if (value == 'activate') {
                    _changeStudentStatus(
                      student,
                      status: 'aktif',
                      confirmation: 'Aktifkan kembali ${student.name}?',
                    );
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'detail',
                    child: Text('Detail & riwayat'),
                  ),
                  if (student.status == 'aktif') ...[
                    const PopupMenuItem(value: 'qr', child: Text('Lihat QR')),
                    const PopupMenuItem(
                      value: 'print',
                      child: Text('Cetak kartu QR'),
                    ),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(
                      value: 'deactivate',
                      child: Text('Nonaktifkan'),
                    ),
                    const PopupMenuItem(
                      value: 'transfer',
                      child: Text('Tandai pindah'),
                    ),
                    const PopupMenuItem(
                      value: 'exit',
                      child: Text('Tandai keluar'),
                    ),
                  ] else
                    const PopupMenuItem(
                      value: 'activate',
                      child: Text('Aktifkan kembali'),
                    ),
                ],
              )
            : IconButton(
                tooltip: 'Tampilkan QR',
                onPressed: () => _showQrDialog(student),
                icon: const Icon(Icons.qr_code_2),
              ),
      ),
    );
  }
}

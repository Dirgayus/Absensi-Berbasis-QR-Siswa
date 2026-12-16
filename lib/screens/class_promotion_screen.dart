import 'package:flutter/material.dart';

import '../models/academic_year.dart';
import '../models/schedule.dart';
import '../models/student_enrollment.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';

class ClassPromotionScreen extends StatefulWidget {
  static const routeName = '/class-promotions';

  const ClassPromotionScreen({super.key});

  @override
  State<ClassPromotionScreen> createState() => _ClassPromotionScreenState();
}

class _ClassPromotionScreenState extends State<ClassPromotionScreen> {
  bool _loading = true;
  bool _processing = false;
  bool _creatingNextYear = false;
  String? _error;
  List<AcademicYear> _years = const [];
  List<SchoolClass> _sourceClasses = const [];
  List<SchoolClass> _targetClasses = const [];
  List<StudentEnrollment> _students = const [];
  int? _sourceYearId;
  int? _targetYearId;
  int? _sourceClassId;
  String? _selectedMajor;
  Map<int, String> _outcomes = {};
  Map<int, int?> _destinations = {};
  Map<String, dynamic>? _preview;

  bool get _isAdmin =>
      (AuthService.instance.currentRole ?? '').toLowerCase().contains('admin');

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final years = await DatabaseService.instance.getAcademicYears();
      if (!mounted) return;
      if (years.isEmpty) {
        setState(() {
          _years = const [];
          _sourceYearId = null;
          _targetYearId = null;
        });
        await _loadClasses();
        return;
      }
      final sourceYear = years.firstWhere(
        (year) => year.isActive,
        orElse: () => years.first,
      );
      final laterYears = _laterYears(sourceYear.id, years);
      setState(() {
        _years = years;
        _sourceYearId = sourceYear.id;
        _targetYearId = laterYears.isEmpty ? null : laterYears.first.id;
      });
      await _loadClasses();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<AcademicYear> _laterYears(int? sourceYearId, List<AcademicYear> years) {
    AcademicYear? sourceYear;
    for (final year in years) {
      if (year.id == sourceYearId) {
        sourceYear = year;
        break;
      }
    }
    final sourceStart = sourceYear == null
        ? null
        : DateTime.tryParse(sourceYear.startDate);
    if (sourceStart == null) return const [];

    final laterYears = years.where((year) {
      final start = DateTime.tryParse(year.startDate);
      return start != null && start.isAfter(sourceStart);
    }).toList();
    laterYears.sort(
      (first, second) => DateTime.parse(
        first.startDate,
      ).compareTo(DateTime.parse(second.startDate)),
    );
    return laterYears;
  }

  String? _nextYearName() {
    AcademicYear? sourceYear;
    for (final year in _years) {
      if (year.id == _sourceYearId) {
        sourceYear = year;
        break;
      }
    }
    if (sourceYear == null) return null;
    final match = RegExp(r'^(\d{4})/(\d{4})$').firstMatch(sourceYear.name);
    if (match == null ||
        int.parse(match.group(2)!) != int.parse(match.group(1)!) + 1) {
      return null;
    }
    return '${int.parse(match.group(1)!) + 1}/${int.parse(match.group(2)!) + 1}';
  }

  Future<void> _prepareNextYear() async {
    final sourceYearId = _sourceYearId;
    if (sourceYearId == null || _creatingNextYear) return;
    setState(() {
      _creatingNextYear = true;
      _error = null;
    });
    try {
      final createdYear = await DatabaseService.instance.createNextAcademicYear(
        sourceYearId: sourceYearId,
      );
      final years = await DatabaseService.instance.getAcademicYears();
      if (!mounted || _sourceYearId != sourceYearId) return;
      final laterYears = _laterYears(sourceYearId, years);
      setState(() {
        _years = years;
        _targetYearId = laterYears.any((year) => year.id == createdYear.id)
            ? createdYear.id
            : laterYears.isEmpty
            ? null
            : laterYears.first.id;
      });
      await _loadClasses();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tahun ajaran ${createdYear.name} dan struktur kelas tujuan siap. '
            'Siswa, jadwal, dan wali kelas tidak disalin.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        final message = error.toString().replaceFirst('Exception: ', '');
        setState(() {
          _error = message == 'not found (HTTP 404)'
              ? 'Endpoint persiapan tahun belum tersedia di API Vercel. '
                    'Deploy backend terbaru untuk mengaktifkannya.'
              : 'Gagal menyiapkan tahun ajaran: $message';
        });
      }
    } finally {
      if (mounted) setState(() => _creatingNextYear = false);
    }
  }

  Future<void> _loadClasses() async {
    if (_sourceYearId == null || _targetYearId == null) {
      setState(() {
        _sourceClasses = const [];
        _targetClasses = const [];
        _students = const [];
        _sourceClassId = null;
      });
      return;
    }
    final results = await Future.wait([
      DatabaseService.instance.getClasses(
        academicYearId: _sourceYearId,
        includeInactive: true,
      ),
      DatabaseService.instance.getClasses(academicYearId: _targetYearId),
    ]);
    if (!mounted) return;
    setState(() {
      _sourceClasses = results[0];
      _targetClasses = results[1];
      _sourceClassId = _sourceClasses.any((item) => item.id == _sourceClassId)
          ? _sourceClassId
          : null;
      _students = const [];
      _preview = null;
    });
  }

  Future<void> _loadStudents() async {
    final yearId = _sourceYearId;
    if (yearId == null) return;
    setState(() {
      _processing = true;
      _error = null;
      _preview = null;
    });
    try {
      final students = await DatabaseService.instance.getStudentEnrollments(
        academicYearId: yearId,
        classId: _sourceClassId,
        major: _selectedMajor,
      );
      if (!mounted) return;
      setState(() {
        _students = students.where((item) => item.status == 'aktif').toList();
        _outcomes = {
          for (final student in _students)
            student.studentId: _gradeNumber(student.gradeLevel) == 12
                ? 'lulus'
                : 'naik',
        };
        _destinations = {
          for (final student in _students)
            student.studentId: _suggestDestination(
              student,
              _gradeNumber(student.gradeLevel) == 12 ? 'lulus' : 'naik',
            ),
        };
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  int? _gradeNumber(String grade) {
    switch (grade.trim().toUpperCase()) {
      case 'X':
      case '10':
        return 10;
      case 'XI':
      case '11':
        return 11;
      case 'XII':
      case '12':
        return 12;
      default:
        return null;
    }
  }

  int? _suggestDestination(StudentEnrollment student, String outcome) {
    final grade = _gradeNumber(student.gradeLevel);
    if (outcome != 'naik' && outcome != 'tidak_naik') return null;
    final targetGrade = outcome == 'naik' ? (grade ?? 0) + 1 : grade;
    for (final schoolClass in _targetClasses) {
      if (_gradeNumber(schoolClass.gradeLevel) == targetGrade &&
          schoolClass.major.toLowerCase() == student.major.toLowerCase()) {
        return schoolClass.id;
      }
    }
    return null;
  }

  List<SchoolClass> _destinationsFor(
    StudentEnrollment student,
    String outcome,
  ) {
    final grade = _gradeNumber(student.gradeLevel);
    if (outcome != 'naik' && outcome != 'tidak_naik') return const [];
    final targetGrade = outcome == 'naik' ? (grade ?? 0) + 1 : grade;
    return _targetClasses.where((schoolClass) {
      return _gradeNumber(schoolClass.gradeLevel) == targetGrade &&
          schoolClass.major.toLowerCase() == student.major.toLowerCase();
    }).toList();
  }

  Map<String, dynamic> _promotionRequest() => {
    'source_academic_year_id': _sourceYearId,
    'target_academic_year_id': _targetYearId,
    'source_class_id': _sourceClassId,
    'decisions': [
      for (final student in _students)
        {
          'student_id': student.studentId,
          'outcome': _outcomes[student.studentId],
          'destination_class_id': _destinations[student.studentId],
        },
    ],
  };

  Future<void> _previewPromotion() async {
    setState(() {
      _processing = true;
      _error = null;
    });
    try {
      final preview = await DatabaseService.instance.previewClassPromotion(
        _promotionRequest(),
      );
      if (mounted) setState(() => _preview = preview);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _commitPromotion() async {
    final preview = _preview;
    if (preview == null || preview['valid'] != true) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Kenaikan Kelas'),
        content: Text(
          'Simpan perubahan untuk ${_students.length} siswa pada tahun ajaran tujuan? '
          'Data riwayat kelas dan absensi lama tidak akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Periksa lagi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, proses'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _processing = true;
      _error = null;
    });
    try {
      final result = await DatabaseService.instance.commitClassPromotion(
        _promotionRequest(),
      );
      if (!mounted) return;
      final summary = Map<String, dynamic>.from(result['summary'] as Map);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Kenaikan tersimpan: ${summary['naik']} naik, '
            '${summary['tidak_naik']} tetap, ${summary['lulus']} lulus.',
          ),
        ),
      );
      await _loadStudents();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Kenaikan Kelas')),
        body: const Center(child: Text('Fitur ini hanya untuk admin.')),
      );
    }
    final majors = _sourceClasses.map((item) => item.major).toSet().toList()
      ..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Kenaikan Kelas')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadInitialData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Pilih tahun ajaran dan kelas asal. Atur keputusan setiap siswa, tinjau ringkasan, lalu konfirmasi untuk menyimpan.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _yearDropdown(
                        label: 'Tahun ajaran asal',
                        value: _sourceYearId,
                        onChanged: (value) async {
                          setState(() {
                            _sourceYearId = value;
                            final laterYears = _laterYears(value, _years);
                            _targetYearId = laterYears.isEmpty
                                ? null
                                : laterYears.first.id;
                          });
                          await _loadClasses();
                        },
                      ),
                      _yearDropdown(
                        label: 'Tahun ajaran tujuan',
                        value: _targetYearId,
                        options: _laterYears(_sourceYearId, _years),
                        onChanged: (value) async {
                          setState(() => _targetYearId = value);
                          await _loadClasses();
                        },
                      ),
                      _classDropdown(
                        label: 'Kelas asal',
                        classes: _sourceClasses,
                        value: _sourceClassId,
                        onChanged: (value) => setState(() {
                          _sourceClassId = value;
                          _students = const [];
                          _preview = null;
                        }),
                      ),
                      _majorDropdown(majors),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_sourceYearId != null && _targetYearId == null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tahun ajaran berikutnya belum tersedia.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed:
                              _creatingNextYear || _nextYearName() == null
                              ? null
                              : _prepareNextYear,
                          icon: _creatingNextYear
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add),
                          label: Text(
                            _creatingNextYear
                                ? 'Menyiapkan tahun ajaran...'
                                : 'Siapkan tahun ajaran '
                                      '${_nextYearName() ?? 'berikutnya'}',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  FilledButton.icon(
                    onPressed:
                        _processing ||
                            _sourceYearId == null ||
                            _targetYearId == null ||
                            _sourceClassId == null
                        ? null
                        : _loadStudents,
                    icon: const Icon(Icons.people_alt_outlined),
                    label: const Text('Muat Siswa'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  if (_students.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    for (final student in _students)
                      _studentDecisionCard(student),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _processing ? null : _previewPromotion,
                      icon: const Icon(Icons.preview),
                      label: const Text('Tinjau Perubahan'),
                    ),
                  ] else if (!_processing && _sourceClassId != null) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Belum ada siswa untuk kelas dan tahun ajaran ini.',
                    ),
                  ],
                  if (_preview != null) _previewSummary(),
                ],
              ),
            ),
    );
  }

  Widget _yearDropdown({
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
    List<AcademicYear>? options,
  }) {
    final availableYears = options ?? _years;
    return SizedBox(
      width: 280,
      child: DropdownButtonFormField<int>(
        initialValue: availableYears.any((year) => year.id == value)
            ? value
            : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: availableYears.isEmpty ? 'Belum tersedia' : null,
        ),
        items: availableYears
            .map(
              (year) =>
                  DropdownMenuItem(value: year.id, child: Text(year.name)),
            )
            .toList(),
        onChanged: availableYears.isEmpty ? null : onChanged,
      ),
    );
  }

  Widget _classDropdown({
    required String label,
    required List<SchoolClass> classes,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    return SizedBox(
      width: 280,
      child: DropdownButtonFormField<int>(
        initialValue: classes.any((item) => item.id == value) ? value : null,
        decoration: InputDecoration(labelText: label),
        items: classes
            .map(
              (item) => DropdownMenuItem(
                value: item.id,
                child: Text(
                  '${item.name}. ${item.major.toUpperCase()}'
                  '${item.gradeLevel.isEmpty ? '' : ' ${item.gradeLevel}'}',
                ),
              ),
            )
            .toList(),
        onChanged: onChanged,
      ),
    );
  }

  Widget _majorDropdown(List<String> majors) {
    return SizedBox(
      width: 280,
      child: DropdownButtonFormField<String>(
        initialValue: majors.contains(_selectedMajor) ? _selectedMajor : null,
        decoration: const InputDecoration(labelText: 'Jurusan'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Semua jurusan')),
          ...majors.map(
            (major) => DropdownMenuItem(value: major, child: Text(major)),
          ),
        ],
        onChanged: (value) {
          setState(() {
            _selectedMajor = value;
            _students = const [];
            _preview = null;
          });
        },
      ),
    );
  }

  Widget _studentDecisionCard(StudentEnrollment student) {
    final grade = _gradeNumber(student.gradeLevel);
    final choices = grade == 12
        ? const ['lulus', 'pindah', 'keluar']
        : const ['naik', 'tidak_naik', 'pindah', 'keluar'];
    final outcome = _outcomes[student.studentId] ?? choices.first;
    final destinations = _destinationsFor(student, outcome);
    final selectedDestination =
        destinations.any((item) => item.id == _destinations[student.studentId])
        ? _destinations[student.studentId]
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              student.studentName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'NIS ${student.nis} · ${student.gradeLevel} ${student.major} · ${student.className}',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: outcome,
                    decoration: const InputDecoration(labelText: 'Keputusan'),
                    items: choices
                        .map(
                          (choice) => DropdownMenuItem(
                            value: choice,
                            child: Text(switch (choice) {
                              'naik' => 'Naik kelas',
                              'tidak_naik' => 'Tidak naik kelas',
                              'lulus' => 'Lulus / Alumni',
                              'pindah' => 'Pindah',
                              _ => 'Keluar',
                            }),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _outcomes[student.studentId] = value;
                        _destinations[student.studentId] = _suggestDestination(
                          student,
                          value,
                        );
                        _preview = null;
                      });
                    },
                  ),
                ),
                if (destinations.isNotEmpty)
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<int>(
                      initialValue: selectedDestination,
                      decoration: const InputDecoration(
                        labelText: 'Kelas tujuan',
                      ),
                      items: destinations
                          .map(
                            (item) => DropdownMenuItem(
                              value: item.id,
                              child: Text(item.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) => setState(() {
                        _destinations[student.studentId] = value;
                        _preview = null;
                      }),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewSummary() {
    final preview = _preview!;
    final summary = Map<String, dynamic>.from(preview['summary'] as Map? ?? {});
    final rows = (preview['rows'] as List<dynamic>? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final valid = preview['valid'] == true;
    return Card(
      color: valid
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ringkasan perubahan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${preview['source_academic_year'] ?? ''} → ${preview['target_academic_year'] ?? ''}',
            ),
            const SizedBox(height: 8),
            Text(
              'Total ${summary['total'] ?? 0} · Naik ${summary['naik'] ?? 0} · '
              'Tidak naik ${summary['tidak_naik'] ?? 0} · Lulus ${summary['lulus'] ?? 0} · '
              'Pindah ${summary['pindah'] ?? 0} · Keluar ${summary['keluar'] ?? 0}',
            ),
            for (final entry in const {
              'naik': 'Siswa yang naik',
              'tidak_naik': 'Siswa yang tidak naik',
              'lulus': 'Siswa yang lulus',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${entry.value}: ${rows.where((row) => row['valid'] == true && row['outcome'] == entry.key).map((row) => row['student_name']).join(', ')}',
                ),
              ),
            for (final row in rows.where((item) => item['valid'] != true))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${row['student_name']}: ${(row['errors'] as List<dynamic>? ?? const []).join(', ')}',
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: valid && !_processing ? _commitPromotion : null,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Konfirmasi dan Proses'),
            ),
          ],
        ),
      ),
    );
  }
}

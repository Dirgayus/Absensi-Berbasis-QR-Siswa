import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:sqflite/sqflite.dart';

import '../models/student.dart';
import '../models/schedule.dart';
import '../models/academic_year.dart';
import '../services/database_service.dart';
import '../services/auth_service.dart';

class StudentFormScreen extends StatefulWidget {
  final Student? student;

  const StudentFormScreen({super.key, this.student});

  @override
  State<StudentFormScreen> createState() => _StudentFormScreenState();
}

class _StudentFormScreenState extends State<StudentFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nisController = TextEditingController();
  final _nisnController = TextEditingController();
  final _birthPlaceController = TextEditingController();
  final _birthDateController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _parentNameController = TextEditingController();
  final _parentPhoneController = TextEditingController();

  bool _isSaving = false;
  bool _isLoadingClasses = true;
  bool _isLoadingYears = true;
  List<SchoolClass> _classes = const [];
  List<AcademicYear> _academicYears = const [];
  String? _selectedClassName;
  String? _selectedGradeLevel;
  String? _selectedMajor;
  String? _selectedGender;
  String _registrationType = 'Siswa Baru';
  bool _parentWhatsappOptIn = false;
  int? _admissionAcademicYearId;
  int? _currentAcademicYearId;

  bool get _isEdit => widget.student != null;
  SchoolClass? get _selectedClass {
    for (final schoolClass in _classes) {
      if (schoolClass.name == _selectedClassName &&
          schoolClass.gradeLevel == _selectedGradeLevel &&
          schoolClass.major == _selectedMajor) {
        return schoolClass;
      }
    }
    return null;
  }

  List<String> get _classNames =>
      _classes
          .map((schoolClass) => schoolClass.name)
          .where((name) => name.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  List<String> get _gradeLevels =>
      _classes
          .where((schoolClass) => schoolClass.name == _selectedClassName)
          .map((schoolClass) => schoolClass.gradeLevel)
          .where((gradeLevel) => gradeLevel.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  List<String> get _majors =>
      _classes
          .where(
            (schoolClass) =>
                schoolClass.name == _selectedClassName &&
                schoolClass.gradeLevel == _selectedGradeLevel,
          )
          .map((schoolClass) => schoolClass.major)
          .where((major) => major.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  @override
  void initState() {
    super.initState();
    final student = widget.student;
    if (student != null) {
      _nameController.text = student.name;
      _nisController.text = student.nis;
      _nisnController.text = student.nisn;
      _selectedClassName = student.className;
      _selectedGender =
          const ['Laki-laki', 'Perempuan'].contains(student.gender)
          ? student.gender
          : null;
      _registrationType = student.registrationType;
      _admissionAcademicYearId = student.admissionAcademicYearId;
      _birthPlaceController.text = student.birthPlace;
      _birthDateController.text = student.birthDate;
      _addressController.text = student.address;
      _phoneController.text = student.phone;
      _emailController.text = student.email;
      _parentNameController.text = student.parentName;
      _parentPhoneController.text = student.parentPhone;
      _parentWhatsappOptIn = student.parentWhatsappOptIn;
    }
    _loadAcademicYears();
  }

  Future<void> _loadClasses() async {
    try {
      final academicYearId = _currentAcademicYearId;
      final classes = academicYearId == null
          ? <SchoolClass>[]
          : await DatabaseService.instance.getClasses(
              academicYearId: academicYearId,
            );
      if (!mounted) return;
      setState(() {
        _classes = classes;
        _isLoadingClasses = false;
        final student = widget.student;
        if (student != null) {
          SchoolClass? existingClass;
          for (final schoolClass in classes) {
            if (student.classId != null && schoolClass.id == student.classId) {
              existingClass = schoolClass;
              break;
            }
          }
          if (existingClass == null) {
            final sameName = classes
                .where((item) => item.name == student.className)
                .toList();
            if (sameName.length == 1) existingClass = sameName.single;
          }
          if (existingClass != null) {
            _selectedClassName = existingClass.name;
            _selectedGradeLevel = existingClass.gradeLevel;
            _selectedMajor = existingClass.major;
          } else if (!_classNames.contains(_selectedClassName)) {
            _selectedClassName = null;
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingClasses = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat kelas tahun ajaran aktif: $error'),
        ),
      );
    }
  }

  Future<void> _loadAcademicYears() async {
    try {
      final years = await DatabaseService.instance.getAcademicYears();
      final activeYears = years.where((year) => year.isActive).toList();
      if (!mounted) return;
      setState(() {
        _academicYears = years;
        _isLoadingYears = false;
        _currentAcademicYearId = activeYears.isEmpty
            ? null
            : activeYears.first.id;
        if (_admissionAcademicYearId == null) {
          _admissionAcademicYearId = _currentAcademicYearId;
        } else if (!years.any((year) => year.id == _admissionAcademicYearId)) {
          _admissionAcademicYearId = null;
        }
      });
      await _loadClasses();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoadingYears = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memuat tahun ajaran: $error')),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nisController.dispose();
    _nisnController.dispose();
    _birthPlaceController.dispose();
    _birthDateController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _parentNameController.dispose();
    _parentPhoneController.dispose();
    super.dispose();
  }

  Future<void> _selectBirthDate() async {
    final now = DateTime.now();
    final currentText = _birthDateController.text;
    final parsed = DateTime.tryParse(currentText);
    final initialDate =
        parsed != null &&
            !parsed.isBefore(DateTime(1900)) &&
            !parsed.isAfter(now)
        ? parsed
        : DateTime(now.year - 15, now.month, now.day);
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _birthDateController.text =
          '${selected.year.toString().padLeft(4, '0')}-'
          '${selected.month.toString().padLeft(2, '0')}-'
          '${selected.day.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _save() async {
    final isAdmin = (AuthService.instance.currentRole ?? '')
        .toLowerCase()
        .contains('admin');
    if (!isAdmin) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hanya administrator yang dapat mengubah atau menambah data siswa.',
          ),
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final selectedClass = _selectedClass;
    if (selectedClass == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kombinasi kelas belum tersedia di Data Master.'),
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final name = _nameController.text.trim();
    final nis = _nisController.text.trim();
    final parentName = _parentNameController.text.trim();
    final parentPhone = _parentPhoneController.text.trim();
    if (_parentWhatsappOptIn && parentPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Isi nomor WhatsApp orang tua sebelum mengaktifkan notifikasi.',
          ),
        ),
      );
      return;
    }

    try {
      final student = Student(
        id: widget.student?.id,
        name: name,
        nis: nis,
        nisn: _nisnController.text.trim(),
        className: selectedClass.name,
        classId: selectedClass.id,
        qrCode: nis,
        gender: _selectedGender ?? '',
        birthPlace: _birthPlaceController.text.trim(),
        birthDate: _birthDateController.text.trim(),
        address: _addressController.text.trim(),
        phone: _phoneController.text.trim(),
        email: _emailController.text.trim(),
        parentName: parentName,
        parentPhone: parentPhone,
        parentWhatsappOptIn: _parentWhatsappOptIn,
        registrationType: _registrationType,
        admissionAcademicYearId: _admissionAcademicYearId,
      );

      if (_isEdit) {
        await DatabaseService.instance.updateStudent(student);
      } else {
        await DatabaseService.instance.insertStudent(student);
      }

      if (!mounted) {
        return;
      }

      Navigator.pop(context, true);
    } on DatabaseException {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('NIS sudah terdaftar. Gunakan NIS yang berbeda.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menyimpan siswa: $error')));
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = (AuthService.instance.currentRole ?? '')
        .toLowerCase()
        .contains('admin');
    final classNames = _classNames;
    final gradeLevels = _gradeLevels;
    final majors = _majors;
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Siswa' : 'Tambah Siswa')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nisController,
                  decoration: const InputDecoration(
                    labelText: 'NIS',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  maxLength: 50,
                  onChanged: (_) => setState(() {}),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'NIS wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nisnController,
                  decoration: const InputDecoration(
                    labelText: 'NISN',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  maxLength: 50,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'NISN wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Siswa',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 150,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Nama wajib diisi';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                if (_nisController.text.isNotEmpty)
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey[300]!),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          //Menampilkan QR Code siswa berdasarkan NIS yang diinputkan.
                          children: [
                            const Text(
                              'Preview QR Code:',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            QrImageView(
                              data: _nisController.text.trim(),
                              version: QrVersions.auto,
                              size: 150,
                              foregroundColor: Colors.black,
                              backgroundColor: Colors.white,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'NIS: ${_nisController.text.trim()}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                DropdownButtonFormField<String>(
                  initialValue: _selectedGender,
                  decoration: const InputDecoration(
                    labelText: 'Jenis Kelamin',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Laki-laki',
                      child: Text('Laki-laki'),
                    ),
                    DropdownMenuItem(
                      value: 'Perempuan',
                      child: Text('Perempuan'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _selectedGender = value),
                  validator: (value) =>
                      value == null ? 'Jenis kelamin wajib dipilih' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _birthPlaceController,
                  decoration: const InputDecoration(
                    labelText: 'Tempat Lahir (opsional)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                  maxLength: 150,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _birthDateController,
                  decoration: const InputDecoration(
                    labelText: 'Tanggal Lahir (opsional)',
                    hintText: 'YYYY-MM-DD',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  readOnly: true,
                  onTap: _selectBirthDate,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _addressController,
                  decoration: const InputDecoration(
                    labelText: 'Alamat (opsional)',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Nomor HP Siswa (opsional)',
                    hintText: 'Contoh: 081234567890',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.phone,
                  maxLength: 50,
                ),
                if (_isLoadingClasses)
                  const LinearProgressIndicator()
                else if (classNames.isEmpty)
                  const Text(
                    'Belum ada kelas aktif. Tambahkan kelas di menu Data Master.',
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _selectedClassName,
                    key: const ValueKey('student-class-name'),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Nama Kelas',
                      border: OutlineInputBorder(),
                    ),
                    items: classNames
                        .map(
                          (className) => DropdownMenuItem(
                            value: className,
                            child: Text(className),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedClassName = value;
                        _selectedGradeLevel = null;
                        _selectedMajor = null;
                      });
                    },
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Kelas wajib dipilih';
                      }
                      return null;
                    },
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('student-grade-${_selectedClassName ?? ''}'),
                  initialValue: _selectedGradeLevel,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tingkat Kelas',
                    border: OutlineInputBorder(),
                  ),
                  items: gradeLevels
                      .map(
                        (gradeLevel) => DropdownMenuItem(
                          value: gradeLevel,
                          child: Text(gradeLevel),
                        ),
                      )
                      .toList(),
                  onChanged: _selectedClassName == null || gradeLevels.isEmpty
                      ? null
                      : (value) {
                          setState(() {
                            _selectedGradeLevel = value;
                            _selectedMajor = null;
                          });
                        },
                  validator: (value) =>
                      value == null ? 'Tingkat kelas wajib dipilih' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'student-major-${_selectedClassName ?? ''}-${_selectedGradeLevel ?? ''}',
                  ),
                  initialValue: _selectedMajor,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Jurusan',
                    border: OutlineInputBorder(),
                  ),
                  items: majors
                      .map(
                        (major) =>
                            DropdownMenuItem(value: major, child: Text(major)),
                      )
                      .toList(),
                  onChanged: _selectedGradeLevel == null || majors.isEmpty
                      ? null
                      : (value) => setState(() => _selectedMajor = value),
                  validator: (value) =>
                      value == null ? 'Jurusan wajib dipilih' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                    labelText: 'Email (opsional)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                  maxLength: 150,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _parentNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Orang Tua (opsional)',
                    border: OutlineInputBorder(),
                  ),
                  maxLength: 150,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _parentPhoneController,
                  decoration: const InputDecoration(
                    labelText: 'Nomor HP Orang Tua (opsional)',
                    hintText: 'Contoh: 081234567891',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.phone,
                  maxLength: 50,
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _parentWhatsappOptIn,
                  onChanged: (value) {
                    setState(() {
                      _parentWhatsappOptIn = value ?? false;
                    });
                  },
                  title: const Text(
                    'Orang tua/wali menyetujui notifikasi WhatsApp kehadiran',
                  ),
                  subtitle: const Text(
                    'Centang hanya setelah persetujuan diterima. Hapus centang untuk menghentikan notifikasi berikutnya.',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _registrationType,
                  decoration: const InputDecoration(
                    labelText: 'Jenis Pendaftaran',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'Siswa Baru',
                      child: Text('Siswa Baru'),
                    ),
                    DropdownMenuItem(
                      value: 'Siswa Pindahan',
                      child: Text('Siswa Pindahan'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _registrationType = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                if (_isLoadingYears)
                  const LinearProgressIndicator()
                else
                  DropdownButtonFormField<int>(
                    initialValue: _admissionAcademicYearId,
                    decoration: const InputDecoration(
                      labelText: 'Tahun Masuk',
                      border: OutlineInputBorder(),
                    ),
                    items: _academicYears
                        .map(
                          (year) => DropdownMenuItem(
                            value: year.id,
                            child: Text(year.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _admissionAcademicYearId = value),
                    validator: (value) =>
                        value == null ? 'Tahun masuk wajib dipilih' : null,
                  ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_isSaving || !isAdmin) ? null : _save,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(_isSaving ? 'Menyimpan...' : 'Simpan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

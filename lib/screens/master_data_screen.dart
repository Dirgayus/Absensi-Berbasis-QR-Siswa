import 'package:flutter/material.dart';

import '../models/class_hierarchy.dart';
import '../models/schedule.dart';
import '../services/database_service.dart';

class MasterDataScreen extends StatefulWidget {
  static const routeName = '/master-data';

  const MasterDataScreen({super.key});

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  late Future<_MasterData> _dataFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _dataFuture =
        Future.wait([
          DatabaseService.instance.getClassHierarchy(),
          DatabaseService.instance.getSubjects(),
          DatabaseService.instance.getTeachers(),
        ]).then(
          (values) => _MasterData(
            classLevels: values[0] as List<ClassLevel>,
            subjects: values[1] as List<Subject>,
            teachers: values[2] as List<Teacher>,
          ),
        );
  }

  Future<void> _addClassLevel() async {
    final values = await _showFields(
      title: 'Tambah Tingkat Kelas',
      fields: const [
        _FieldSpec('Nama tingkat', 'X'),
        _FieldSpec('Nomor kelas', '10'),
      ],
    );
    if (values == null) return;
    final gradeNumber = int.tryParse(values[1]);
    final normalizedLevel = values[0].trim().toUpperCase();
    final namedGrade = switch (normalizedLevel) {
      'X' => 10,
      'XI' => 11,
      'XII' => 12,
      '10' => 10,
      '11' => 11,
      '12' => 12,
      _ => null,
    };
    if (gradeNumber == null ||
        !const [10, 11, 12].contains(gradeNumber) ||
        namedGrade != gradeNumber) {
      _showMessage('Tingkat kelas harus X/10, XI/11, atau XII/12.');
      return;
    }
    try {
      await DatabaseService.instance.createClassLevel(
        name: values[0],
        gradeNumber: gradeNumber,
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _addMajor(ClassLevel level) async {
    final name = await _showMajorDialog(
      title: 'Tambah Jurusan - ${level.name}',
    );
    if (name == null) return;
    try {
      await DatabaseService.instance.createMajor(
        classLevelId: level.id,
        name: name,
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _editMajor(ClassMajor major) async {
    final name = await _showMajorDialog(
      title: 'Edit Jurusan',
      initialName: major.name,
    );
    if (name == null || name == major.name) return;
    try {
      await DatabaseService.instance.updateMajor(id: major.id, name: name);
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _deleteMajor(ClassMajor major) async {
    if (!await _confirmDelete(
      'Hapus jurusan?',
      'Jurusan "${major.name}" hanya dapat dihapus jika tidak memiliki rombel.',
    )) {
      return;
    }
    try {
      await DatabaseService.instance.deleteMajor(major.id);
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _addRombel(ClassMajor major, _MasterData data) async {
    final values = await showDialog<_RombelFormData>(
      context: context,
      builder: (context) => _RombelDialog(
        title: 'Tambah Rombel - ${major.name}',
        teachers: data.teachers,
      ),
    );
    if (values == null) return;
    try {
      final classId = await DatabaseService.instance.createRombel(
        majorId: major.id,
        name: values.name,
      );
      if (values.teacherId != null) {
        final saved = await _saveHomeroomTeacher(
          classId: classId,
          className: values.name,
          teacherId: values.teacherId,
          data: data,
        );
        if (!saved && mounted) {
          _showMessage('Rombel dibuat tanpa penugasan wali kelas.');
        }
      }
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<String?> _showMajorDialog({
    required String title,
    String? initialName,
  }) {
    return showDialog<String>(
      context: context,
      builder: (context) =>
          _MajorDialog(title: title, initialName: initialName),
    );
  }

  Future<void> _editRombel(ClassRombel rombel, _MasterData data) async {
    final values = await showDialog<_RombelFormData>(
      context: context,
      builder: (context) => _RombelDialog(
        title: 'Edit Rombel',
        initialName: rombel.name,
        teachers: data.teachers,
        initialTeacherId: rombel.homeroomTeacherId,
        initialTeacherName: rombel.homeroomTeacherName,
      ),
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.updateRombel(
        id: rombel.id,
        name: values.name,
      );
      if (values.teacherId != rombel.homeroomTeacherId) {
        final saved = await _saveHomeroomTeacher(
          classId: rombel.id,
          className: values.name,
          teacherId: values.teacherId,
          data: data,
        );
        if (!saved && mounted) {
          _showMessage('Nama rombel disimpan tanpa perubahan wali kelas.');
        }
      }
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _assignHomeroomTeacher(
    ClassRombel rombel,
    _MasterData data,
  ) async {
    final selection = await showDialog<_HomeroomSelection>(
      context: context,
      builder: (context) => _HomeroomTeacherDialog(
        teachers: data.teachers,
        initialTeacherId: rombel.homeroomTeacherId,
        initialTeacherName: rombel.homeroomTeacherName,
      ),
    );
    if (!mounted || selection == null) return;
    await _saveHomeroomTeacher(
      classId: rombel.id,
      className: rombel.name,
      teacherId: selection.teacherId,
      data: data,
    );
    await _refresh();
  }

  Future<bool> _saveHomeroomTeacher({
    required int classId,
    required String className,
    required int? teacherId,
    required _MasterData data,
  }) async {
    final duplicateClasses = data.classLevels
        .expand((level) => level.majors)
        .expand((major) => major.rombels)
        .where(
          (item) =>
              item.id != classId &&
              item.homeroomTeacherId == teacherId &&
              teacherId != null,
        )
        .map((item) => item.name)
        .toList();
    var confirmMultiple = false;
    if (duplicateClasses.isNotEmpty) {
      confirmMultiple =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Guru sudah ditugaskan'),
              content: Text(
                'Guru ini sudah menjadi wali kelas untuk '
                '${duplicateClasses.join(', ')}. Tetap tugaskan ke '
                '$className?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Tetap tugaskan'),
                ),
              ],
            ),
          ) ??
          false;
      if (!confirmMultiple) return false;
    }

    try {
      await DatabaseService.instance.assignHomeroomTeacher(
        classId: classId,
        teacherId: teacherId,
        confirmMultiple: confirmMultiple,
      );
      return true;
    } catch (error) {
      _showMessage(error.toString());
      return false;
    }
  }

  Future<void> _deleteRombel(ClassRombel rombel) async {
    if (!await _confirmDelete(
      'Hapus rombel?',
      'Hapus "${rombel.name}"? Rombel yang sudah dipakai siswa, jadwal, atau riwayat tidak dapat dihapus.',
    )) {
      return;
    }
    try {
      await DatabaseService.instance.deleteRombel(rombel.id);
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<bool> _confirmDelete(String title, String message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _addSubject() async {
    final values = await _showFields(
      title: 'Tambah Mata Pelajaran',
      fields: const [
        _FieldSpec('Kode', 'P dasar'),
        _FieldSpec('Nama mata pelajaran', 'Pemrograman Dasar'),
      ],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.createSubject(
        code: values[0],
        name: values[1],
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _editSubject(Subject item) async {
    final values = await _showFields(
      title: 'Edit Mata Pelajaran',
      fields: const [
        _FieldSpec('Kode', ''),
        _FieldSpec('Nama mata pelajaran', ''),
      ],
      initialValues: [item.code, item.name],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.updateSubject(
        id: item.id,
        code: values[0],
        name: values[1],
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<List<String>?> _showFields({
    required String title,
    required List<_FieldSpec> fields,
    List<String>? initialValues,
  }) async {
    return showDialog<List<String>>(
      context: context,
      builder: (context) => _FieldsDialog(
        title: title,
        fields: fields,
        initialValues: initialValues,
      ),
    );
  }

  Future<void> _refresh() async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    _reload();
    setState(() {});
    await _dataFuture;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Data Master')),
      body: FutureBuilder<_MasterData>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Gagal memuat data: ${snapshot.error}'));
          }
          final data = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async {
              await _refresh();
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _section(
                  title: 'Kelas',
                  icon: Icons.groups,
                  onAdd: _addClassLevel,
                  children: data.classLevels
                      .map((level) => _levelTile(level, data))
                      .toList(),
                ),
                const SizedBox(height: 16),
                _section(
                  title: 'Mata Pelajaran',
                  icon: Icons.menu_book,
                  onAdd: _addSubject,
                  children: data.subjects
                      .map(
                        (item) => ListTile(
                          title: Text(item.name),
                          subtitle: Text(item.code),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => _editSubject(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required VoidCallback onAdd,
    required List<Widget> children,
  }) {
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            trailing: IconButton(
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ),
          if (children.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Belum ada data.'),
            )
          else
            ...children,
        ],
      ),
    );
  }

  Widget _levelTile(ClassLevel level, _MasterData data) {
    final title = level.gradeNumber == null
        ? level.name
        : '${level.name} (Kelas ${level.gradeNumber})';
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(Icons.school_outlined, color: Colors.deepPurple.shade700),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        children: [
          if (level.majors.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Belum ada jurusan pada tingkat ini.'),
            ),
          ...level.majors.map((major) => _majorTile(major, data)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: const [10, 11, 12].contains(level.gradeNumber)
                    ? () => _addMajor(level)
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('Tambah Jurusan'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _majorTile(ClassMajor major, _MasterData data) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(
          Icons.category_outlined,
          color: Colors.deepPurple.shade500,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                major.name,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            IconButton(
              tooltip: 'Edit jurusan',
              onPressed: () => _editMajor(major),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Hapus jurusan',
              onPressed: () => _deleteMajor(major),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
        children: [
          _rombelsTable(major, data),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed:
                    const [
                      'hotel',
                      'multimedia',
                      'mesin',
                    ].contains(major.name.trim().toLowerCase())
                    ? () => _addRombel(major, data)
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('Tambah Rombel'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rombelsTable(ClassMajor major, _MasterData data) {
    final borderColor = Theme.of(context).colorScheme.outlineVariant;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.deepPurple.shade50,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(9),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: const Row(
              children: [
                SizedBox(width: 38, child: Text('No')),
                Expanded(child: Text('Kelas / Wali Kelas')),
                SizedBox(
                  width: 136,
                  child: Text('Aksi', textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
          if (major.rombels.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Belum ada rombel.'),
            )
          else
            for (var index = 0; index < major.rombels.length; index++) ...[
              if (index > 0) Divider(height: 1, color: borderColor),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                child: Row(
                  children: [
                    SizedBox(width: 38, child: Text('${index + 1}')),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            major.rombels[index].name,
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                          Text(
                            'Wali kelas: '
                            '${major.rombels[index].homeroomTeacherName ?? 'Belum ditentukan'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (major.rombels[index].schoolYear.isNotEmpty)
                            Text(
                              major.rombels[index].schoolYear,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 136,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Atur wali kelas',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _assignHomeroomTeacher(
                              major.rombels[index],
                              data,
                            ),
                            icon: const Icon(Icons.person_outline, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Edit rombel',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                _editRombel(major.rombels[index], data),
                            icon: const Icon(Icons.edit_outlined, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Hapus rombel',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                _deleteRombel(major.rombels[index]),
                            icon: const Icon(Icons.delete_outline, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _MasterData {
  final List<ClassLevel> classLevels;
  final List<Subject> subjects;
  final List<Teacher> teachers;

  const _MasterData({
    required this.classLevels,
    required this.subjects,
    required this.teachers,
  });
}

class _RombelFormData {
  final String name;
  final int? teacherId;

  const _RombelFormData({required this.name, required this.teacherId});
}

class _RombelDialog extends StatefulWidget {
  final String title;
  final List<Teacher> teachers;
  final String initialName;
  final int? initialTeacherId;
  final String? initialTeacherName;

  const _RombelDialog({
    required this.title,
    required this.teachers,
    this.initialName = '',
    this.initialTeacherId,
    this.initialTeacherName,
  });

  @override
  State<_RombelDialog> createState() => _RombelDialogState();
}

class _RombelDialogState extends State<_RombelDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(text: widget.initialName);
  late int? _teacherId = widget.initialTeacherId;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nama rombel'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Nama rombel wajib diisi'
                    : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int?>(
                initialValue: _teacherId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pilih Wali Kelas',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Belum ditentukan'),
                  ),
                  if (widget.initialTeacherId != null &&
                      !widget.teachers.any(
                        (teacher) => teacher.id == widget.initialTeacherId,
                      ))
                    DropdownMenuItem<int?>(
                      value: widget.initialTeacherId,
                      child: Text(
                        widget.initialTeacherName ?? 'Guru tidak aktif',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ...widget.teachers.map(
                    (teacher) => DropdownMenuItem<int?>(
                      value: teacher.id,
                      child: Text(
                        teacher.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _teacherId = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _RombelFormData(
                name: _nameController.text.trim(),
                teacherId: _teacherId,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _HomeroomSelection {
  final int? teacherId;

  const _HomeroomSelection(this.teacherId);
}

class _HomeroomTeacherDialog extends StatefulWidget {
  final List<Teacher> teachers;
  final int? initialTeacherId;
  final String? initialTeacherName;

  const _HomeroomTeacherDialog({
    required this.teachers,
    required this.initialTeacherId,
    required this.initialTeacherName,
  });

  @override
  State<_HomeroomTeacherDialog> createState() => _HomeroomTeacherDialogState();
}

class _HomeroomTeacherDialogState extends State<_HomeroomTeacherDialog> {
  late int? _teacherId = widget.initialTeacherId;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pilih Wali Kelas'),
      content: SizedBox(
        width: 440,
        child: DropdownButtonFormField<int?>(
          initialValue: _teacherId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Data Guru'),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Belum ditentukan'),
            ),
            if (widget.initialTeacherId != null &&
                !widget.teachers.any(
                  (teacher) => teacher.id == widget.initialTeacherId,
                ))
              DropdownMenuItem<int?>(
                value: widget.initialTeacherId,
                child: Text(
                  widget.initialTeacherName ?? 'Guru tidak aktif',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ...widget.teachers.map(
              (teacher) => DropdownMenuItem<int?>(
                value: teacher.id,
                child: Text(teacher.name, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
          onChanged: (value) => setState(() => _teacherId = value),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, _HomeroomSelection(_teacherId)),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _MajorDialog extends StatefulWidget {
  final String title;
  final String? initialName;

  const _MajorDialog({required this.title, this.initialName});

  @override
  State<_MajorDialog> createState() => _MajorDialogState();
}

class _MajorDialogState extends State<_MajorDialog> {
  static const _officialMajors = ['Hotel', 'Multimedia', 'Mesin'];
  final _formKey = GlobalKey<FormState>();
  String? _major;

  @override
  void initState() {
    super.initState();
    _major = widget.initialName;
  }

  @override
  Widget build(BuildContext context) {
    final options = [..._officialMajors];
    final existing = widget.initialName;
    if (existing != null && !options.contains(existing)) options.add(existing);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: DropdownButtonFormField<String>(
            initialValue: _major,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Jurusan'),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Pilih jurusan'),
              ),
              ...options.map(
                (name) =>
                    DropdownMenuItem<String>(value: name, child: Text(name)),
              ),
            ],
            validator: (value) =>
                value == null ? 'Jurusan wajib dipilih' : null,
            onChanged: (value) => setState(() => _major = value),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _major);
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _FieldSpec {
  final String label;
  final String initialValue;

  const _FieldSpec(this.label, this.initialValue);
}

class _FieldsDialog extends StatefulWidget {
  final String title;
  final List<_FieldSpec> fields;
  final List<String>? initialValues;

  const _FieldsDialog({
    required this.title,
    required this.fields,
    this.initialValues,
  });

  @override
  State<_FieldsDialog> createState() => _FieldsDialogState();
}

class _FieldsDialogState extends State<_FieldsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = [
      for (var index = 0; index < widget.fields.length; index++)
        TextEditingController(
          text:
              widget.initialValues != null &&
                  index < widget.initialValues!.length
              ? widget.initialValues![index]
              : widget.fields[index].initialValue,
        ),
    ];
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < widget.fields.length; index++) ...[
                  if (index > 0) const SizedBox(height: 12),
                  TextFormField(
                    controller: _controllers[index],
                    decoration: InputDecoration(
                      labelText: widget.fields[index].label,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Wajib diisi'
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _controllers.map((controller) => controller.text.trim()).toList(),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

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
    if (gradeNumber == null || gradeNumber < 1 || gradeNumber > 13) {
      _showMessage('Nomor kelas harus berupa angka 1 sampai 13.');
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
    final values = await _showFields(
      title: 'Tambah Jurusan - ${level.name}',
      fields: const [_FieldSpec('Nama jurusan', 'Hotel')],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.createMajor(
        classLevelId: level.id,
        name: values[0],
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _editMajor(ClassMajor major) async {
    final values = await _showFields(
      title: 'Edit Jurusan',
      fields: const [_FieldSpec('Nama jurusan', '')],
      initialValues: [major.name],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.updateMajor(id: major.id, name: values[0]);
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

  Future<void> _addRombel(ClassMajor major) async {
    final values = await _showFields(
      title: 'Tambah Rombel - ${major.name}',
      fields: const [_FieldSpec('Nama rombel', 'X Hotel 1')],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.createRombel(
        majorId: major.id,
        name: values[0],
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
    }
  }

  Future<void> _editRombel(ClassRombel rombel) async {
    final values = await _showFields(
      title: 'Edit Rombel',
      fields: const [_FieldSpec('Nama rombel', '')],
      initialValues: [rombel.name],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.updateRombel(
        id: rombel.id,
        name: values[0],
      );
      await _refresh();
    } catch (error) {
      _showMessage(error.toString());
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

  Future<void> _addTeacher() async {
    try {
      final accounts = await DatabaseService.instance
          .getAvailableTeacherAccounts();
      if (!mounted) return;
      final values = await showDialog<_TeacherFormData>(
        context: context,
        builder: (context) => _TeacherDialog(accounts: accounts),
      );
      if (values == null) return;
      await DatabaseService.instance.createTeacher(
        name: values.name,
        userId: values.userId,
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

  Future<void> _editTeacher(Teacher item) async {
    final values = await _showFields(
      title: 'Edit Guru',
      fields: const [_FieldSpec('Nama guru', '')],
      initialValues: [item.name],
    );
    if (values == null) return;
    try {
      await DatabaseService.instance.updateTeacher(
        id: item.id,
        name: values[0],
        userId: item.userId,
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
                  children: data.classLevels.map(_levelTile).toList(),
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
                const SizedBox(height: 16),
                _section(
                  title: 'Guru',
                  icon: Icons.co_present,
                  onAdd: _addTeacher,
                  children: data.teachers
                      .map(
                        (item) => ListTile(
                          title: Text(item.name),
                          subtitle: Text(
                            item.username == null
                                ? 'Belum ditautkan ke akun login'
                                : 'Akun: @${item.username}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => _editTeacher(item),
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

  Widget _levelTile(ClassLevel level) {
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
          ...level.majors.map(_majorTile),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _addMajor(level),
                icon: const Icon(Icons.add),
                label: const Text('Tambah Jurusan'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _majorTile(ClassMajor major) {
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
          _rombelsTable(major),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _addRombel(major),
                icon: const Icon(Icons.add),
                label: const Text('Tambah Rombel'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rombelsTable(ClassMajor major) {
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
                Expanded(child: Text('Rombongan Belajar')),
                SizedBox(
                  width: 92,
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
                          Text(major.rombels[index].name),
                          if (major.rombels[index].schoolYear.isNotEmpty)
                            Text(
                              major.rombels[index].schoolYear,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 92,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'Edit rombel',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _editRombel(major.rombels[index]),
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

class _TeacherFormData {
  final String name;
  final int? userId;

  const _TeacherFormData({required this.name, required this.userId});
}

class _TeacherDialog extends StatefulWidget {
  final List<Map<String, dynamic>> accounts;

  const _TeacherDialog({required this.accounts});

  @override
  State<_TeacherDialog> createState() => _TeacherDialogState();
}

class _TeacherDialogState extends State<_TeacherDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  int? _userId;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Guru'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama guru'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Wajib diisi'
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _userId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Akun login (opsional)',
                  helperText: 'Akun dapat ditautkan sekarang atau nanti.',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Tidak ditautkan'),
                  ),
                  ...widget.accounts.map(
                    (account) => DropdownMenuItem<int?>(
                      value: (account['id'] as num).toInt(),
                      child: Text(
                        '${account['name']} (@${account['username']})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _userId = value),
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
              _TeacherFormData(
                name: _nameController.text.trim(),
                userId: _userId,
              ),
            );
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

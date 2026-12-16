import 'package:flutter/material.dart';

import '../models/schedule.dart';
import '../services/database_service.dart';
import 'teacher_import_screen.dart';

class TeacherManagementScreen extends StatefulWidget {
  static const routeName = '/teachers';

  const TeacherManagementScreen({super.key});

  @override
  State<TeacherManagementScreen> createState() =>
      _TeacherManagementScreenState();
}

class _TeacherManagementScreenState extends State<TeacherManagementScreen> {
  final _searchController = TextEditingController();
  late Future<List<Teacher>> _teachersFuture;
  String _statusFilter = 'Semua status';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reload() {
    _teachersFuture = DatabaseService.instance.getTeacherDirectory();
  }

  Future<void> _refresh() async {
    _reload();
    setState(() {});
    await _teachersFuture;
  }

  Future<void> _openImport() async {
    final imported = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const TeacherImportScreen()),
    );
    if (imported == true && mounted) await _refresh();
  }

  Future<void> _editTeacher({Teacher? teacher}) async {
    final form = await showDialog<_TeacherFormData>(
      context: context,
      builder: (context) => _TeacherFormDialog(teacher: teacher),
    );
    if (form == null) return;
    try {
      if (teacher == null) {
        await DatabaseService.instance.createTeacher(
          name: form.name,
          teacherNumber: form.teacherNumber,
          email: form.email,
          phone: form.phone,
          address: form.address,
          username: form.username,
          password: form.password,
        );
      } else {
        await DatabaseService.instance.updateTeacher(
          id: teacher.id,
          name: form.name,
          teacherNumber: form.teacherNumber,
          email: form.email,
          phone: form.phone,
          address: form.address,
          isActive: form.isActive,
          username: teacher.userId == null ? form.username : null,
          password: teacher.userId == null ? form.password : null,
        );
      }
      if (!mounted) return;
      await _refresh();
      _showMessage(
        teacher == null
            ? 'Data guru dan akun login berhasil dibuat.'
            : 'Data guru berhasil diperbarui.',
      );
    } catch (error) {
      _showMessage('Gagal menyimpan Data Guru: $error');
    }
  }

  Future<void> _setActive(Teacher teacher, bool isActive) async {
    final action = isActive ? 'mengaktifkan' : 'menonaktifkan';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${isActive ? 'Aktifkan' : 'Nonaktifkan'} akun guru?'),
        content: Text(
          'Yakin ingin $action akun ${teacher.name}? '
          'Tindakan ini juga mengubah status akun login yang tertaut.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isActive ? 'Aktifkan' : 'Nonaktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await DatabaseService.instance.updateTeacher(
        id: teacher.id,
        name: teacher.name,
        teacherNumber: teacher.teacherNumber,
        email: teacher.email,
        phone: teacher.phone,
        address: teacher.address,
        isActive: isActive,
      );
      await _refresh();
      _showMessage('Status akun guru berhasil diperbarui.');
    } catch (error) {
      _showMessage('Gagal mengubah status akun guru: $error');
    }
  }

  void _showDetails(Teacher teacher) {
    final isAvailable =
        teacher.isActive &&
        (teacher.userId == null || teacher.userIsActive != false);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(teacher.name),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detailRow('NIP/Kode Guru', _valueOrDash(teacher.teacherNumber)),
              _detailRow('Email', _valueOrDash(teacher.email)),
              _detailRow('Nomor HP', _valueOrDash(teacher.phone)),
              _detailRow('Alamat', _valueOrDash(teacher.address)),
              _detailRow(
                'Username',
                teacher.username == null ? '-' : '@${teacher.username}',
              ),
              _detailRow(
                'Status Akun',
                teacher.userId == null
                    ? 'Belum memiliki akun login'
                    : isAvailable
                    ? 'Aktif'
                    : 'Nonaktif',
              ),
            ],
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

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: Text(label)),
        Expanded(child: Text(value)),
      ],
    ),
  );

  String _valueOrDash(String value) => value.trim().isEmpty ? '-' : value;

  bool _isAvailable(Teacher teacher) =>
      teacher.isActive &&
      teacher.userId != null &&
      teacher.userIsActive == true;

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Guru'),
        actions: [
          IconButton(
            tooltip: 'Import Excel',
            onPressed: _openImport,
            icon: const Icon(Icons.upload_file),
          ),
        ],
      ),
      body: FutureBuilder<List<Teacher>>(
        future: _teachersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Gagal memuat Data Guru.\n${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            );
          }

          final teachers = snapshot.data ?? const <Teacher>[];
          final search = _searchController.text.trim().toLowerCase();
          final filtered = teachers.where((teacher) {
            final query = [
              teacher.name,
              teacher.teacherNumber,
              teacher.username ?? '',
            ].any((value) => value.toLowerCase().contains(search));
            final active = _isAvailable(teacher);
            return query &&
                (_statusFilter == 'Semua status' ||
                    (_statusFilter == 'Aktif' && active) ||
                    (_statusFilter == 'Nonaktif' && !active));
          }).toList();

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 340,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Cari nama, NIP/kode, atau username',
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
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        initialValue: _statusFilter,
                        decoration: const InputDecoration(
                          labelText: 'Filter status',
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Semua status',
                            child: Text('Semua status'),
                          ),
                          DropdownMenuItem(
                            value: 'Aktif',
                            child: Text('Aktif'),
                          ),
                          DropdownMenuItem(
                            value: 'Nonaktif',
                            child: Text('Nonaktif'),
                          ),
                        ],
                        onChanged: (value) => setState(
                          () => _statusFilter = value ?? 'Semua status',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openImport,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Import Excel'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text(
                        teachers.isEmpty
                            ? 'Belum ada data guru.'
                            : 'Tidak ada guru yang sesuai dengan pencarian atau filter.',
                      ),
                    ),
                  )
                else
                  for (final teacher in filtered)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Icon(
                            _isAvailable(teacher)
                                ? Icons.school_outlined
                                : Icons.person_off_outlined,
                          ),
                        ),
                        title: Text(teacher.name),
                        subtitle: Text(
                          'NIP/Kode: ${_valueOrDash(teacher.teacherNumber)}\n'
                          'Akun: ${teacher.username == null ? 'Belum ditautkan' : '@${teacher.username}'}',
                        ),
                        isThreeLine: true,
                        onTap: () => _showDetails(teacher),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'detail') _showDetails(teacher);
                            if (value == 'edit') _editTeacher(teacher: teacher);
                            if (value == 'link') _editTeacher(teacher: teacher);
                            if (value == 'active') {
                              _setActive(teacher, !_isAvailable(teacher));
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'detail',
                              child: Text('Detail guru'),
                            ),
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit data guru'),
                            ),
                            if (teacher.userId == null)
                              const PopupMenuItem(
                                value: 'link',
                                child: Text('Buat akun login'),
                              )
                            else
                              PopupMenuItem(
                                value: 'active',
                                child: Text(
                                  _isAvailable(teacher)
                                      ? 'Nonaktifkan akun'
                                      : 'Aktifkan akun',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editTeacher(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Tambah Guru'),
      ),
    );
  }
}

class _TeacherFormData {
  final String name;
  final String teacherNumber;
  final String email;
  final String phone;
  final String address;
  final String username;
  final String password;
  final bool isActive;

  const _TeacherFormData({
    required this.name,
    required this.teacherNumber,
    required this.email,
    required this.phone,
    required this.address,
    required this.username,
    required this.password,
    required this.isActive,
  });
}

class _TeacherFormDialog extends StatefulWidget {
  final Teacher? teacher;

  const _TeacherFormDialog({this.teacher});

  @override
  State<_TeacherFormDialog> createState() => _TeacherFormDialogState();
}

class _TeacherFormDialogState extends State<_TeacherFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _numberController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  late bool _isActive;

  bool get _isEditing => widget.teacher != null;

  @override
  void initState() {
    super.initState();
    final teacher = widget.teacher;
    _nameController = TextEditingController(text: teacher?.name ?? '');
    _numberController = TextEditingController(
      text: teacher?.teacherNumber ?? '',
    );
    _emailController = TextEditingController(text: teacher?.email ?? '');
    _phoneController = TextEditingController(text: teacher?.phone ?? '');
    _addressController = TextEditingController(text: teacher?.address ?? '');
    _usernameController.text = teacher?.username ?? '';
    _isActive = teacher == null ? true : teacher.isActive;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _numberController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi' : null;

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.sizeOf(context).width - 32).clamp(280.0, 520.0);
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Data Guru' : 'Tambah Guru dan Akun Login'),
      content: SizedBox(
        width: width,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _textField(
                  controller: _nameController,
                  label: 'Nama lengkap',
                  validator: _required,
                ),
                _textField(
                  controller: _numberController,
                  label: 'NIP/Kode Guru',
                ),
                _textField(
                  controller: _emailController,
                  label: 'Email',
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return null;
                    return RegExp(
                          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                        ).hasMatch(value.trim())
                        ? null
                        : 'Format email tidak valid';
                  },
                ),
                _textField(
                  controller: _phoneController,
                  label: 'Nomor HP',
                  keyboardType: TextInputType.phone,
                ),
                _textField(
                  controller: _addressController,
                  label: 'Alamat',
                  maxLines: 2,
                ),
                if (_isEditing && widget.teacher!.userId != null) ...[
                  _textField(
                    controller: _usernameController,
                    label: 'Username',
                    enabled: false,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Akun guru aktif'),
                    value: _isActive,
                    onChanged: (value) => setState(() => _isActive = value),
                  ),
                ] else ...[
                  if (_isEditing)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Profil ini belum memiliki akun login. Isi kredensial untuk membuat akun Guru.',
                        ),
                      ),
                    ),
                  _textField(
                    controller: _usernameController,
                    label: 'Username',
                    validator: (value) {
                      final username = value?.trim().toLowerCase() ?? '';
                      return RegExp(r'^[a-z0-9._-]{3,100}$').hasMatch(username)
                          ? null
                          : 'Username 3-100 karakter: huruf kecil, angka, titik, _ atau -';
                    },
                    autocorrect: false,
                  ),
                  _textField(
                    controller: _passwordController,
                    label: 'Password',
                    helperText: 'Minimal 8 karakter; akan di-hash di backend.',
                    obscureText: true,
                    validator: (value) =>
                        value != null &&
                            value.length >= 8 &&
                            value.length <= 128
                        ? null
                        : 'Password wajib 8-128 karakter',
                  ),
                  if (_isEditing)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Akun guru aktif'),
                      value: _isActive,
                      onChanged: (value) => setState(() => _isActive = value),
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
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _TeacherFormData(
                name: _nameController.text.trim(),
                teacherNumber: _numberController.text.trim(),
                email: _emailController.text.trim(),
                phone: _phoneController.text.trim(),
                address: _addressController.text.trim(),
                username: _usernameController.text.trim().toLowerCase(),
                password: _passwordController.text,
                isActive: _isActive,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    String? helperText,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enabled = true,
    bool autocorrect = true,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          helperText: helperText,
          isDense: true,
        ),
        validator: validator,
        keyboardType: keyboardType,
        obscureText: obscureText,
        enabled: enabled,
        autocorrect: autocorrect,
        maxLines: obscureText ? 1 : maxLines,
      ),
    );
  }
}

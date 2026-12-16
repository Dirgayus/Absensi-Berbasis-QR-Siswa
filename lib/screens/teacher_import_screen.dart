import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/database_service.dart';

class TeacherImportScreen extends StatefulWidget {
  const TeacherImportScreen({super.key});

  @override
  State<TeacherImportScreen> createState() => _TeacherImportScreenState();
}

class _TeacherImportScreenState extends State<TeacherImportScreen> {
  static const _headers = [
    'NIP/Kode Guru',
    'Nama Lengkap',
    'Email',
    'Nomor HP',
    'Alamat',
    'Status Akun',
    'Username',
    'Password',
  ];
  static const _maxFileBytes = 5 * 1024 * 1024;

  String? _fileName;
  List<Map<String, dynamic>> _sourceRows = [];
  Map<String, dynamic>? _validation;
  bool _isValidating = false;
  bool _isImporting = false;

  Future<void> _pickFile() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        withData: true,
      );
      if (selection == null) return;
      final file = selection.files.single;
      if (!file.name.toLowerCase().endsWith('.xlsx')) {
        throw const FormatException('Pilih file Excel dengan format .xlsx.');
      }
      if (file.size > _maxFileBytes) {
        throw const FormatException('Ukuran file maksimal 5 MB.');
      }
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('Isi file tidak dapat dibaca.');
      }
      final rows = _readRows(bytes);
      if (rows.isEmpty) {
        throw const FormatException('File Excel tidak memiliki data guru.');
      }
      if (rows.length > 100) {
        throw const FormatException('Maksimal 100 data guru per file.');
      }
      setState(() {
        _fileName = file.name;
        _sourceRows = rows;
        _validation = null;
      });
      await _validateRows();
    } on FormatException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      _showMessage('Gagal membaca file Excel: $error');
    }
  }

  List<Map<String, dynamic>> _readRows(Uint8List bytes) {
    final workbook = Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) {
      throw const FormatException('Workbook Excel tidak memiliki sheet.');
    }
    final sheet = workbook.tables.values.first;
    if (sheet.rows.isEmpty) {
      throw const FormatException('Sheet Excel kosong.');
    }
    final headers = sheet.rows.first.map(_cellText).map(_headerKey).toList();
    final columns = <String, int>{};
    for (var index = 0; index < headers.length; index++) {
      if (headers[index].isNotEmpty) {
        columns.putIfAbsent(headers[index], () => index);
      }
    }
    const headerKeys = {
      'teacher_number': 'NIP/Kode Guru',
      'name': 'Nama Lengkap',
      'email': 'Email',
      'phone': 'Nomor HP',
      'address': 'Alamat',
      'is_active': 'Status Akun',
      'username': 'Username',
      'password': 'Password',
    };
    for (final entry in headerKeys.entries) {
      if (!columns.containsKey(_headerKey(entry.value))) {
        throw FormatException('Kolom wajib tidak ditemukan: ${entry.value}');
      }
    }

    final result = <Map<String, dynamic>>[];
    for (final row in sheet.rows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final values = <String, dynamic>{};
      for (final entry in headerKeys.entries) {
        final column = columns[_headerKey(entry.value)]!;
        final cell = column < row.length ? row[column] : null;
        values[entry.key] = _cellText(cell).trim();
        values['_${entry.key}_is_text'] = cell?.value is TextCellValue;
      }
      result.add(values);
    }
    return result;
  }

  String _cellText(Data? cell) {
    final value = cell?.value;
    return switch (value) {
      TextCellValue() => value.value.text ?? '',
      IntCellValue() => value.value.toString(),
      DoubleCellValue() => value.value.toString(),
      DateCellValue() => value.toString(),
      DateTimeCellValue() => value.toString(),
      BoolCellValue() => value.value.toString(),
      FormulaCellValue() => '',
      _ => '',
    };
  }

  String _headerKey(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _validateRows() async {
    if (_sourceRows.isEmpty) return;
    setState(() => _isValidating = true);
    try {
      final requestRows = _sourceRows
          .map(
            (row) => Map<String, dynamic>.from(row)
              ..remove('_teacher_number_is_text')
              ..remove('_username_is_text')
              ..remove('_password_is_text')
              ..remove('_name_is_text')
              ..remove('_email_is_text')
              ..remove('_phone_is_text')
              ..remove('_address_is_text')
              ..remove('_is_active_is_text'),
          )
          .toList();
      final response = await DatabaseService.instance.validateTeacherImport(
        requestRows,
      );
      final rows = (response['rows'] as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      for (var index = 0; index < rows.length; index++) {
        final errors = List<String>.from(
          rows[index]['errors'] as List<dynamic>,
        );
        for (final key in const ['username', 'password']) {
          if (_sourceRows[index]['_${key}_is_text'] != true) {
            errors.add('$key harus disimpan sebagai teks di Excel.');
          }
        }
        if ((_sourceRows[index]['teacher_number'] as String).isNotEmpty &&
            _sourceRows[index]['_teacher_number_is_text'] != true) {
          errors.add('NIP/kode guru harus disimpan sebagai teks di Excel.');
        }
        if (errors.isNotEmpty) {
          rows[index]['errors'] = errors;
          rows[index]['valid'] = false;
        }
      }
      setState(() {
        _validation = {
          ...response,
          'rows': rows,
          'valid_count': rows.where((row) => row['valid'] == true).length,
          'invalid_count': rows.where((row) => row['valid'] != true).length,
        };
      });
    } catch (error) {
      _showMessage('Validasi guru gagal: $error');
    } finally {
      if (mounted) setState(() => _isValidating = false);
    }
  }

  Future<void> _confirmImport() async {
    final validation = _validation;
    if (validation == null) return;
    final validatedRows = (validation['rows'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final validIndexes = [
      for (var index = 0; index < validatedRows.length; index++)
        if (validatedRows[index]['valid'] == true) index,
    ];
    if (validIndexes.isEmpty) {
      _showMessage('Tidak ada data guru valid untuk diimpor.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Import Guru'),
        content: Text(
          'Buat ${validIndexes.length} profil guru beserta akun login? '
          'Password akan di-hash di backend dan tidak ditampilkan kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Proses Import'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isImporting = true);
    try {
      final rows = validIndexes.map((index) {
        final source = _sourceRows[index];
        return {
          for (final key in const [
            'teacher_number',
            'name',
            'email',
            'phone',
            'address',
            'username',
            'password',
          ])
            key: source[key],
        };
      }).toList();
      final result = await DatabaseService.instance.confirmTeacherImport(rows);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Import selesai'),
          content: Text(
            'Profil dan akun guru berhasil dibuat: '
            '${result['success_count'] ?? 0}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kembali ke Data Guru'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on TeacherImportConfirmationException catch (error) {
      if (error.payload['rows'] is List) {
        setState(() => _validation = error.payload);
      }
      _showMessage('Import guru gagal: ${error.message}');
    } catch (error) {
      _showMessage('Import guru gagal: $error');
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  Future<void> _cancelImport() async {
    if (_sourceRows.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan Import?'),
        content: const Text(
          'File dan hasil validasi akan dibuang. Belum ada akun yang dibuat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Lanjutkan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Batalkan Import'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() {
        _fileName = null;
        _sourceRows = [];
        _validation = null;
      });
    }
  }

  Future<void> _downloadTemplate() async {
    final workbook = Excel.createExcel();
    workbook.rename('Sheet1', 'Template Data Guru');
    final template = workbook['Template Data Guru'];
    template.appendRow(_headers.map(TextCellValue.new).toList());
    for (var index = 0; index < _headers.length; index++) {
      template.setColumnWidth(index, index == 4 ? 28 : 22);
      template
          .cell(CellIndex.indexByColumnRow(columnIndex: index, rowIndex: 0))
          .cellStyle = CellStyle(
        bold: true,
        backgroundColorHex: ExcelColor.fromHexString('#DDE5FF'),
      );
    }
    final example = workbook['Contoh Pengisian'];
    example.appendRow(_headers.map(TextCellValue.new).toList());
    example.appendRow([
      TextCellValue('19870001'),
      TextCellValue('Contoh Nama Guru'),
      TextCellValue('guru.contoh@sekolah.sch.id'),
      TextCellValue('081234567890'),
      TextCellValue('Alamat contoh'),
      TextCellValue('Aktif'),
      TextCellValue('guru.contoh'),
      TextCellValue('ContohPass123!'),
    ]);
    final instructions = workbook['Petunjuk'];
    instructions.appendRow([TextCellValue('Petunjuk Import Data Guru')]);
    instructions.appendRow([
      TextCellValue(
        'Isi data pada sheet Template Data Guru; satu guru per baris.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Nama, Username, dan Password wajib diisi. Password minimal 8 karakter.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'NIP/kode guru boleh kosong; jika diisi, nilainya tidak boleh duplikat.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue('Status Akun hanya boleh Aktif atau Nonaktif.'),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Username harus unik. Password hanya dikirim untuk dibuatkan akun dan tidak ditampilkan kembali.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Sheet Contoh Pengisian berisi data contoh dan tidak dibaca saat import.',
      ),
    ]);

    final bytes = workbook.encode();
    if (bytes == null) {
      _showMessage('Gagal membuat template Excel.');
      return;
    }
    try {
      await FilePicker.saveFile(
        dialogTitle: 'Simpan template Data Guru',
        fileName: 'template_import_data_guru.xlsx',
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
    } catch (error) {
      _showMessage('Gagal mengunduh template: $error');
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
    final rows = (_validation?['rows'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    return Scaffold(
      appBar: AppBar(title: const Text('Import Data Guru')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _isImporting ? null : _downloadTemplate,
                icon: const Icon(Icons.download_outlined),
                label: const Text('Download Template Excel'),
              ),
              FilledButton.icon(
                onPressed: _isImporting || _isValidating ? null : _pickFile,
                icon: const Icon(Icons.upload_file),
                label: const Text('Import Excel'),
              ),
            ],
          ),
          if (_fileName != null) ...[
            const SizedBox(height: 12),
            Text('File: $_fileName'),
          ],
          if (_isValidating) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Memvalidasi data guru pada server...'),
          ],
          if (_validation != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                _summaryChip('Total', _validation?['total']),
                _summaryChip('Valid', _validation?['valid_count']),
                _summaryChip('Tidak valid', _validation?['invalid_count']),
                _summaryChip('Duplikat', _validation?['duplicate_count']),
              ],
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              const Text('Tidak ada baris yang dapat ditampilkan.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Baris')),
                    DataColumn(label: Text('NIP/Kode')),
                    DataColumn(label: Text('Nama Guru')),
                    DataColumn(label: Text('Email')),
                    DataColumn(label: Text('Status Akun')),
                    DataColumn(label: Text('Username')),
                    DataColumn(label: Text('Validasi')),
                  ],
                  rows: rows.map((row) {
                    final valid = row['valid'] == true;
                    final errors = (row['errors'] as List<dynamic>? ?? const [])
                        .join('; ');
                    return DataRow(
                      cells: [
                        DataCell(Text('${row['row_number']}')),
                        DataCell(Text('${row['teacher_number'] ?? ''}')),
                        DataCell(Text('${row['name'] ?? ''}')),
                        DataCell(Text('${row['email'] ?? ''}')),
                        DataCell(
                          Text(row['is_active'] == true ? 'Aktif' : 'Nonaktif'),
                        ),
                        DataCell(Text('${row['username'] ?? ''}')),
                        DataCell(
                          Tooltip(
                            message: errors,
                            child: Text(
                              valid ? 'Valid' : errors,
                              style: TextStyle(
                                color: valid
                                    ? Colors.green.shade700
                                    : Colors.red.shade700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isImporting || _isValidating
                      ? null
                      : _validateRows,
                  icon: const Icon(Icons.preview_outlined),
                  label: const Text('Preview Data'),
                ),
                OutlinedButton.icon(
                  onPressed: _isImporting || _isValidating
                      ? null
                      : _cancelImport,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Batalkan Import'),
                ),
                FilledButton.icon(
                  onPressed: _isImporting || _isValidating
                      ? null
                      : _confirmImport,
                  icon: _isImporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_alt),
                  label: const Text('Proses Import'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryChip(String label, Object? value) =>
      Chip(label: Text('$label: ${value ?? 0}'));
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/api_service.dart';
import '../services/database_service.dart';

class StudentImportScreen extends StatefulWidget {
  const StudentImportScreen({super.key});

  @override
  State<StudentImportScreen> createState() => _StudentImportScreenState();
}

class _StudentImportScreenState extends State<StudentImportScreen> {
  static const _maxFileBytes = 5 * 1024 * 1024;
  static const _headers = [
    'NIS',
    'NISN',
    'Nama Siswa',
    'Jenis Kelamin',
    'Tempat Lahir',
    'Tanggal Lahir',
    'Alamat',
    'Nomor HP',
    'Nama Orang Tua/Wali',
    'Nomor HP Orang Tua/Wali',
    'Tahun Masuk',
    'Tahun Ajaran',
    'Tingkat Kelas',
    'Jurusan',
    'Nama Kelas',
  ];

  String? _fileName;
  List<Map<String, dynamic>> _sourceRows = [];
  Map<String, dynamic>? _validation;
  bool _isValidating = false;
  bool _isImporting = false;

  Future<void> _pickExcelFile() async {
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

      final rows = _readExcel(bytes);
      if (rows.isEmpty) {
        throw const FormatException('File Excel tidak memiliki data siswa.');
      }
      if (rows.length > 500) {
        throw const FormatException('Maksimal 500 baris siswa per file.');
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

  List<Map<String, dynamic>> _readExcel(Uint8List bytes) {
    final workbook = Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) {
      throw const FormatException('Workbook Excel tidak memiliki sheet.');
    }
    final sheet = workbook.tables.values.first;
    if (sheet.rows.isEmpty) {
      throw const FormatException('Sheet Excel kosong.');
    }

    final headers = sheet.rows.first.map(_cellText).map(_headerKey).toList();
    final columnByName = <String, int>{};
    for (var index = 0; index < headers.length; index++) {
      if (headers[index].isEmpty) continue;
      columnByName.putIfAbsent(headers[index], () => index);
    }

    int? findColumn(List<String> aliases) {
      for (final alias in aliases) {
        final index = columnByName[_headerKey(alias)];
        if (index != null) return index;
      }
      return null;
    }

    final columns = <String, int?>{
      'nis': findColumn(const ['NIS']),
      'nisn': findColumn(const ['NISN']),
      'name': findColumn(const ['Nama Siswa', 'Nama']),
      'gender': findColumn(const ['Jenis Kelamin', 'Gender']),
      'birth_place': findColumn(const ['Tempat Lahir']),
      'birth_date': findColumn(const ['Tanggal Lahir']),
      'address': findColumn(const ['Alamat']),
      'phone': findColumn(const ['Nomor HP', 'HP']),
      'grade_level': findColumn(const ['Tingkat Kelas', 'Tingkat']),
      'major': findColumn(const ['Jurusan']),
      'class_name': findColumn(const ['Nama Kelas', 'Kelas']),
      'parent_name': findColumn(const [
        'Nama Orang Tua/Wali',
        'Nama Orang Tua',
      ]),
      'parent_phone': findColumn(const [
        'Nomor HP Orang Tua/Wali',
        'Nomor HP Orang Tua',
      ]),
      'admission_year': findColumn(const ['Tahun Masuk']),
      'academic_year': findColumn(const ['Tahun Ajaran']),
    };
    for (final required in [
      'nis',
      'nisn',
      'name',
      'gender',
      'grade_level',
      'major',
      'class_name',
      'admission_year',
      'academic_year',
    ]) {
      if (columns[required] == null) {
        throw FormatException(
          'Kolom wajib tidak ditemukan: ${_labelFor(required)}',
        );
      }
    }

    final result = <Map<String, dynamic>>[];
    for (final row in sheet.rows.skip(1)) {
      if (row.every((cell) => _cellText(cell).trim().isEmpty)) continue;
      final nisColumn = columns['nis']!;
      final nisCell = nisColumn < row.length ? row[nisColumn] : null;
      final nisnColumn = columns['nisn'];
      final nisnCell = nisnColumn != null && nisnColumn < row.length
          ? row[nisnColumn]
          : null;
      final values = <String, dynamic>{};
      for (final entry in columns.entries) {
        final column = entry.value;
        final cell = column != null && column < row.length ? row[column] : null;
        values[entry.key] = entry.key == 'birth_date'
            ? _dateText(cell)
            : _cellText(cell).trim();
      }
      values['_nis_is_text'] = nisCell?.value is TextCellValue;
      values['_nisn_is_text'] = nisnCell?.value is TextCellValue;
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

  String _dateText(Data? cell) {
    final value = cell?.value;
    if (value is DateCellValue || value is DateTimeCellValue) {
      return value.toString().substring(0, 10);
    }
    if (value is IntCellValue || value is DoubleCellValue) {
      final serial = double.tryParse(value.toString());
      if (serial != null && serial >= 1 && serial <= 100000) {
        final date = DateTime.utc(
          1899,
          12,
          30,
        ).add(Duration(days: serial.floor()));
        return _formatDate(date);
      }
    }
    return _cellText(cell).trim();
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _headerKey(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  String _labelFor(String key) => switch (key) {
    'nis' => 'NIS',
    'name' => 'Nama Siswa',
    'gender' => 'Jenis Kelamin',
    'grade_level' => 'Tingkat Kelas',
    'major' => 'Jurusan',
    'class_name' => 'Nama Kelas',
    'admission_year' => 'Tahun Masuk',
    'academic_year' => 'Tahun Ajaran',
    _ => key,
  };

  Future<void> _validateRows() async {
    if (_sourceRows.isEmpty) return;
    setState(() => _isValidating = true);
    try {
      final payloadRows = _sourceRows
          .map(
            (row) => Map<String, dynamic>.from(row)
              ..remove('_nis_is_text')
              ..remove('_nisn_is_text'),
          )
          .toList();
      final response = await DatabaseService.instance.validateStudentImport(
        payloadRows,
      );
      final validatedRows = (response['rows'] as List<dynamic>)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      for (var index = 0; index < validatedRows.length; index++) {
        final errors = List<String>.from(
          validatedRows[index]['errors'] as List<dynamic>,
        );
        if (_sourceRows[index]['_nis_is_text'] != true) {
          errors.add(
            'NIS harus disimpan sebagai teks agar nol di depan tidak hilang',
          );
        }
        if ((_sourceRows[index]['nisn'] as String).isNotEmpty &&
            _sourceRows[index]['_nisn_is_text'] != true) {
          errors.add(
            'NISN harus disimpan sebagai teks agar nol di depan tidak hilang',
          );
        }
        if (errors.isNotEmpty) {
          validatedRows[index]['errors'] = errors;
          validatedRows[index]['valid'] = false;
        }
      }
      setState(() {
        _validation = {
          ...response,
          'rows': validatedRows,
          'valid_count': validatedRows
              .where((row) => row['valid'] == true)
              .length,
          'invalid_count': validatedRows
              .where((row) => row['valid'] != true)
              .length,
        };
      });
    } catch (error) {
      _showMessage('Validasi gagal: $error');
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
      _showMessage('Tidak ada data valid untuk diimpor.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Import'),
        content: Text(
          'Import ${validIndexes.length} siswa yang valid? '
          'Data tidak valid dan duplikat tidak akan disimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import Data'),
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
            'nis',
            'nisn',
            'name',
            'gender',
            'birth_place',
            'birth_date',
            'address',
            'phone',
            'parent_name',
            'parent_phone',
            'admission_year',
            'academic_year',
            'grade_level',
            'major',
            'class_name',
          ])
            key: source[key],
        };
      }).toList();
      final result = await DatabaseService.instance.confirmStudentImport(rows);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Import selesai'),
          content: Text(
            'Berhasil: ${result['success_count'] ?? 0}\n'
            'Gagal: ${result['failed_count'] ?? 0}',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kembali ke Data Siswa'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (error is StudentImportConfirmationException &&
          error.payload['rows'] is List) {
        setState(() {
          _validation = error.payload;
        });
      }
      _showMessage('Import gagal: $error');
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
          'File dan hasil validasi akan dibuang. Belum ada data yang disimpan.',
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
    workbook.rename('Sheet1', 'Template Siswa');
    final template = workbook['Template Siswa'];
    template.appendRow(_headers.map((value) => TextCellValue(value)).toList());
    for (var index = 0; index < _headers.length; index++) {
      template.setColumnWidth(index, index == 2 || index == 6 ? 26 : 20);
      template
          .cell(CellIndex.indexByColumnRow(columnIndex: index, rowIndex: 0))
          .cellStyle = CellStyle(
        bold: true,
        backgroundColorHex: ExcelColor.fromHexString('#DDE5FF'),
      );
    }

    final example = workbook['Contoh Pengisian'];
    example.appendRow(_headers.map((value) => TextCellValue(value)).toList());
    example.appendRow([
      TextCellValue('00001234'),
      TextCellValue('1234567890'),
      TextCellValue('Contoh Nama Siswa'),
      TextCellValue('Laki-laki'),
      TextCellValue('Bandung'),
      TextCellValue('2010-05-12'),
      TextCellValue('Alamat contoh'),
      TextCellValue('081234567890'),
      TextCellValue('Nama Orang Tua'),
      TextCellValue('081234567891'),
      TextCellValue('2025/2026'),
      TextCellValue('2026/2027'),
      TextCellValue('10'),
      TextCellValue('Hotel'),
      TextCellValue('X Hotel 1'),
    ]);
    final instructions = workbook['Petunjuk'];
    instructions.appendRow([TextCellValue('Petunjuk Import Data Siswa')]);
    instructions.appendRow([
      TextCellValue(
        'Isi data pada sheet Template Siswa, satu siswa per baris.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'NIS dan NISN harus disimpan sebagai teks agar nol di depan tidak hilang.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue('Tanggal lahir wajib menggunakan format YYYY-MM-DD.'),
    ]);
    instructions.appendRow([
      TextCellValue('Jenis kelamin: Laki-laki atau Perempuan.'),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Tingkat kelas: X, XI, atau XII; jurusan: Hotel, Multimedia, atau Mesin.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Tahun Masuk dan Tahun Ajaran harus tersedia pada Data Tahun Ajaran.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Nama kelas, tingkat, jurusan, dan tahun ajaran harus cocok dengan Data Master.',
      ),
    ]);
    instructions.appendRow([
      TextCellValue(
        'Sheet Contoh Pengisian hanya contoh dan tidak dibaca saat import.',
      ),
    ]);

    final bytes = workbook.encode();
    if (bytes == null) {
      _showMessage('Gagal membuat template Excel.');
      return;
    }
    try {
      await FilePicker.saveFile(
        dialogTitle: 'Simpan template Excel',
        fileName: 'template_import_siswa.xlsx',
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
    } catch (error) {
      _showMessage('Gagal mengunduh template: $error');
    }
  }

  Future<void> _downloadErrorReport() async {
    final rows = (_validation?['rows'] as List<dynamic>? ?? const [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .where((row) => row['valid'] != true)
        .toList();
    if (rows.isEmpty) {
      _showMessage('Tidak ada baris bermasalah untuk dilaporkan.');
      return;
    }
    String quote(Object? value) =>
        '"${(value?.toString() ?? '').replaceAll('"', '""')}"';
    final lines = <String>[
      [
        'Baris',
        'NIS',
        'NISN',
        'Nama Siswa',
        'Kelas',
        'Kesalahan',
      ].map(quote).join(','),
      ...rows.map(
        (row) => [
          row['row_number'],
          row['nis'],
          row['nisn'],
          row['name'],
          row['class_name'],
          (row['errors'] as List<dynamic>).join('; '),
        ].map(quote).join(','),
      ),
    ];
    final bytes = Uint8List.fromList([
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(lines.join('\r\n')),
    ]);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: 'laporan_kesalahan_import.csv',
              mimeType: 'text/csv',
            ),
          ],
          title: 'Laporan Kesalahan Import',
        ),
      );
    } catch (error) {
      _showMessage('Gagal membuat laporan kesalahan: $error');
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
    final validation = _validation;
    final rows = (validation?['rows'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    return Scaffold(
      appBar: AppBar(title: const Text('Import Data Siswa')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isImporting ? null : _downloadTemplate,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Download Template Excel'),
                ),
                FilledButton.icon(
                  onPressed: _isImporting || _isValidating
                      ? null
                      : _pickExcelFile,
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
              const Text('Memvalidasi data dengan server...'),
            ],
            if (validation != null) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _summaryChip('Total', validation['total']),
                  _summaryChip('Valid', validation['valid_count']),
                  _summaryChip('Tidak valid', validation['invalid_count']),
                  _summaryChip('Duplikat', validation['duplicate_count']),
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
                      DataColumn(label: Text('NIS')),
                      DataColumn(label: Text('NISN')),
                      DataColumn(label: Text('Nama Siswa')),
                      DataColumn(label: Text('Jenis Kelamin')),
                      DataColumn(label: Text('Tingkat')),
                      DataColumn(label: Text('Jurusan')),
                      DataColumn(label: Text('Nama Kelas')),
                      DataColumn(label: Text('Tahun Masuk')),
                      DataColumn(label: Text('Tahun Ajaran')),
                      DataColumn(label: Text('Status Validasi')),
                    ],
                    rows: rows.map((row) {
                      final valid = row['valid'] == true;
                      final errors =
                          (row['errors'] as List<dynamic>? ?? const []).join(
                            '; ',
                          );
                      return DataRow(
                        cells: [
                          DataCell(Text('${row['row_number']}')),
                          DataCell(Text('${row['nis'] ?? ''}')),
                          DataCell(Text('${row['nisn'] ?? ''}')),
                          DataCell(Text('${row['name'] ?? ''}')),
                          DataCell(Text('${row['gender'] ?? ''}')),
                          DataCell(Text('${row['grade_level'] ?? ''}')),
                          DataCell(Text('${row['major'] ?? ''}')),
                          DataCell(Text('${row['class_name'] ?? ''}')),
                          DataCell(Text('${row['admission_year'] ?? ''}')),
                          DataCell(Text('${row['academic_year'] ?? ''}')),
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
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isImporting || _isValidating
                        ? null
                        : () => _validateRows(),
                    icon: const Icon(Icons.preview_outlined),
                    label: const Text('Preview Data'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _downloadErrorReport,
                    icon: const Icon(Icons.error_outline),
                    label: const Text('Download Laporan Kesalahan'),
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
      ),
    );
  }

  Widget _summaryChip(String label, Object? value) =>
      Chip(label: Text('$label: ${value ?? 0}'));
}

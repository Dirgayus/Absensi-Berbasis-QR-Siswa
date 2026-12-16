import 'package:flutter_test/flutter_test.dart';

import 'package:absensi_qr/models/student.dart';

void main() {
  test('student profile fields round-trip through the database map', () {
    const student = Student(
      id: 7,
      name: 'Siswa Contoh',
      nis: '00001234',
      className: 'X Hotel 1',
      classId: 30,
      qrCode: '00001234',
      gender: 'Laki-laki',
      birthPlace: 'Bandung',
      birthDate: '2010-05-12',
      address: 'Alamat siswa',
      phone: '081234567890',
      email: 'siswa@example.test',
      parentName: 'Orang Tua',
      parentPhone: '081234567891',
      parentWhatsappOptIn: true,
    );

    final restored = Student.fromMap(student.toMap());

    expect(restored.classId, student.classId);
    expect(restored.gender, student.gender);
    expect(restored.birthPlace, student.birthPlace);
    expect(restored.birthDate, student.birthDate);
    expect(restored.address, student.address);
    expect(restored.phone, student.phone);
    expect(restored.email, student.email);
    expect(restored.parentName, student.parentName);
    expect(restored.parentPhone, student.parentPhone);
    expect(restored.parentWhatsappOptIn, isTrue);
  });
}

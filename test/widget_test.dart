import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:absensi_qr/main.dart';
import 'package:absensi_qr/screens/chat_screen.dart';
import 'package:absensi_qr/screens/dashboard_screen.dart';

void main() {
  testWidgets('Counter increments smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const AbsensiQrApp());
    expect(find.text('Absensi Siswa QR'), findsOneWidget);
  });

  testWidgets('Floating chat button opens the chat screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: const DashboardScreen(role: 'Guru'),
        routes: {
          ChatScreen.routeName: (context) =>
              const ChatScreen(role: 'Guru'),
        },
      ),
    );

    await tester.tap(find.byTooltip('Buka Chat Bot'));
    await tester.pumpAndSettle();

    expect(find.text('Chat Bot — Guru'), findsOneWidget);
    expect(find.text('Tulis pertanyaan...'), findsOneWidget);
  });
}

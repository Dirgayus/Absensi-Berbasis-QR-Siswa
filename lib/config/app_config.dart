class AppConfig {
  AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://absensi-berbasis-qr-siswa-yv1e.vercel.app',
  );

  static bool get useApi => apiBaseUrl.trim().isNotEmpty;
}

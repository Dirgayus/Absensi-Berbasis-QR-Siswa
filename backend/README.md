# Absensi QR API

REST API Node.js untuk aplikasi Flutter. Database cloud yang digunakan adalah
PostgreSQL di Supabase; phpMyAdmin hanya mengelola MySQL dan tidak menjadi
koneksi aplikasi.

## Schema Supabase

Backend memakai schema PostgreSQL `absensi_qr` yang sudah ada di project.
Struktur live berbeda dari snapshot `../sql/supabase_absensi_qr_schema.sql`.
Pemeriksaan pada 2026-11-25 menemukan tabel akun `users` dan `schedules`, tetapi
belum ada tabel profil `teachers` maupun `guru`. Karena itu **jangan jalankan
ulang snapshot SQL tersebut** pada database live. Jalankan migrasi khusus
`../sql/migrate_teacher_profiles.sql` untuk menambahkan tabel `teachers` dan
menautkan akun guru serta jadwal yang sudah ada tanpa menghapus data.

QR siswa pada aplikasi saat ini berisi NIS. Di database live NIS disimpan pada
`students.student_number`, sehingga endpoint mengembalikan nomor tersebut
sebagai `qr_code` dan tidak menulis ke tabel QR yang terkait sesi. Jalankan
migrasi `../sql/migrate_student_guardian_fields.sql` satu kali di SQL Editor
Supabase sebelum memakai field wali; migrasi ini menambahkan kolom opsional
`parent_name` dan `parent_phone` ke `students`.

Sebelum memakai Data Master Kelas bertingkat, jalankan
`../sql/migrate_class_hierarchy.sql` satu kali di SQL Editor Supabase. Migrasi
ini mempertahankan baris `classes` yang sudah ada sebagai rombel dan membuat
relasi tingkat kelas → jurusan → rombel. Jangan jalankan snapshot schema untuk
mengganti schema live.

Jika rombel dengan nama yang sama perlu digunakan pada jurusan atau tingkat
yang berbeda dalam tahun ajaran yang sama, jalankan
`../sql/migrate_class_name_uniqueness.sql` setelah migrasi hierarki kelas.
Migrasi ini hanya menghapus batasan unik lama pada nama rombel dan tahun ajaran;
indeks unik per jurusan dan tahun ajaran tetap berlaku.

Penugasan wali kelas dan import Excel memakai relasi serta kolom tambahan yang
nullable. Setelah memeriksa struktur project Supabase, tinjau lalu jalankan
`../sql/migrate_homeroom_and_student_import.sql` secara manual di SQL Editor.
Migrasi ini tidak menghapus atau mengubah baris yang sudah ada. Jangan
menjalankannya otomatis dari aplikasi atau deployment.

Pengelolaan NISN dan riwayat penempatan tahunan memakai migrasi
`../sql/migrate_student_enrollments.sql`. Sebelum menjalankannya, buat backup
database dan tinjau data NISN serta jurusan di skema live. Migrasi dapat
memindahkan satu siswa TKR yang sudah dikonfirmasi sebagai Hotel ke satu-satunya
rombel Hotel aktif dengan tingkat dan tahun ajaran yang sama. Jika rombel tidak
ada, ada lebih dari satu pilihan, atau ada TKR lain yang perlu ditinjau, migrasi
berhenti tanpa menyelesaikan transaksi. Kelas TKR lama dan data absensi tetap
dipertahankan. Skrip membuat `student_enrollments`, indeks unik NISN, serta
mengisi histori awal dari kelas siswa sekarang. Jalankan manual melalui SQL
Editor Supabase; jangan otomatis dari API atau deployment.

## API Data Siswa dan Kenaikan Kelas

Endpoint berikut membutuhkan bearer token. Endpoint perubahan siswa, daftar
alumni, tahun ajaran, penempatan, serta promosi hanya dapat dipakai oleh admin.
Guru tetap dibatasi ke siswa/kelas yang menjadi tanggung jawabnya.

| Method | Path | Fungsi |
| --- | --- | --- |
| `GET` | `/students?status=aktif&search=...&class_id=...&grade_level=...&major=...` | Daftar siswa dan filter; admin dapat memakai `status=all` |
| `GET` | `/students/:id` | Detail siswa |
| `POST` | `/students` | Tambah siswa; NISN opsional, jenis pendaftaran dan tahun masuk diterima |
| `PUT` | `/students/:id` | Ubah data siswa aktif |
| `PATCH` | `/students/:id/status` | Ubah status tanpa menghapus siswa/absensi |
| `GET` | `/students/:id/class-history` | Riwayat penempatan berdasarkan tahun ajaran |
| `GET` | `/alumni` | Daftar siswa berstatus lulus |
| `GET` | `/academic-years` | Tahun ajaran untuk form dan promosi |
| `GET` | `/classes?academic_year_id=ID&include_inactive=true` | Kelas asal historis; parameter ini admin-only |
| `GET` | `/student-enrollments?academic_year_id=ID&class_id=ID&major=Hotel` | Daftar penempatan tahunan |
| `GET` | `/attendance/roster?date=YYYY-MM-DD` | Roster historis untuk laporan tanggal tersebut |
| `POST` | `/class-promotions/preview` | Validasi/preview semua keputusan promosi |
| `POST` | `/class-promotions/commit` | Simpan perubahan massal dalam satu transaksi PostgreSQL |

Contoh body preview dan commit (keduanya memakai struktur request yang sama):

```json
{
  "source_academic_year_id": 1,
  "target_academic_year_id": 2,
  "source_class_id": 10,
  "decisions": [
    {
      "student_id": 42,
      "outcome": "naik",
      "destination_class_id": 20
    }
  ]
}
```

Nilai `outcome`: `naik`, `tidak_naik`, `lulus`, `pindah`, atau `keluar`.
`destination_class_id` wajib untuk siswa yang naik/tetap bersekolah dan harus
berasal dari tahun tujuan, tingkat yang benar, serta jurusan yang sama. Jalankan
`preview` terlebih dahulu; UI baru mengirim `commit` setelah admin menyetujui
ringkasannya. Server mengulang validasi di dalam transaksi sebelum menulis.

### Pengujian Postman

1. Login melalui `POST /auth/login`, lalu simpan token sebagai Bearer token.
2. Jalankan `GET /academic-years` dan `GET /classes?academic_year_id=ID`.
3. Uji `POST /students` dengan kelas X jurusan Hotel, Multimedia, dan Mesin;
   ulangi dengan kelas XI dan jenis pendaftaran `Siswa Pindahan`.
4. Uji pencarian/filter di `GET /students`, `PUT /students/:id`,
   `PATCH /students/:id/status`, dan `GET /students/:id/class-history`.
5. Siapkan kelas tujuan untuk tahun ajaran berikutnya; uji preview untuk X→XI,
   XI→XII, XII→Alumni, siswa tetap, pindah, dan keluar.
6. Pastikan preview invalid tidak dapat di-commit. Uji commit valid dan cek
   `student_enrollments`, `class_promotion_histories`, dan status siswa.
7. Panggil endpoint admin menggunakan token guru dan pastikan server membalas
   `403`.
8. Catat ID/baris absensi sebelum promosi, lalu cek kembali `GET /attendance`
   dan `GET /attendance/roster?date=...`; kelas/tahun laporan harus berasal dari
   sesi absensi, bukan kelas siswa yang terbaru.

Tes lokal backend: `npm test` dari direktori `backend`. Tes otomatis memakai
pool PostgreSQL tiruan; tes tersebut tidak membuktikan koneksi ke project
Supabase live. Migrasi dan validasi data live tetap harus dilakukan secara
terkontrol oleh admin database.

## Chat AI Gemini

`POST /ai/chat` memerlukan token Admin atau Guru. Backend memakai SDK resmi
`@google/genai` dan model `GEMINI_MODEL` (default `gemini-2.5-flash`). Pesan
dibatasi 2.000 karakter dan riwayat maksimal 10 pesan.

Sebelum menjalankan backend lokal, isi `GEMINI_API_KEY` di `backend/.env` dengan
API key dari Google AI Studio. Jangan pernah menaruh key di Flutter, repository,
atau log. Untuk deployment Vercel/Render, atur `GEMINI_API_KEY` dan opsional
`GEMINI_MODEL` pada environment variables platform, kemudian deploy ulang backend.
SDK Gemini memerlukan Node.js 22 atau lebih baru.

Chatbot hanya menerima konteks baca-saja yang dibuat backend: jadwal aktif dan
ringkasan jumlah absensi tujuh hari terakhir. Data Guru dibatasi ke jadwal
miliknya dan kelas yang diajarnya atau menjadi wali kelas; Admin mendapat
ringkasan seluruh sekolah. Konteks tidak menyertakan identitas pribadi siswa,
dan chatbot tidak dapat menjalankan SQL, mengubah data, atau mengakses WhatsApp.
Jika API key belum diatur, endpoint membalas `503` dengan pesan konfigurasi yang
aman. Tes otomatis memakai provider tiruan dan tidak memerlukan API key nyata.

## Menyiapkan Supabase

1. Buat project Supabase.
2. Buka **Connect** di dashboard, lalu salin connection string PostgreSQL
   dengan mode **Session pooler** untuk backend Node.js yang berjalan terus.
3. Unduh sertifikat CA database dari **Project Settings → Database → SSL
   Configuration** di dashboard Supabase. Simpan file PEM tersebut sebagai
   `backend/supabase-ca.crt`. Backend memverifikasi CA dan nama host; jangan
   menonaktifkan verifikasi TLS. Pengaturan SSL pada URL koneksi dihapus oleh
   loader agar tidak menimpa CA yang dikonfigurasi.
4. Jangan jalankan file SQL snapshot lama pada project yang sudah memiliki
   schema live.
5. Salin `.env.example` menjadi `.env`, lalu isi `DATABASE_URL` dengan connection
   string tadi dan ganti `AUTH_SECRET` dengan string acak minimal 32 karakter.
   Atur `SUPABASE_CA_CERT=./supabase-ca.crt` jika lokasi file CA berbeda.
   Jangan commit atau membagikan `.env` maupun file sertifikat.
6. Jalankan API:

   ```powershell
   npm install
   npm start
   ```

`DATABASE_URL` adalah kredensial database backend. Jangan menaruh database
password atau Supabase `service_role` key di aplikasi Flutter. API melakukan tes koneksi PostgreSQL sebelum mulai mendengarkan pada port
`3000`. Jika CA, URL, atau koneksi salah, proses akan gagal dengan pesan error
agar masalahnya terlihat langsung di terminal. API memakai koneksi terenkripsi
dan memverifikasi sertifikat server.

## Deployment online dengan Render

1. Push repository ke GitHub.
2. Di Render, pilih **New > Blueprint** lalu pilih repository ini.
3. Isi environment variable:
   - `DATABASE_URL`: connection string Session pooler Supabase.
   - `SUPABASE_CA_CERT`: isi seluruh isi `backend/supabase-ca.crt`, termasuk baris
     `-----BEGIN CERTIFICATE-----` dan `-----END CERTIFICATE-----`.
   - `AUTH_SECRET`: Render dapat menghasilkan nilainya otomatis.
4. Tunggu deployment selesai lalu buka `https://nama-layanan.onrender.com/health`.
   Respons yang benar adalah `{"ok":true}`.
5. Bangun APK Android dengan URL publik backend:

   ```powershell
   flutter build apk --release --dart-define=API_BASE_URL=https://nama-layanan.onrender.com
   ```

APK yang dihasilkan dapat dibuka dari HP di mana pun melalui internet. Tidak
perlu lagi menggunakan IP LAN atau `localhost`.

## Data awal yang dibutuhkan

Untuk fitur tambah kelas dan jadwal, pastikan tahun ajaran dan semester sudah
tersedia. Contoh berikut aman dijalankan bila data tersebut belum ada:

```sql
INSERT INTO absensi_qr.academic_years
  (name, start_date, end_date, is_active)
VALUES
  ('2026/2027', '2026-07-01', '2027-06-30', TRUE)
ON CONFLICT (name) DO NOTHING;

INSERT INTO absensi_qr.semesters
  (academic_year_id, name, start_date, end_date, is_active)
SELECT id, 'Ganjil', '2026-07-01', '2026-12-31', TRUE
FROM absensi_qr.academic_years
WHERE name = '2026/2027'
ON CONFLICT (academic_year_id, name) DO NOTHING;
```

Ganti nama dan tanggal sesuai tahun ajaran sekolah. Jika tahunnya sudah ada,
pastikan `name` pada form kelas/jadwal sama persis dengan nilai database.
Tambahkan mata pelajaran dan akun admin/guru melalui aplikasi/CLI. Akun guru
dapat ditautkan ke profil pada tabel `teachers` melalui `user_id`. Pengelolaan
profil dan akun guru tersedia di menu Data Guru pada dashboard. Jadwal dan sesi
menggunakan ID profil guru, bukan ID akun pengguna.

Sebelum menggunakan Data Guru atau Jadwal, jalankan sekali migrasi
`../sql/migrate_teacher_profiles.sql` melalui SQL Editor Supabase. Migrasi ini
membuat profil untuk akun ber-role `teacher` yang sudah ada dan mempertahankan
tautan jadwal dengan menyamakan ID profil awal dengan ID akun guru.

Schema Supabase tidak mengimpor isi MySQL/phpMyAdmin. Data lama harus diekspor
dan dimigrasikan terpisah dengan pemetaan relasi. File
`../sql/mysql_schema.sql` tetap khusus untuk MySQL/phpMyAdmin.

Endpoint dan contoh Postman di bawah memakai pemetaan API ke schema
`absensi_qr`. File
`../sql/mysql_schema.sql` tetap khusus MySQL/phpMyAdmin.

### Menyiapkan akun admin

Di PowerShell, dari folder `backend`, jalankan:

```powershell
.\setup-admin.ps1
```

Masukkan password minimal 8 karakter saat diminta. Input password tidak
ditampilkan dan tidak disimpan ke file. Script membuat username `admin`;
jika username itu sudah ada, password diganti dan akun diaktifkan kembali
dengan peran admin. Pastikan `DATABASE_URL` di `.env` menunjuk ke project
Supabase yang benar. Setelah berhasil, login dari aplikasi dengan username
`admin` dan password yang baru dimasukkan.

## Endpoint

- `GET /health`
- `POST /auth/login`
- `POST /auth/register`
- `POST /ai/chat` (Admin/Guru; konteks data baca-saja dibatasi oleh server)
- `GET /users`, `POST /users` (admin only)
- `GET /students`
- `GET /students/:id`
- `GET /students/lookup?qr=...`
- `POST /students`
- `POST /students/import/validate` (admin only)
- `POST /students/import/confirm` (admin only)
- `PUT /students/:id`
- `DELETE /students/:id`
- `GET /attendance`
- `GET /attendance/exists?studentId=1&date=2026-04-30`
- `POST /attendance`
- `PUT /attendance/:id` (admin only)
- `GET /webhooks/whatsapp` (Meta webhook verification)
- `POST /webhooks/whatsapp` (signed Meta delivery updates)
- `GET /notifications/whatsapp?status=sent` (admin only)
- `POST /notifications/whatsapp/:id/retry` (admin only; safe 429 retry only)
- `GET /classes`, `POST /classes`
- `PUT /classes/:id/homeroom-teacher` (admin only)
- `GET /academic-years` (admin only)
- `POST /academic-years/next` (admin only; creates the next year and copies active class structure)
- `GET /subjects`, `POST /subjects`
- `GET /teachers` (guru aktif; admin dapat menambahkan `?include_inactive=true`)
- `POST /teachers`, `PUT /teachers/:id` (admin only)
- `POST /teachers/import/validate`, `POST /teachers/import/confirm` (admin only)
- `GET /teacher-accounts` (admin only; lists teacher accounts not linked to a profile)
- `GET /schedules`, `POST /schedules`
- `GET /sessions?date=YYYY-MM-DD` (authentication required)
- `POST /sessions/generate` (authentication required)
- `PATCH /sessions/:id/status` (authentication required)
- `GET /notifications/whatsapp?status=sent` (admin only)

`POST /academic-years/next` menerima `{ "source_year_id": 1 }` dan menyiapkan
tahun berikutnya dengan menggeser tanggal satu tahun, misalnya `2026/2027`
menjadi `2027/2028`. Endpoint juga menyalin struktur rombel aktif ke tahun baru,
tanpa menyalin siswa, jadwal, atau wali kelas. Permintaan dapat diulang tanpa
membuat tahun atau rombel duplikat.

Untuk demonstrasi tugas, endpoint siswa memenuhi CRUD lengkap: GET semua data,
GET berdasarkan ID, POST, PUT, dan DELETE.

Contoh body untuk `POST /students` dan `PUT /students/:id`:

```json
{
  "name": "Nama Siswa",
  "nis": "12345",
  "class_name": "X Hotel 1",
  "qr_code": "12345",
  "parent_name": "Nama Wali",
  "parent_phone": "628123456789"
}
```

Import menerima `{ "rows": [...] }`, maksimal 500 baris dalam satu permintaan.
Jalankan `POST /students/import/validate` sebelum meminta konfirmasi. Backend
mencocokkan kelas aktif pada tahun ajaran aktif, memeriksa duplikasi NIS dan
NISN (termasuk NISN tanpa membedakan kapital/spasi), mencocokkan tahun masuk
dengan data tahun ajaran, serta memeriksa tahun ajaran, jenis kelamin, tingkat
10–12, dan jurusan Hotel/Multimedia/Mesin. Template Flutter `.xlsx` berisi
sheet template, contoh pengisian, dan petunjuk. NIS dan NISN harus disimpan
sebagai teks agar nol di depan tidak hilang. `POST
/students/import/confirm` memvalidasi ulang dan menyimpan seluruh baris valid
dalam satu transaksi; bila ada perubahan atau konflik, tidak ada baris yang
disimpan. Kedua endpoint hanya menerima token Admin.

Import Data Guru menerima `{ "rows": [...] }`, maksimal 100 baris per permintaan.
Template Excel menyediakan kolom NIP/kode guru, nama, email, telepon, alamat,
status akun, username, dan password. Nama, username, dan password wajib diisi;
status akun hanya `Aktif` atau `Nonaktif`, dan password minimal 8 karakter.
NIP/kode guru boleh kosong. Endpoint validasi memeriksa format dan duplikasi
username maupun NIP/kode guru; endpoint konfirmasi memvalidasi ulang dan membuat
akun role `teacher` serta profil guru dalam satu transaksi. Password hanya
disimpan sebagai hash `scrypt` dan tidak dikembalikan pada respons API.

Guru hanya menerima data siswa, kelas, dan absensi untuk kelas yang terkait
dengan jadwal mengajarnya atau penugasan wali kelasnya. Penetapan guru wali
kelas menggunakan ID profil dari Data Guru; backend menolak guru yang tidak
aktif dan meminta konfirmasi jika guru sudah ditugaskan ke kelas lain pada
tahun ajaran yang sama.

Tes di Postman/API Client:

1. `GET http://localhost:3000/students`
2. `POST http://localhost:3000/students` dengan body JSON di atas.
3. Gunakan `id` dari respons POST untuk `GET /students/:id`.
4. `PUT /students/:id` dengan body JSON yang sudah diubah.
5. `DELETE /students/:id`, lalu ulangi GET berdasarkan ID untuk memastikan
   server mengembalikan `404`.

Screenshot yang relevan untuk laporan: tabel `students` di Supabase, route dan
kode CRUD ini, respons Postman untuk tiap method, serta perubahan baris data
setelah POST/PUT/DELETE.

`GET /sessions`, `POST /sessions/generate`, dan `PATCH /sessions/:id/status`
memerlukan header `Authorization: Bearer <token>` yang diperoleh dari
`POST /auth/login`. Guru hanya dapat melihat dan mengubah sesi yang ditugaskan
kepadanya; admin dapat melihat semua sesi. Password pada kolom
`users.password_hash` memakai format `scrypt$salt$derivedKey`.

Sebelum mencatat absensi, generate sesi untuk tanggal tersebut lalu ubah status
sesi menjadi `ongoing`. `POST /attendance` hanya menyimpan absensi untuk siswa
yang kelasnya cocok dengan jadwal sesi. Jika aplikasi tidak mengirim
`session_id`, API hanya memilih otomatis bila tepat satu sesi aktif cocok;
jika ada beberapa atau tidak ada sesi aktif, API mengembalikan pesan validasi.

## Membuat akun admin pertama

Endpoint pembuatan user memerlukan token admin. Buat admin pertama melalui CLI:

```powershell
$env:USER_NAME="Administrator"
$env:USER_USERNAME="admin"
$env:USER_PASSWORD="gunakan-password-kuat"
$env:USER_ROLE="admin"
npm run create-user
```

Password hanya digunakan untuk membuat hash scrypt dan tidak disimpan oleh
utilitas. Pastikan `DATABASE_URL` dan `AUTH_SECRET` sudah tersedia di `.env`.

## Menjalankan Flutter

Flutter Web pada komputer yang sama memakai `http://localhost:3000`. Pada HP
fisik, `localhost` menunjuk ke HP; gunakan IP komputer pada Wi-Fi yang sama:

```powershell
flutter run -d <device> --dart-define=API_BASE_URL=http://192.168.1.10:3000
```

Izinkan port `3000` pada Windows Firewall. Tes dari HP dengan membuka
`http://192.168.1.10:3000/health`; respons yang benar adalah `{"ok":true}`.

## Notifikasi WhatsApp Cloud API

Notifikasi hanya dicoba setelah record absensi baru tersimpan. Backend membaca
data kehadiran dan nomor wali dari Supabase, lalu menggunakan template WhatsApp
Utility yang telah disetujui. Data lama tidak otomatis mendapat persetujuan:
wali harus memberi persetujuan dan nomor yang valid sebelum centang persetujuan
WhatsApp di formulir siswa diaktifkan. Nomor Indonesia dinormalisasi ke format
internasional. Nomor kosong/tidak valid atau tanpa persetujuan tidak dikirimi
pesan. Absensi pulang belum tersedia di aplikasi dan belum dikirim notifikasinya.

### Persiapan database

Tinjau dan jalankan `sql/migrate_whatsapp_cloud.sql` secara manual pada Supabase
SQL Editor sebelum deploy versi backend ini. Migrasi menambah flag persetujuan
wali yang default-nya `FALSE`, metadata pengiriman, status `sending`/`delivered`,
dan batas unik satu notifikasi per absensi. Migrasi akan dibatalkan bila ada
notifikasi duplikat; rekonsiliasi duplikat secara manual sebelum mencoba lagi.
Jangan jalankan snapshot skema lama sebagai pengganti migrasi ini.

### Meta dan template pesan

1. Buat/konfigurasi aplikasi Meta, akun WhatsApp Business, dan nomor pengirim
   di Meta for Developers / WhatsApp Manager. Ambil access token server-side dan
   Phone Number ID. `WHATSAPP_BUSINESS_ACCOUNT_ID` dibutuhkan untuk mengelola
   template, tetapi bukan parameter endpoint pengiriman pesan.
2. Buat template berbahasa Indonesia dengan kategori **Utility**, isi body
   menggunakan tujuh variabel berurutan berikut, lalu ajukan untuk persetujuan:

   ```text
   PEMBERITAHUAN KEHADIRAN SISWA
   Yth. Bapak/Ibu Orang Tua/Wali,
   Siswa {{1}} (NIS {{2}}), kelas {{3}}, jurusan {{4}},
   tercatat {{5}} pada {{6}} pukul {{7}}.
   Terima kasih. Sistem Absensi QR Siswa.
   ```

   Urutan variabel: nama siswa, NIS, kelas, jurusan, status (`HADIR` atau
   `TERLAMBAT`), tanggal, dan jam. Nama template dan kode bahasa harus persis
   sama dengan yang disetujui Meta. Pengiriman belum aktif sampai Meta
   menyetujui template dan nomor penerima memberi opt-in sesuai aturan Meta.
3. Isi environment variables berikut di backend lokal atau Vercel. Jangan
   gunakan token di Flutter atau commit nilainya ke Git:

   ```text
   WHATSAPP_ACCESS_TOKEN=
   WHATSAPP_PHONE_NUMBER_ID=
   WHATSAPP_BUSINESS_ACCOUNT_ID=
   WHATSAPP_API_VERSION=v27.0
   WHATSAPP_TEMPLATE_NAME=student_attendance_notice
   WHATSAPP_TEMPLATE_LANGUAGE=id
   WHATSAPP_VERIFY_TOKEN=
   WHATSAPP_APP_SECRET=
   ```

   `WHATSAPP_VERIFY_TOKEN` adalah string rahasia buatan sendiri untuk verifikasi
   awal webhook; `WHATSAPP_APP_SECRET` berasal dari pengaturan aplikasi Meta dan
   dipakai memeriksa signature callback. Simpan semua nilai rahasia sebagai
   environment variables backend di Vercel, lalu redeploy. Jangan menghapus
   `DATABASE_URL`, `AUTH_SECRET`, `GEMINI_API_KEY`, atau konfigurasi lain yang
   sudah digunakan.
4. Di pengaturan Webhooks Meta, daftarkan callback URL
   `https://<domain-backend>/webhooks/whatsapp`, gunakan nilai
   `WHATSAPP_VERIFY_TOKEN`, dan subscribe ke pembaruan pesan WhatsApp. Meta
   mengirim GET untuk verifikasi dan POST bertanda tangan untuk status pesan.

### Menguji

1. Pastikan migrasi sudah diterapkan, backend sudah deploy, template berstatus
   approved, environment variables valid, dan nomor penguji telah memberi opt-in
   serta terdaftar/diizinkan pada akun WhatsApp Business.
2. Dari Postman, login melalui `POST /auth/login` untuk memperoleh token admin.
   Atur `Authorization: Bearer <token>` dan kirim request ke
   `POST /attendance`:

   ```json
   {
     "session_id": 1,
     "student_id": 1,
     "date": "2026-12-01",
     "time": "07:25:00",
     "status": "Hadir"
   }
   ```

   Gunakan ID sesi yang sedang `ongoing`, tanggal sesi yang sama, serta ID siswa
   yang benar-benar terdaftar di Supabase. Untuk uji keterlambatan, kirim status
   `Terlambat`. Response `notification.status: "sent"` berarti Meta menerima
   request, bukan bukti pesan sudah sampai. Absensi tetap tersimpan bila provider
   gagal; status notifikasi dapat dilihat dengan `GET /notifications/whatsapp`.
3. Untuk uji dari Flutter, isi nomor WhatsApp wali yang valid dan aktifkan
   persetujuannya pada form siswa, lalu scan QR saat sesi untuk kelas tersebut
   sedang berlangsung. Lihat riwayat notifikasi admin dan status delivery Meta.
4. Untuk memverifikasi penerimaan, cocokkan `provider_message_id` dan status
   `delivered` dari webhook dengan pesan pada perangkat penerima. `sent` hanya
   berarti API Meta menerima pesan; aplikasi tidak mengklaim pesan dibaca.
5. Retry manual admin hanya diizinkan untuk penolakan pasti HTTP 429 dan
   notifikasi pending yang belum pernah dicoba; maksimal tiga percobaan. Hasil
   jaringan/HTTP 5xx bersifat ambigu dan tidak otomatis diulang untuk mencegah
   pesan ganda.

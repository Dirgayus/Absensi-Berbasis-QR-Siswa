const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { after, before, test } = require('node:test');

process.env.AUTH_SECRET ||= 'test-only-secret-that-is-never-used-outside-tests';

const {
  app,
  setAiProviderForTests,
  setPoolForTests,
  setWhatsAppFetchForTests,
} = require('./server');
const testSalt = 'backend-schema-test-salt';
const testPasswordHash =
  `scrypt$${testSalt}$${crypto.scryptSync('teacher-secret', testSalt, 64).toString('hex')}`;
const adminPasswordHash =
  `scrypt$${testSalt}$${crypto.scryptSync('admin123', testSalt, 64).toString('hex')}`;
const validImportStudent = {
  nis: '00001234',
  nisn: '0000123456',
  name: 'Siswa Import',
  gender: 'L',
  birth_place: 'Bandung',
  birth_date: '2010-05-12',
  address: 'Alamat siswa',
  phone: '081234567890',
  grade_level: '10',
  major: 'Hotel',
  class_name: 'X Hotel 1',
  email: '',
  parent_name: '',
  parent_phone: '',
  admission_year: '2025/2026',
  academic_year: '2026/2027',
};
const validImportTeacher = {
  teacher_number: '19870001',
  name: 'Guru Import',
  email: 'guru.import@sekolah.sch.id',
  phone: '081234567890',
  address: 'Alamat guru',
  is_active: 'Aktif',
  username: 'guru.import',
  password: 'TeacherPass123!',
};

const executedQueries = [];
const importedAccounts = new Map();
const whatsappNotifications = new Map();
let nextWhatsAppNotificationId = 700;
let nextAttendanceId = 101;
let whatsappAttendanceRecord = {
  student_name: 'Siswa Uji',
  nis: 'TEST-001',
  class_name: 'X Hotel 1',
  major_name: 'Hotel',
  date: '2026-12-01',
  time: '07:25:00',
  status: 'Hadir',
  parent_phone: '081234567891',
  parent_whatsapp_opt_in: false,
};
let attendanceInsertConflict = false;
const pool = {
  async query(sql, params = []) {
    executedQueries.push({ sql, params });
    if (sql.includes('FROM attendance a') &&
        sql.includes("to_jsonb(s)->>'parent_whatsapp_opt_in'")) {
      return { rows: [{ ...whatsappAttendanceRecord }], rowCount: 1 };
    }
    if (sql.includes('INSERT INTO whatsapp_notifications')) {
      const attendanceId = params[0];
      const existing = [...whatsappNotifications.values()]
        .find((item) => item.attendance_id === attendanceId);
      if (existing) return { rows: [], rowCount: 0 };
      const notification = {
        id: nextWhatsAppNotificationId++,
        attendance_id: attendanceId,
        parent_phone: params[2],
        message: params[3],
        template_parameters: JSON.parse(params[4]),
        status: 'pending',
        attempt_count: 0,
        provider_message_id: null,
      };
      whatsappNotifications.set(notification.id, notification);
      return { rows: [{ id: notification.id }], rowCount: 1 };
    }
    if (sql.includes("SET status = 'sending'")) {
      const notification = whatsappNotifications.get(params[0]);
      if (!notification || notification.status !== 'pending' ||
          notification.attempt_count >= 3) {
        return { rows: [], rowCount: 0 };
      }
      notification.status = 'sending';
      notification.attempt_count += 1;
      return { rows: [{ ...notification }], rowCount: 1 };
    }
    if (sql.includes("SET status = 'pending', error_message = NULL")) {
      const notification = whatsappNotifications.get(params[0]);
      const canRetry = notification &&
        notification.attempt_count < 3 &&
        notification.provider_message_id == null &&
        ((notification.status === 'pending' && notification.attempt_count === 0) ||
          (notification.status === 'failed' &&
            String(notification.error_message || '').startsWith('META_HTTP_429')));
      if (!canRetry) return { rows: [], rowCount: 0 };
      notification.status = 'pending';
      notification.error_message = null;
      return { rows: [{ id: notification.id }], rowCount: 1 };
    }
    if (sql.includes('SET status = CASE WHEN status =')) {
      const notification = whatsappNotifications.get(params[1]);
      if (notification) {
        notification.status = notification.status === 'delivered'
          ? 'delivered'
          : 'sent';
        notification.provider_message_id = params[0];
      }
      return { rows: [], rowCount: 1 };
    }
    if (sql.includes('SET provider_message_id = COALESCE(provider_message_id, $1)')) {
      const providerMessageId = params[0];
      const status = params[1];
      const notificationId = Number(params[9]);
      const notification = whatsappNotifications.get(notificationId) ||
        [...whatsappNotifications.values()]
          .find((item) => item.provider_message_id === params[8]);
      if (notification) {
        notification.provider_message_id = providerMessageId;
        if (status === 'delivered' || status === 'failed' ||
            (status === 'sent' &&
              !['delivered', 'failed'].includes(notification.status))) {
          notification.status = status;
        }
      }
      return { rows: [], rowCount: 1 };
    }
    if (sql.includes('SET status = $1, error_message = $2')) {
      const notification = whatsappNotifications.get(params[2]);
      if (notification) {
        notification.status = params[0];
        notification.error_message = params[1];
      }
      return { rows: [], rowCount: 1 };
    }
    if (sql.includes('FROM schedules s') &&
        sql.includes('LEFT JOIN academic_years ay')) {
      return {
        rows: [{
          class_name: 'X Hotel 1',
          subject_name: 'Produktif Hotel',
          day_of_week: 'Senin',
          start_time: '08:00:00',
          end_time: '09:30:00',
          academic_year: '2026/2027',
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('FROM attendance a') &&
        sql.includes("CURRENT_DATE - INTERVAL '6 days'")) {
      return {
        rows: [{
          date: '2026-12-01',
          class_name: 'X Hotel 1',
          status: 'Hadir',
          total: 25,
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('FROM academic_years') && sql.includes('WHERE id = ANY')) {
      return {
        rows: [
          { id: 1, name: '2025/2026', start_date: '2025-07-01', end_date: '2026-06-30' },
          { id: 2, name: '2026/2027', start_date: '2026-07-01', end_date: '2027-06-30' },
        ],
        rowCount: 2,
      };
    }
    if (sql.includes('SELECT id, name FROM academic_years')) {
      return {
        rows: [
          { id: 1, name: '2025/2026' },
          { id: 2, name: '2026/2027' },
        ],
        rowCount: 2,
      };
    }
    if (sql.includes('FROM student_enrollments e') &&
        sql.includes('e.academic_year_id = $1')) {
      return {
        rows: [{
          student_id: 73,
          student_name: 'Siswa Uji',
          nis: 'TEST-001',
          nisn: '1234567890',
          class_id: 30,
          class_name: 'X Hotel 1',
          grade_level: 'X',
          major: 'Hotel',
          enrollment_status: 'aktif',
          student_status: 'aktif',
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('SELECT c.id, c.name,') &&
        sql.includes('WHERE c.id = ANY')) {
      return {
        rows: [{
          id: 40,
          name: 'XI Hotel 1',
          grade_level: 'XI',
          major: 'Hotel',
          academic_year_id: 2,
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('FROM student_enrollments') &&
        sql.includes('WHERE academic_year_id = $1')) {
      return { rows: [], rowCount: 0 };
    }
    if (sql.includes('WHERE user_id = $1 AND is_active = TRUE')) {
      return params[0] === 9
        ? { rows: [{ id: 81 }], rowCount: 1 }
        : { rows: [], rowCount: 0 };
    }
    if (sql.includes('SELECT c.id, c.name, c.grade_level, cl.grade_number')) {
      return {
        rows: [{
          id: 30,
          name: 'X Hotel 1',
          grade_level: 'X',
          grade_number: 10,
          major: 'Hotel',
          academic_year: '2026/2027',
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('SELECT student_number FROM students WHERE student_number = ANY')) {
      const existing = (params[0] || [])
        .filter((nis) => nis === 'ALREADY-EXISTS')
        .map((student_number) => ({ student_number }));
      return { rows: existing, rowCount: existing.length };
    }
    if (sql.includes('FROM students') && sql.includes('LOWER(BTRIM(nisn)) = ANY')) {
      const existing = (params[0] || [])
        .filter((nisn) => nisn === 'nisn-already-exists')
        .map((nisn) => ({ nisn }));
      return { rows: existing, rowCount: existing.length };
    }
    if (sql.includes('FROM class_levels cl') && sql.includes('LEFT JOIN majors m')) {
      return {
        rows: [
          {
            level_id: 10,
            level_name: 'X',
            grade_number: 10,
            major_id: 20,
            major_name: 'Hotel',
            rombel_id: 30,
            rombel_name: 'X Hotel 1',
            school_year: '2026/2027',
          },
          {
            level_id: 10,
            level_name: 'X',
            grade_number: 10,
            major_id: 20,
            major_name: 'Hotel',
            rombel_id: 31,
            rombel_name: 'X Hotel 2',
            school_year: '2026/2027',
          },
          {
            level_id: 10,
            level_name: 'X',
            grade_number: 10,
            major_id: 21,
            major_name: 'Multimedia',
            rombel_id: null,
            rombel_name: null,
            school_year: null,
          },
        ],
        rowCount: 3,
      };
    }
    if (sql.includes('INSERT INTO class_levels')) {
      return { rows: [{ id: 11 }], rowCount: 1 };
    }
    if (sql.includes('INSERT INTO majors')) {
      return params[1] === 10
        ? { rows: [{ id: 22 }], rowCount: 1 }
        : { rows: [], rowCount: 0 };
    }
    if (sql.includes('INSERT INTO classes (name, grade_level, major, major_id')) {
      return { rows: [{ id: 55 }], rowCount: 1 };
    }
    if (sql.includes('SELECT se.session_date::text AS session_date, se.status')) {
      return {
        rows: [{
          session_date: '2026-12-01',
          status: 'ongoing',
          class_id: 4,
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('INSERT INTO attendance')) {
      if (attendanceInsertConflict) {
        return { rows: [], rowCount: 0 };
      }
      return { rows: [{ id: nextAttendanceId++ }], rowCount: 1 };
    }
    if (sql.includes('SELECT id FROM attendance WHERE session_id =')) {
      return { rows: [{ id: 101 }], rowCount: 1 };
    }
    if (sql.includes('SELECT id') && sql.includes('FROM classes') &&
        sql.includes('WHERE id = $1 AND name = $2')) {
      return params[0] === 30 && params[1] === 'X Hotel 1'
        ? { rows: [{ id: 30 }], rowCount: 1 }
        : { rows: [], rowCount: 0 };
    }
    if (sql.includes('SELECT id FROM classes WHERE name') ||
        sql.includes('SELECT c.id FROM classes c')) {
      return { rows: [{ id: 4 }], rowCount: 1 };
    }
    if (sql.includes('FROM users u')) {
      const importedAccount = importedAccounts.get(
        String(params[0] || '').trim().toLowerCase(),
      );
      if (importedAccount) {
        return {
          rows: [{
            id: importedAccount.id,
            name: importedAccount.name,
            username: importedAccount.username,
            password_hash: importedAccount.password_hash,
            role: importedAccount.role,
            teacher_id: importedAccount.teacher_id ?? null,
          }],
          rowCount: 1,
        };
      }
      const isAdmin = params[0] === 'admin';
      if (sql.includes('AND t.id IS NULL')) {
        return params[0] === 10
          ? { rows: [{ id: 10 }], rowCount: 1 }
          : { rows: [], rowCount: 0 };
      }
      return {
        rows: [{
          id: isAdmin ? 2 : 9,
          name: isAdmin ? 'Administrator' : 'Guru Uji',
          username: isAdmin ? 'admin' : 'guru.uji',
          password_hash: isAdmin ? adminPasswordHash : testPasswordHash,
          role: isAdmin ? 'admin' : 'teacher',
          teacher_id: null,
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('FROM students s')) {
      return {
        rows: [{
          id: 73,
          class_id: 30,
          name: 'Siswa Uji',
          nis: 'TEST-001',
          class_name: 'X Hotel 1',
          qr_code: 'QR-TEST-001',
          parent_name: '',
          parent_phone: '',
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('FROM teachers t')) {
      return {
        rows: [{
          id: 81,
          name: 'Guru Profil Saja',
          user_id: null,
          username: null,
          is_active: true,
        }],
        rowCount: 1,
      };
    }
    if (sql.includes('INSERT INTO teachers')) {
      const account = [...importedAccounts.values()].find(
        (item) => item.id === params[0],
      );
      if (account) account.teacher_id = 81;
      return { rows: [{ id: 81 }], rowCount: 1 };
    }
    if (sql.includes('FROM semesters sem')) {
      return { rows: [{ id: 1 }], rowCount: 1 };
    }
    if (sql.includes('INSERT INTO schedules')) {
      return { rows: [{ id: 91 }], rowCount: 1 };
    }
    return { rows: [], rowCount: 1 };
  },
  async connect() {
    return {
      async query(sql, params = []) {
        executedQueries.push({ sql, params });
        if (sql.includes('information_schema.columns') &&
            sql.includes("table_name = 'class_promotion_histories'")) {
          return {
            rows: [
              { column_name: 'student_id' },
              { column_name: 'from_class_id' },
              { column_name: 'to_class_id' },
              { column_name: 'academic_year_id' },
              { column_name: 'promotion_date' },
              { column_name: 'notes' },
              { column_name: 'promoted_by' },
            ],
            rowCount: 7,
          };
        }
        if (sql.includes('FROM academic_years') && sql.includes('WHERE id = ANY')) {
          return {
            rows: [
              { id: 1, name: '2025/2026', start_date: '2025-07-01', end_date: '2026-06-30' },
              { id: 2, name: '2026/2027', start_date: '2026-07-01', end_date: '2027-06-30' },
            ],
            rowCount: 2,
          };
        }
        if (sql.includes('SELECT id, name FROM academic_years')) {
          return {
            rows: [
              { id: 1, name: '2025/2026' },
              { id: 2, name: '2026/2027' },
            ],
            rowCount: 2,
          };
        }
        if (sql.includes('FROM academic_years WHERE id = $1 FOR UPDATE')) {
          return params[0] === 2
            ? {
                rows: [{
                  id: 2,
                  name: '2026/2027',
                  start_date: '2026-07-01',
                  end_date: '2027-06-30',
                }],
                rowCount: 1,
              }
            : { rows: [], rowCount: 0 };
        }
        if (sql.includes('INSERT INTO academic_years')) {
          return {
            rows: [{
              id: 3,
              name: params[0],
              start_date: params[1],
              end_date: params[2],
              is_active: false,
            }],
            rowCount: 1,
          };
        }
        if (sql.includes('INSERT INTO classes') &&
            sql.includes('FROM classes') &&
            sql.includes('academic_year_id = $2')) {
          return { rows: [], rowCount: 2 };
        }
        if (sql.includes('FROM student_enrollments e') &&
            sql.includes('e.academic_year_id = $1')) {
          return {
            rows: [{
              student_id: 73,
              student_name: 'Siswa Uji',
              nis: 'TEST-001',
              nisn: '1234567890',
              class_id: 30,
              class_name: 'X Hotel 1',
              grade_level: 'X',
              major: 'Hotel',
              enrollment_status: 'aktif',
              student_status: 'aktif',
            }],
            rowCount: 1,
          };
        }
        if (sql.includes('SELECT c.id, c.name,') &&
            sql.includes('WHERE c.id = ANY')) {
          return {
            rows: [{
              id: 40,
              name: 'XI Hotel 1',
              grade_level: 'XI',
              major: 'Hotel',
              academic_year_id: 2,
            }],
            rowCount: 1,
          };
        }
        if (sql.includes('FROM student_enrollments') &&
            sql.includes('WHERE academic_year_id = $1')) {
          return { rows: [], rowCount: 0 };
        }
        if (sql.includes('SELECT c.id, c.name, c.grade_level, cl.grade_number')) {
          return {
            rows: [{
              id: 30,
              name: 'X Hotel 1',
              grade_level: 'X',
              grade_number: 10,
              major: 'Hotel',
              academic_year: '2026/2027',
            }],
            rowCount: 1,
          };
        }
        if (sql.includes('SELECT id, academic_year_id FROM classes')) {
          return {
            rows: [{ id: 30, academic_year_id: 2026 }],
            rowCount: 1,
          };
        }
        if (sql.includes('SELECT id FROM teachers WHERE id =')) {
          return params[0] === 81
            ? { rows: [{ id: 81 }], rowCount: 1 }
            : { rows: [], rowCount: 0 };
        }
        if (sql.includes('FROM teachers WHERE id = $1 FOR UPDATE')) {
          const teacherId = params[0];
          return teacherId === 81
            ? {
                rows: [{
                  id: 81,
                  teacher_number: null,
                  name: 'Guru Profil Saja',
                  email: null,
                  phone: null,
                  address: null,
                  user_id: null,
                  is_active: true,
                }],
                rowCount: 1,
              }
            : teacherId === 82
            ? {
                rows: [{
                  id: 82,
                  teacher_number: 'NIP-82',
                  name: 'Guru Tertaut',
                  email: null,
                  phone: null,
                  address: null,
                  user_id: 9,
                  is_active: true,
                }],
                rowCount: 1,
              }
            : { rows: [], rowCount: 0 };
        }
        if (sql.includes('SELECT c.name') &&
            sql.includes('homeroom_teacher_id =')) {
          return { rows: [{ name: 'X Hotel 2' }], rowCount: 1 };
        }
        if (sql.includes('UPDATE classes SET homeroom_teacher_id')) {
          return { rows: [], rowCount: 1 };
        }
        if (sql.includes('SELECT student_number FROM students WHERE student_number = ANY')) {
          const existing = (params[0] || [])
            .filter((nis) => nis === 'ALREADY-EXISTS')
            .map((student_number) => ({ student_number }));
          return { rows: existing, rowCount: existing.length };
        }
        if (sql.includes('FROM students') &&
            sql.includes('LOWER(BTRIM(nisn)) = ANY')) {
          const existing = (params[0] || [])
            .filter((nisn) => nisn === 'nisn-already-exists')
            .map((nisn) => ({ nisn }));
          return { rows: existing, rowCount: existing.length };
        }
        if (sql.includes('INSERT INTO users (name, username, password_hash, role, is_active)')) {
          const user = {
            id: 100 + importedAccounts.size,
            name: params[0],
            username: params[1],
            password_hash: params[2],
            role: 'teacher',
            is_active: params[3] !== false,
          };
          importedAccounts.set(user.username, user);
          return { rows: [{ id: user.id }], rowCount: 1 };
        }
        if (sql.includes('UPDATE teachers') && sql.includes('user_id = $6')) {
          return { rows: [{ id: params[7] }], rowCount: 1 };
        }
        if (sql.includes('INSERT INTO students')) {
          return {
            rows: [{ id: 73 }],
            rowCount: Number(params.length / 13),
          };
        }
        if (sql.includes('INSERT INTO teachers')) {
          return { rows: [{ id: 81 }], rowCount: 1 };
        }
        return { rows: [], rowCount: 1 };
      },
      release() {},
    };
  },
};

let server;
let baseUrl;

async function loginAsAdmin() {
  const response = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: 'admin',
      password: 'admin123',
    }),
  });

  const payload = await response.json();

  assert.equal(response.status, 200, 'Admin test login harus berhasil');
  assert.ok(payload.token, 'Token admin harus tersedia');

  return payload.token;
}

async function loginAsTeacher() {
  const response = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: 'guru.uji',
      password: 'teacher-secret',
    }),
  });
  const payload = await response.json();
  assert.equal(response.status, 200);
  return payload.token;
}
before(async () => {
  setPoolForTests(pool);
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve, reject) => {
    server.close((error) => error ? reject(error) : resolve());
  });
});

test('GET /students maps the normalized Supabase relations to the Flutter API shape', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/students`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const students = await response.json();

  assert.equal(response.status, 200);
  assert.equal(students[0].class_name, 'X Hotel 1');
  assert.equal(students[0].class_id, 30);
  assert.equal(students[0].qr_code, 'QR-TEST-001');
  assert.match(executedQueries[0].sql, /COALESCE\(s\.gender, ''\) AS gender/);
  assert.match(executedQueries[0].sql, /COALESCE\(s\.birth_place, ''\) AS birth_place/);
  assert.match(executedQueries[0].sql, /COALESCE\(s\.email, ''\) AS email/);
  assert.match(executedQueries[0].sql, /LEFT JOIN classes c ON c\.id = s\.class_id/);
  assert.match(executedQueries[0].sql, /COALESCE\(s\.parent_name, ''\) AS parent_name/);
  assert.doesNotMatch(executedQueries[0].sql, /student_parents|orang_tua/);
  assert.match(executedQueries[0].sql, /s\.student_number AS qr_code/);
  assert.doesNotMatch(executedQueries[0].sql, /FROM qr_codes/);
});

test('GET /students applies search and admin filters while denying non-active teacher views', async () => {
  const adminToken = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(
    `${baseUrl}/students?status=all&search=123&class_id=30&grade_level=10&major=Hotel&academic_year_id=2026`,
    { headers: { Authorization: `Bearer ${adminToken}` } },
  );
  assert.equal(response.status, 200);
  const query = executedQueries.find(({ sql }) => sql.includes('COALESCE(s.nisn'));
  assert.ok(query);
  assert.match(query.sql, /s\.full_name ILIKE/);
  assert.match(query.sql, /s\.class_id = \$\d+/);
  assert.match(query.sql, /student_enrollments filter_enrollment/);

  const teacherToken = await loginAsTeacher();
  const forbidden = await fetch(`${baseUrl}/students?status=all`, {
    headers: { Authorization: `Bearer ${teacherToken}` },
  });
  assert.equal(forbidden.status, 403);
});

test('GET /academic-years returns the admin year list from the API', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;

  const response = await fetch(`${baseUrl}/academic-years`, {
    headers: { Authorization: `Bearer ${token}` },
  });

  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), []);
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('FROM academic_years') &&
    sql.includes('ORDER BY start_date DESC'),
  ));
});

test('POST /academic-years/next creates the next year and copies active class structure', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;

  const response = await fetch(`${baseUrl}/academic-years/next`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ source_year_id: 2 }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.name, '2027/2028');
  assert.equal(payload.start_date, '2027-07-01');
  assert.equal(payload.end_date, '2028-06-30');
  assert.equal(payload.classes_created, 2);
  assert.ok(executedQueries.some(({ sql, params }) =>
    sql.includes('INSERT INTO academic_years') &&
    params[0] === '2027/2028' &&
    params[1] === '2027-07-01' &&
    params[2] === '2028-06-30',
  ));
  assert.ok(executedQueries.some(({ sql, params }) =>
    sql.includes('INSERT INTO classes') &&
    sql.includes('ON CONFLICT DO NOTHING') &&
    params[0] === 3 &&
    params[1] === 2,
  ));
  assert.ok(executedQueries.some(({ sql }) => sql === 'COMMIT'));
});

test('class promotion preview validates year, grade, major and destination without writing', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/class-promotions/preview`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      source_academic_year_id: 1,
      target_academic_year_id: 2,
      source_class_id: 30,
      decisions: [{
        student_id: 73,
        outcome: 'naik',
        destination_class_id: 40,
      }],
    }),
  });
  const preview = await response.json();

  assert.equal(response.status, 200);
  assert.equal(preview.valid, true);
  assert.equal(preview.summary.naik, 1);
  assert.equal(preview.rows[0].destination_class, 'XI Hotel 1');
  assert.equal(
    executedQueries.some(({ sql }) =>
      sql.includes('INSERT INTO student_enrollments') ||
      sql.includes('INSERT INTO class_promotion_histories'),
    ),
    false,
  );
});

test('class promotion commit records enrollment and audit history atomically', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/class-promotions/commit`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      source_academic_year_id: 1,
      target_academic_year_id: 2,
      source_class_id: 30,
      decisions: [{
        student_id: 73,
        outcome: 'naik',
        destination_class_id: 40,
      }],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201, JSON.stringify(payload));
  assert.equal(payload.summary.naik, 1);
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('INSERT INTO student_enrollments'),
  ));
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('INSERT INTO class_promotion_histories'),
  ));
  assert.ok(executedQueries.some(({ sql }) => sql === 'COMMIT'));
});

test('invalid promotion decision cannot be committed', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/class-promotions/commit`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      source_academic_year_id: 1,
      target_academic_year_id: 2,
      source_class_id: 30,
      decisions: [{
        student_id: 73,
        outcome: 'lulus',
        destination_class_id: null,
      }],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 409);
  assert.equal(payload.valid, false);
  assert.ok(payload.rows[0].errors.includes(
    'Hanya siswa tingkat XII yang dapat dinyatakan lulus.',
  ));
  assert.equal(
    executedQueries.some(({ sql }) =>
      sql.includes('INSERT INTO student_enrollments') ||
      sql.includes('INSERT INTO class_promotion_histories') ||
      sql.includes('UPDATE students SET'),
    ),
    false,
  );
});

test('teacher cannot access student promotion or alumni administration endpoints', async () => {
  const token = await loginAsTeacher();
  const responses = await Promise.all([
    fetch(`${baseUrl}/academic-years`, {
      headers: { Authorization: `Bearer ${token}` },
    }),
    fetch(`${baseUrl}/alumni`, {
      headers: { Authorization: `Bearer ${token}` },
    }),
    fetch(`${baseUrl}/class-promotions/preview`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({}),
    }),
  ]);
  assert.deepEqual(responses.map((response) => response.status), [403, 403, 403]);
});

test('attendance roster validates dates and reads year-based enrollment history', async () => {
  const token = await loginAsAdmin();
  const invalid = await fetch(`${baseUrl}/attendance/roster?date=not-a-date`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  assert.equal(invalid.status, 400);

  executedQueries.length = 0;
  const response = await fetch(
    `${baseUrl}/attendance/roster?date=2026-10-12`,
    { headers: { Authorization: `Bearer ${token}` } },
  );
  assert.equal(response.status, 200);
  const query = executedQueries.find(({ sql }) => sql.includes('student_enrollments e'));
  assert.ok(query);
  assert.match(query.sql, /ay\.start_date AND ay\.end_date/);
  assert.match(query.sql, /ay\.name AS enrollment_academic_year/);
});

test('only admins can list inactive classes for historical promotion sources', async () => {
  const adminToken = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(
    `${baseUrl}/classes?academic_year_id=1&include_inactive=true`,
    { headers: { Authorization: `Bearer ${adminToken}` } },
  );
  assert.equal(response.status, 200);
  const query = executedQueries.find(({ sql }) => sql.includes('FROM classes c'));
  assert.ok(query);
  assert.match(query.sql, /WHERE TRUE/);
  assert.doesNotMatch(query.sql, /c\.is_active = TRUE/);

  const teacherToken = await loginAsTeacher();
  const forbidden = await fetch(
    `${baseUrl}/classes?academic_year_id=1&include_inactive=true`,
    { headers: { Authorization: `Bearer ${teacherToken}` } },
  );
  assert.equal(forbidden.status, 403);
});

test('POST /auth/login does not depend on an optional teacher profile', async () => {
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.uji', password: 'teacher-secret' }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.user.role, 'teacher');
  assert.ok(payload.token);
  const tokenPayload = JSON.parse(
    Buffer.from(payload.token.split('.')[0], 'base64url').toString(),
  );
  assert.equal(tokenPayload.teacherId, null);
  assert.match(executedQueries[0].sql, /FROM users u/);
  assert.doesNotMatch(executedQueries[0].sql, /guru/);
});

test('GET /teachers reads standalone teacher profiles', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/teachers`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const teachers = await response.json();

  assert.equal(response.status, 200);
  assert.equal(teachers[0].name, 'Guru Profil Saja');
  assert.match(executedQueries[0].sql, /FROM teachers t/);
});

test('GET /teachers exposes inactive profiles only to admins', async () => {
  const teacherToken = await loginAsTeacher();
  const forbidden = await fetch(
    `${baseUrl}/teachers?include_inactive=true`,
    { headers: { Authorization: `Bearer ${teacherToken}` } },
  );
  assert.equal(forbidden.status, 403);

  const adminToken = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(
    `${baseUrl}/teachers?include_inactive=true`,
    { headers: { Authorization: `Bearer ${adminToken}` } },
  );
  assert.equal(response.status, 200);
  assert.match(executedQueries[0].sql, /t\.address/);
  assert.doesNotMatch(executedQueries[0].sql, /WHERE t\.is_active = TRUE/);
});

test('GET /class-hierarchy groups rombels under their major and level', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/class-hierarchy`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const levels = await response.json();

  assert.equal(response.status, 200);
  assert.equal(levels.length, 1);
  assert.equal(levels[0].majors.length, 2);
  const hierarchyQuery = executedQueries.find(({ sql }) =>
    sql.includes('FROM class_levels cl'),
  );
  assert.ok(hierarchyQuery);
  assert.match(
    hierarchyQuery.sql,
    /LOWER\(BTRIM\(m\.name\)\) IN \('hotel', 'multimedia', 'mesin'\)/,
  );
  assert.deepEqual(levels[0].majors[0].rombels, [
    { id: 30, name: 'X Hotel 1', school_year: '2026/2027' },
    { id: 31, name: 'X Hotel 2', school_year: '2026/2027' },
  ]);
  assert.deepEqual(levels[0].majors[1].rombels, []);
});

test('GET /classes excludes legacy majors from class choices', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;

  const response = await fetch(`${baseUrl}/classes?include_inactive=true`, {
    headers: { Authorization: `Bearer ${token}` },
  });

  assert.equal(response.status, 200);
  const classQuery = executedQueries.find(({ sql }) =>
    sql.includes('FROM classes c') && sql.includes('homeroom_teacher_name'),
  );
  assert.ok(classQuery);
  assert.match(
    classQuery.sql,
    /LOWER\(BTRIM\(COALESCE\(m\.name, c\.major, ''\)\)\) IN \('hotel', 'multimedia', 'mesin'\)/,
  );
});

test('POST /class-levels requires an admin and validates its grade number', async () => {
  const unauthorized = await fetch(`${baseUrl}/class-levels`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ name: 'X', grade_number: 10 }),
  });
  assert.equal(unauthorized.status, 401);

  const teacherLoginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.uji', password: 'teacher-secret' }),
  });
  const teacherLoginPayload = await teacherLoginResponse.json();
  const forbidden = await fetch(`${baseUrl}/class-levels`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${teacherLoginPayload.token}`,
    },
    body: JSON.stringify({ name: 'X', grade_number: 10 }),
  });
  assert.equal(forbidden.status, 403);

  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  const loginPayload = await loginResponse.json();
  const invalid = await fetch(`${baseUrl}/class-levels`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({ name: 'X', grade_number: 0 }),
  });
  assert.equal(invalid.status, 400);

  const response = await fetch(`${baseUrl}/class-levels`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({ name: 'X', grade_number: 10 }),
  });
  const payload = await response.json();
  assert.equal(response.status, 201);
  assert.equal(payload.id, 11);
});

test('POST /majors only adds majors to grades 10 through 12', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const supported = await fetch(`${baseUrl}/majors`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ class_level_id: 10, name: 'Hotel' }),
  });
  assert.equal(supported.status, 201);

  const unsupported = await fetch(`${baseUrl}/majors`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ class_level_id: 13, name: 'Hotel' }),
  });
  assert.equal(unsupported.status, 404);
  const insertQuery = executedQueries.find(({ sql }) => sql.includes('INSERT INTO majors'));
  assert.match(insertQuery.sql, /grade_number = ANY\(ARRAY\[10, 11, 12\]\)/);
});

test('POST /class-rombels returns the created class id', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/class-rombels`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ major_id: 20, name: 'X Hotel 3' }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 55);
});

test('GET /schedules joins schedules to teacher profiles', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/schedules`, {
    headers: { Authorization: `Bearer ${token}` },
  });

  assert.equal(response.status, 200);
  assert.match(executedQueries[0].sql, /JOIN teachers t ON t\.id = s\.teacher_id/);
  assert.doesNotMatch(executedQueries[0].sql, /JOIN guru/);
});

test('POST /schedules inserts the active semester for the selected school year', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/schedules`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      class_id: 4,
      subject_id: 7,
      teacher_id: 81,
      day_of_week: 2,
      start_time: '15:00:00',
      end_time: '16:00:00',
      late_after_minutes: 15,
      school_year: '2026/2027',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 91);
  const semesterQuery = executedQueries.find(({ sql }) => sql.includes('FROM semesters sem'));
  const insertQuery = executedQueries.find(({ sql }) => sql.includes('INSERT INTO schedules'));
  assert.ok(semesterQuery);
  assert.ok(insertQuery);
  assert.match(insertQuery.sql, /late_after_minutes, semester_id/);
  assert.equal(insertQuery.params[7], 1);
});

test('POST /attendance compares a date-only session date', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/attendance`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      session_id: 17,
      student_id: 73,
      date: '2026-12-01',
      time: '09:45:00',
      status: 'Hadir',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 101);
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('SELECT se.session_date::text AS session_date, se.status'),
  ));
});

test('POST /attendance sends a database-backed utility template for on-time and late scans', async () => {
  const token = await loginAsAdmin();
  const envKeys = [
    'WHATSAPP_ACCESS_TOKEN',
    'WHATSAPP_PHONE_NUMBER_ID',
    'WHATSAPP_API_VERSION',
    'WHATSAPP_TEMPLATE_NAME',
    'WHATSAPP_TEMPLATE_LANGUAGE',
  ];
  const previousEnv = Object.fromEntries(
    envKeys.map((key) => [key, process.env[key]]),
  );
  Object.assign(process.env, {
    WHATSAPP_ACCESS_TOKEN: 'unit-token-abc',
    WHATSAPP_PHONE_NUMBER_ID: '123456789012345',
    WHATSAPP_API_VERSION: 'v27.0',
    WHATSAPP_TEMPLATE_NAME: 'student_attendance_notice',
    WHATSAPP_TEMPLATE_LANGUAGE: 'id',
  });
  const previousAttendance = whatsappAttendanceRecord;
  attendanceInsertConflict = false;
  whatsappNotifications.clear();
  nextWhatsAppNotificationId = 700;
  let providerPayload;
  setWhatsAppFetchForTests(async (url, options) => {
    providerPayload = JSON.parse(options.body);
    return {
      ok: true,
      status: 200,
      json: async () => ({ messages: [{ id: 'wamid.attendance-test' }] }),
    };
  });

  try {
    for (const attendanceStatus of ['Hadir', 'Terlambat']) {
      whatsappAttendanceRecord = {
        ...previousAttendance,
        status: attendanceStatus,
        parent_whatsapp_opt_in: true,
      };
      const response = await fetch(`${baseUrl}/attendance`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          session_id: 17,
          student_id: 73,
          date: '2026-12-01',
          time: '07:25:00',
          status: attendanceStatus,
        }),
      });
      const payload = await response.json();

      assert.equal(response.status, 201);
      assert.equal(payload.notification.status, 'sent');
      assert.equal(providerPayload.to, '6281234567891');
      assert.equal(providerPayload.type, 'template');
      assert.deepEqual(
        providerPayload.template.components[0].parameters.map((item) => item.text),
        [
          'Siswa Uji',
          'TEST-001',
          'X Hotel 1',
          'Hotel',
          attendanceStatus.toUpperCase(),
          '01/12/2026',
          '07:25:00',
        ],
      );
    }
    assert.equal(whatsappNotifications.size, 2);
    assert.ok([...whatsappNotifications.values()]
      .every((notification) => notification.status === 'sent'));
  } finally {
    whatsappAttendanceRecord = previousAttendance;
    setWhatsAppFetchForTests(null);
    for (const key of envKeys) {
      if (previousEnv[key] === undefined) {
        delete process.env[key];
      } else {
        process.env[key] = previousEnv[key];
      }
    }
  }
});

test('POST /attendance does not notify without consent, a valid number, or a new saved record', async () => {
  const token = await loginAsAdmin();
  let sends = 0;
  const previousAttendance = whatsappAttendanceRecord;
  attendanceInsertConflict = false;
  whatsappNotifications.clear();
  setWhatsAppFetchForTests(async () => {
    sends += 1;
    return { ok: true, status: 200, json: async () => ({ messages: [{ id: 'wamid.unused' }] }) };
  });

  try {
    for (const guardianData of [
      { parent_whatsapp_opt_in: false, parent_phone: '081234567891' },
      { parent_whatsapp_opt_in: true, parent_phone: '' },
      { parent_whatsapp_opt_in: true, parent_phone: 'not-a-number' },
    ]) {
      whatsappAttendanceRecord = { ...previousAttendance, ...guardianData };
      const response = await fetch(`${baseUrl}/attendance`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify({
          session_id: 17,
          student_id: 73,
          date: '2026-12-01',
          time: '07:25:00',
          status: 'Hadir',
        }),
      });
      const payload = await response.json();
      assert.equal(response.status, 201);
      assert.equal(payload.notification.status, 'skipped');
    }

    attendanceInsertConflict = true;
    whatsappAttendanceRecord = {
      ...previousAttendance,
      parent_whatsapp_opt_in: true,
    };
    const duplicateResponse = await fetch(`${baseUrl}/attendance`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        session_id: 17,
        student_id: 73,
        date: '2026-12-01',
        time: '07:25:00',
        status: 'Hadir',
      }),
    });
    const duplicatePayload = await duplicateResponse.json();
    assert.equal(duplicatePayload.notification.status, 'skipped');

    const failedResponse = await fetch(`${baseUrl}/attendance`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        session_id: 17,
        student_id: 73,
        date: '2026-12-02',
        time: '07:25:00',
        status: 'Hadir',
      }),
    });
    assert.equal(failedResponse.status, 400);
    assert.equal(sends, 0);
    assert.equal(whatsappNotifications.size, 0);
  } finally {
    attendanceInsertConflict = false;
    whatsappAttendanceRecord = previousAttendance;
    setWhatsAppFetchForTests(null);
  }
});

test('Meta delivery uncertainty does not roll back attendance and 429 retry reuses one notification', async () => {
  const token = await loginAsAdmin();
  const envKeys = [
    'WHATSAPP_ACCESS_TOKEN',
    'WHATSAPP_PHONE_NUMBER_ID',
    'WHATSAPP_API_VERSION',
    'WHATSAPP_TEMPLATE_NAME',
    'WHATSAPP_TEMPLATE_LANGUAGE',
  ];
  const previousEnv = Object.fromEntries(
    envKeys.map((key) => [key, process.env[key]]),
  );
  Object.assign(process.env, {
    WHATSAPP_ACCESS_TOKEN: 'unit-token-abc',
    WHATSAPP_PHONE_NUMBER_ID: '123456789012345',
    WHATSAPP_API_VERSION: 'v27.0',
    WHATSAPP_TEMPLATE_NAME: 'student_attendance_notice',
    WHATSAPP_TEMPLATE_LANGUAGE: 'id',
  });
  const previousAttendance = whatsappAttendanceRecord;
  nextAttendanceId = 101;
  whatsappAttendanceRecord = {
    ...previousAttendance,
    parent_whatsapp_opt_in: true,
  };
  attendanceInsertConflict = false;
  whatsappNotifications.clear();
  nextWhatsAppNotificationId = 800;
  let providerAttempts = 0;
  setWhatsAppFetchForTests(async () => {
    providerAttempts += 1;
    if (providerAttempts === 1) {
      return {
          ok: false,
          status: 429,
          json: async () => ({ error: { code: 4 } }),
      };
    }
    return providerAttempts === 2
      ? {
          ok: true,
          status: 200,
          json: async () => ({ messages: [{ id: 'wamid.retry-test' }] }),
        }
      : {
          ok: false,
          status: 503,
          json: async () => ({ error: { code: 2 } }),
        };
  });

  try {
    const attendanceResponse = await fetch(`${baseUrl}/attendance`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        session_id: 17,
        student_id: 73,
        date: '2026-12-01',
        time: '07:25:00',
        status: 'Hadir',
      }),
    });
    const attendancePayload = await attendanceResponse.json();
    assert.equal(attendanceResponse.status, 201);
    assert.equal(attendancePayload.id, 101);
    assert.equal(attendancePayload.notification.status, 'failed');

    const notificationId = attendancePayload.notification.notificationId;
    const retryResponse = await fetch(
      `${baseUrl}/notifications/whatsapp/${notificationId}/retry`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    const retryPayload = await retryResponse.json();
    assert.equal(retryResponse.status, 200);
    assert.equal(retryPayload.status, 'sent');
    assert.equal(providerAttempts, 2);
    assert.equal(whatsappNotifications.size, 1);
    assert.equal(
      whatsappNotifications.get(notificationId).status,
      'sent',
    );

    const repeatedRetry = await fetch(
      `${baseUrl}/notifications/whatsapp/${notificationId}/retry`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    assert.equal(repeatedRetry.status, 409);
    assert.equal(providerAttempts, 2);

    const outageResponse = await fetch(`${baseUrl}/attendance`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        session_id: 18,
        student_id: 73,
        date: '2026-12-01',
        time: '07:25:00',
        status: 'Hadir',
      }),
    });
    const outagePayload = await outageResponse.json();
    assert.equal(outageResponse.status, 201);
    assert.equal(outagePayload.id, 102);
    assert.equal(outagePayload.notification.status, 'pending');
    assert.equal(providerAttempts, 3);

    const unsafeRetry = await fetch(
      `${baseUrl}/notifications/whatsapp/${outagePayload.notification.notificationId}/retry`,
      {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    assert.equal(unsafeRetry.status, 409);
    assert.equal(providerAttempts, 3);
  } finally {
    whatsappAttendanceRecord = previousAttendance;
    setWhatsAppFetchForTests(null);
    for (const key of envKeys) {
      if (previousEnv[key] === undefined) {
        delete process.env[key];
      } else {
        process.env[key] = previousEnv[key];
      }
    }
  }
});

test('WhatsApp webhook requires Meta signatures and updates delivery state', async () => {
  const previousSecret = process.env.WHATSAPP_APP_SECRET;
  const previousVerifyToken = process.env.WHATSAPP_VERIFY_TOKEN;
  process.env.WHATSAPP_APP_SECRET = 'test-meta-app-secret';
  process.env.WHATSAPP_VERIFY_TOKEN = 'test-verify-token';
  whatsappNotifications.set(900, {
    id: 900,
    status: 'sent',
    provider_message_id: 'wamid.webhook-test',
    attempt_count: 1,
  });

  try {
    const verification = await fetch(
      `${baseUrl}/webhooks/whatsapp?hub.mode=subscribe&hub.verify_token=test-verify-token&hub.challenge=challenge-123`,
    );
    assert.equal(verification.status, 200);
    assert.equal(await verification.text(), 'challenge-123');

    const body = JSON.stringify({
      object: 'whatsapp_business_account',
      entry: [{
        changes: [{
          value: {
            statuses: [{
              id: 'wamid.webhook-test',
              status: 'delivered',
            }],
          },
        }],
      }],
    });
    const signature = `sha256=${crypto
      .createHmac('sha256', process.env.WHATSAPP_APP_SECRET)
      .update(Buffer.from(body))
      .digest('hex')}`;
    const invalid = await fetch(`${baseUrl}/webhooks/whatsapp`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Hub-Signature-256': 'sha256=invalid',
      },
      body,
    });
    assert.equal(invalid.status, 401);

    const valid = await fetch(`${baseUrl}/webhooks/whatsapp`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Hub-Signature-256': signature,
      },
      body,
    });
    assert.equal(valid.status, 200);
    assert.equal(whatsappNotifications.get(900).status, 'delivered');
    assert.equal(
      whatsappNotifications.get(900).provider_message_id,
      'wamid.webhook-test',
    );
  } finally {
    whatsappNotifications.delete(900);
    if (previousSecret === undefined) {
      delete process.env.WHATSAPP_APP_SECRET;
    } else {
      process.env.WHATSAPP_APP_SECRET = previousSecret;
    }
    if (previousVerifyToken === undefined) {
      delete process.env.WHATSAPP_VERIFY_TOKEN;
    } else {
      process.env.WHATSAPP_VERIFY_TOKEN = previousVerifyToken;
    }
  }
});

test('POST /teachers creates a standalone teacher profile for an admin', async () => {
  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  const loginPayload = await loginResponse.json();
  executedQueries.length = 0;

  const response = await fetch(`${baseUrl}/teachers`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({ name: 'Guru Profil Saja' }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 81);
  assert.ok(executedQueries.some(({ sql, params }) =>
    sql.includes('INSERT INTO teachers') &&
    params[0] === null &&
    params[2] === 'Guru Profil Saja',
  ));
});

test('POST /teachers can link an unassigned teacher login', async () => {
  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  const loginPayload = await loginResponse.json();
  executedQueries.length = 0;

  const response = await fetch(`${baseUrl}/teachers`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({ name: 'Guru Tertaut', user_id: 10 }),
  });

  assert.equal(response.status, 201);
  assert.ok(executedQueries.some(({ sql, params }) =>
    sql.includes('INSERT INTO teachers') &&
    params[0] === 10 &&
    params[2] === 'Guru Tertaut',
  ));
});

test('POST /teachers creates a teacher login with a hashed password and linked profile', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/teachers`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Guru Akun',
      teacher_number: 'NIP-LOGIN-01',
      username: 'guru.akun',
      password: 'GuruPassword123!',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.ok(payload.id);
  const accountInsert = executedQueries.find(({ sql }) =>
    sql.includes('INSERT INTO users (name, username, password_hash, role, is_active)'),
  );
  const profileInsert = executedQueries.find(({ sql }) =>
    sql.includes('INSERT INTO teachers'),
  );
  assert.ok(accountInsert);
  assert.match(accountInsert.params[2], /^scrypt\$/);
  assert.notEqual(accountInsert.params[2], 'GuruPassword123!');
  assert.equal(accountInsert.params[3], true);
  assert.equal(profileInsert.params[0], accountInsert.params[1] === 'guru.akun'
    ? importedAccounts.get('guru.akun').id
    : null);

  const login = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.akun', password: 'GuruPassword123!' }),
  });
  const loginPayload = await login.json();
  assert.equal(login.status, 200);
  assert.equal(loginPayload.user.role, 'teacher');
  assert.ok(loginPayload.token);
});

test('PUT /teachers creates a hashed login for a legacy profile without an account', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/teachers/81`, {
    method: 'PUT',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Guru Profil Saja',
      username: 'guru.legacy',
      password: 'LegacyPass123!',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200, JSON.stringify(payload));
  assert.equal(JSON.stringify(payload).includes('LegacyPass123!'), false);
  const accountInsert = executedQueries.find(({ sql }) =>
    sql.includes('INSERT INTO users (name, username, password_hash, role, is_active)'),
  );
  const profileUpdate = executedQueries.find(({ sql }) =>
    sql.includes('UPDATE teachers') && sql.includes('user_id = $6'),
  );
  assert.ok(accountInsert);
  assert.match(accountInsert.params[2], /^scrypt\$/);
  assert.notEqual(accountInsert.params[2], 'LegacyPass123!');
  assert.equal(accountInsert.params[3], true);
  assert.equal(profileUpdate.params[5], importedAccounts.get('guru.legacy').id);

  const login = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: 'guru.legacy',
      password: 'LegacyPass123!',
    }),
  });
  const loginPayload = await login.json();
  assert.equal(login.status, 200);
  assert.equal(loginPayload.user.role, 'teacher');
});

test('PUT /teachers synchronizes a linked account active status', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/teachers/82`, {
    method: 'PUT',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ is_active: false }),
  });

  assert.equal(response.status, 200);
  assert.ok(executedQueries.some(({ sql, params }) =>
    sql === 'UPDATE users SET is_active = $1 WHERE id = $2' &&
    params[0] === false &&
    params[1] === 9,
  ));
});

test('teacher import validates duplicates without returning passwords', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/teachers/import/validate`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      rows: [
        validImportTeacher,
        {
          ...validImportTeacher,
          teacher_number: '19870001',
          username: 'GURU.IMPORT',
        },
      ],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.valid_count, 0);
  assert.equal(payload.duplicate_count, 2);
  assert.ok(payload.rows[0].errors.includes('Username duplikat di dalam file'));
  assert.ok(payload.rows[1].errors.includes('NIP/kode guru duplikat di dalam file'));
  assert.ok(payload.rows.every((row) => !Object.hasOwn(row, 'password')));
});

test('teacher import creates teacher-role users with hashed credentials atomically', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/teachers/import/confirm`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({ rows: [validImportTeacher] }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.success_count, 1);
  assert.equal(JSON.stringify(payload).includes(validImportTeacher.password), false);
  const accountInsert = executedQueries.find(({ sql }) =>
    sql.includes('INSERT INTO users (name, username, password_hash, role, is_active)'),
  );
  const profileInsert = executedQueries.find(({ sql }) =>
    sql.includes('INSERT INTO teachers'),
  );
  assert.ok(accountInsert);
  assert.match(accountInsert.params[2], /^scrypt\$/);
  assert.equal(accountInsert.params[3], true);
  assert.equal(profileInsert.params[0], importedAccounts.get('guru.import').id);
  assert.ok(executedQueries.some(({ sql }) => sql === 'COMMIT'));

  const login = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: validImportTeacher.username,
      password: validImportTeacher.password,
    }),
  });
  const loginPayload = await login.json();
  assert.equal(login.status, 200);
  assert.equal(loginPayload.user.role, 'teacher');
});

test('POST /auth/login accepts the configured admin account', async () => {
  const response = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'admin', password: 'admin123' }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.user.username, 'admin');
  assert.equal(payload.user.role, 'admin');
  assert.ok(payload.token);
});

test('POST /ai/chat requires authentication', async () => {
  const response = await fetch(`${baseUrl}/ai/chat`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: 'Bagaimana cara scan QR?' }),
  });
  const payload = await response.json();

  assert.equal(response.status, 401);
  assert.equal(payload.message, 'authentication required');
});

test('POST /ai/chat validates message and history', async () => {
  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.uji', password: 'teacher-secret' }),
  });
  const loginPayload = await loginResponse.json();

  const emptyResponse = await fetch(`${baseUrl}/ai/chat`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({ message: '   ', history: [] }),
  });
  assert.equal(emptyResponse.status, 400);

  const historyResponse = await fetch(`${baseUrl}/ai/chat`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${loginPayload.token}`,
    },
    body: JSON.stringify({
      message: 'Apa cara melihat laporan?',
      history: Array.from({ length: 11 }, () => ({
        role: 'user',
        content: 'test',
      })),
    }),
  });
  assert.equal(historyResponse.status, 400);
});

test('POST /ai/chat returns a safe provider configuration error', async () => {
  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.uji', password: 'teacher-secret' }),
  });
  const loginPayload = await loginResponse.json();
  const previousApiKey = process.env.GEMINI_API_KEY;
  setAiProviderForTests(null);
  delete process.env.GEMINI_API_KEY;

  try {
    const response = await fetch(`${baseUrl}/ai/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${loginPayload.token}`,
      },
      body: JSON.stringify({
        message: 'Bagaimana cara melakukan absensi QR?',
        history: [],
      }),
    });
    const payload = await response.json();
    assert.equal(response.status, 503);
    assert.equal(payload.message, 'Layanan AI belum dikonfigurasi pada server.');
  } finally {
    if (previousApiKey !== undefined) {
      process.env.GEMINI_API_KEY = previousApiKey;
    }
  }
});

test('POST /ai/chat rejects a placeholder provider key safely', async () => {
  const loginResponse = await fetch(`${baseUrl}/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ username: 'guru.uji', password: 'teacher-secret' }),
  });
  const loginPayload = await loginResponse.json();
  const previousApiKey = process.env.GEMINI_API_KEY;
  setAiProviderForTests(null);
  process.env.GEMINI_API_KEY = 'your-api-key';

  try {
    const response = await fetch(`${baseUrl}/ai/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${loginPayload.token}`,
      },
      body: JSON.stringify({
        message: 'Bagaimana cara melakukan absensi QR?',
        history: [],
      }),
    });
    const payload = await response.json();
    assert.equal(response.status, 503);
    assert.equal(payload.message, 'Layanan AI belum dikonfigurasi pada server.');
  } finally {
    if (previousApiKey !== undefined) {
      process.env.GEMINI_API_KEY = previousApiKey;
    } else {
      delete process.env.GEMINI_API_KEY;
    }
  }
});

test('POST /ai/chat uses Gemini and sends only the teacher-scoped read-only context', async () => {
  const token = await loginAsTeacher();
  const previousApiKey = process.env.GEMINI_API_KEY;
  let providerRequest;
  setAiProviderForTests(async (request) => {
    providerRequest = request;
    return { text: 'Jadwal kelas X Hotel 1 tersedia pada hari Senin.' };
  });

  try {
    executedQueries.length = 0;
    const response = await fetch(`${baseUrl}/ai/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        message: 'Apa jadwal saya?',
        history: [{ role: 'user', content: 'Halo' }],
      }),
    });
    const payload = await response.json();

    assert.equal(response.status, 200);
    assert.equal(payload.answer, 'Jadwal kelas X Hotel 1 tersedia pada hari Senin.');
    assert.equal(providerRequest.role, 'teacher');
    assert.equal(providerRequest.context.schedules[0].class_name, 'X Hotel 1');
    assert.equal(providerRequest.context.attendanceSummary[0].total, 25);

    const contextQueries = executedQueries.filter(({ sql }) =>
      (sql.includes('FROM schedules s') && sql.includes('LEFT JOIN academic_years ay')) ||
      (sql.includes('FROM attendance a') && sql.includes("CURRENT_DATE - INTERVAL '6 days'")),
    );
    assert.equal(contextQueries.length, 2);
    assert.deepEqual(contextQueries[0].params, [81]);
    assert.deepEqual(contextQueries[1].params, [81, 81]);
    assert.ok(contextQueries.every(({ sql }) => /^\s*SELECT\b/i.test(sql)));
  } finally {
    setAiProviderForTests(null);
    if (previousApiKey !== undefined) {
      process.env.GEMINI_API_KEY = previousApiKey;
    } else {
      delete process.env.GEMINI_API_KEY;
    }
  }
});

test('POST /ai/chat maps Gemini rate limiting to a safe response', async () => {
  const token = await loginAsTeacher();
  const providerError = new Error('provider details must not reach the client');
  providerError.status = 429;
  setAiProviderForTests(async () => {
    throw providerError;
  });

  try {
    const response = await fetch(`${baseUrl}/ai/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ message: 'Tolong bantu saya.' }),
    });
    const payload = await response.json();

    assert.equal(response.status, 429);
    assert.equal(payload.message, 'Layanan AI sedang sibuk. Silakan coba lagi sebentar.');
    assert.doesNotMatch(JSON.stringify(payload), /provider details/);
  } finally {
    setAiProviderForTests(null);
  }
});

test('POST /students saves student and guardian fields to the deployed students table', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/students`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Siswa Uji',
      nis: 'TEST-001',
      class_name: 'X Hotel 1',
      class_id: 30,
      qr_code: 'TEST-001',
      gender: 'Laki-laki',
      birth_place: 'Bandung',
      birth_date: '2010-05-12',
      address: 'Alamat siswa',
      phone: '081234567890',
      email: 'siswa@example.test',
      parent_name: 'Wali Uji',
      parent_phone: '628123456789',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 73);
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('(full_name, student_number, nisn, registration_type,'),
  ));
  assert.ok(executedQueries.some(({ params }) =>
    params.includes('Laki-laki') &&
      params.includes('Bandung') &&
      params.includes('2010-05-12') &&
      params.includes('Alamat siswa') &&
      params.includes('081234567890') &&
      params.includes('siswa@example.test') &&
      params.includes('Wali Uji') &&
      params.includes('628123456789'),
  ));
  assert.ok(executedQueries.some(({ sql }) => sql === 'COMMIT'));
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('INSERT INTO student_enrollments'),
  ));
});

test('POST /students rejects a class id that does not match the selected class', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/students`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Siswa Uji',
      nis: 'TEST-WRONG-CLASS',
      class_name: 'X Hotel 1',
      class_id: 31,
      qr_code: 'TEST-WRONG-CLASS',
    }),
  });

  assert.equal(response.status, 400);
});

test('POST /students rejects an invalid birth date', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/students`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Siswa Uji',
      nis: 'TEST-INVALID-DATE',
      class_name: 'X Hotel 1',
      qr_code: 'TEST-INVALID-DATE',
      birth_date: '31-12-2010',
    }),
  });

  assert.equal(response.status, 400);
});

test('POST /students saves blank guardian fields as null', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/students`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      name: 'Siswa Uji',
      nis: 'TEST-002',
      class_name: 'X Hotel 1',
      qr_code: 'TEST-002',
    }),
  });

  assert.equal(response.status, 201);
  assert.ok(executedQueries.some(({ params }) =>
    params.includes(null),
  ));
});

test('student import validation is admin-only and marks duplicates and class mismatches', async () => {
  const teacherToken = await loginAsTeacher();
  const forbidden = await fetch(`${baseUrl}/students/import/validate`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${teacherToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ rows: [validImportStudent] }),
  });
  assert.equal(forbidden.status, 403);

  const adminToken = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/students/import/validate`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${adminToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      rows: [
        validImportStudent,
        { ...validImportStudent },
        { ...validImportStudent, nis: 'ALREADY-EXISTS', class_name: 'X Hotel 9' },
      ],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.total, 3);
  assert.equal(payload.valid_count, 0);
  assert.equal(payload.invalid_count, 3);
  assert.equal(payload.duplicate_count, 3);
  assert.ok(payload.rows[0].errors.includes('NIS duplikat di dalam file'));
  assert.ok(payload.rows[2].errors.includes('NIS sudah terdaftar'));
  assert.ok(payload.rows[2].errors.includes(
    'Nama kelas tidak ditemukan pada Data Master tahun ajaran aktif',
  ));
});

test('student import validation rejects duplicate and already-registered NISN values', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/students/import/validate`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      rows: [
        { ...validImportStudent, nisn: 'DUPLICATE-NISN' },
        { ...validImportStudent, nis: 'UNIQUE-NIS', nisn: 'duplicate-nisn' },
        {
          ...validImportStudent,
          nis: 'ANOTHER-NIS',
          nisn: 'NISN-ALREADY-EXISTS',
        },
      ],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.valid_count, 0);
  assert.equal(payload.duplicate_count, 3);
  assert.ok(payload.rows[0].errors.includes('NISN duplikat di dalam file'));
  assert.ok(payload.rows[1].errors.includes('NISN duplikat di dalam file'));
  assert.ok(payload.rows[2].errors.includes('NISN sudah terdaftar'));
});

test('student import validation requires known admission and class academic years', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/students/import/validate`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      rows: [{
        ...validImportStudent,
        nis: 'YEAR-CHECK',
        admission_year: '2024/2025',
        academic_year: '2025/2026',
      }],
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 200);
  assert.equal(payload.valid_count, 0);
  assert.ok(payload.rows[0].errors.includes(
    'Tahun masuk tidak ditemukan pada Data Tahun Ajaran',
  ));
  assert.ok(payload.rows[0].errors.includes(
    'Tahun ajaran tidak sesuai dengan kelas pada Data Master',
  ));
});

test('student import confirmation revalidates and inserts valid records in one transaction', async () => {
  const token = await loginAsAdmin();
  executedQueries.length = 0;
  const response = await fetch(`${baseUrl}/students/import/confirm`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ rows: [validImportStudent] }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.success_count, 1);
  const insert = executedQueries.find((entry) =>
    entry.sql.includes('INSERT INTO students'),
  );
  assert.ok(insert);
  assert.match(insert.sql, /student_number, nisn, class_id/);
  assert.match(insert.sql, /admission_academic_year_id, status, registration_type/);
  assert.ok(insert.params.includes('0000123456'));
  assert.ok(insert.params.includes(1));
  assert.ok(executedQueries.some((entry) => entry.sql === 'COMMIT'));
});

test('homeroom assignment requires confirmation before assigning one teacher to multiple classes', async () => {
  const token = await loginAsAdmin();
  const request = (confirmMultiple) => fetch(
    `${baseUrl}/classes/30/homeroom-teacher`,
    {
      method: 'PUT',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ teacher_id: 81, confirm_multiple: confirmMultiple }),
    },
  );

  const unconfirmed = await request(false);
  const warningText = await unconfirmed.text();
  const warning = JSON.parse(warningText);
  assert.equal(unconfirmed.status, 409, warningText);
  assert.equal(warning.requires_confirmation, true);
  assert.deepEqual(warning.classes, ['X Hotel 2']);

  const confirmed = await request(true);
  assert.equal(confirmed.status, 200);
});

const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { after, before, test } = require('node:test');

process.env.AUTH_SECRET ||= 'test-only-secret-that-is-never-used-outside-tests';

const { app, setPoolForTests } = require('./server');
const testSalt = 'backend-schema-test-salt';
const testPasswordHash =
  `scrypt$${testSalt}$${crypto.scryptSync('teacher-secret', testSalt, 64).toString('hex')}`;
const adminPasswordHash =
  `scrypt$${testSalt}$${crypto.scryptSync('admin123', testSalt, 64).toString('hex')}`;
const validImportStudent = {
  nis: '00001234',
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
};

const executedQueries = [];
const pool = {
  async query(sql, params = []) {
    executedQueries.push({ sql, params });
    if (sql.includes('FROM academic_years') && sql.includes('WHERE id = ANY')) {
      return {
        rows: [
          { id: 1, name: '2025/2026', start_date: '2025-07-01', end_date: '2026-06-30' },
          { id: 2, name: '2026/2027', start_date: '2026-07-01', end_date: '2027-06-30' },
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
    if (sql.includes('FROM teachers WHERE user_id = ?')) {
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
    if (sql.includes('SELECT full_name AS name FROM students WHERE id')) {
      return { rows: [{ name: 'Siswa Uji' }], rowCount: 1 };
    }
    if (sql.includes('INSERT INTO attendance')) {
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
        if (sql.includes('INSERT INTO students')) {
          return {
            rows: [{ id: 73 }],
            rowCount: Number(params.length / 12),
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

test('GET /class-hierarchy groups rombels under their major and level', async () => {
  const token = await loginAsAdmin();
  const response = await fetch(`${baseUrl}/class-hierarchy`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const levels = await response.json();

  assert.equal(response.status, 200);
  assert.equal(levels.length, 1);
  assert.equal(levels[0].majors.length, 2);
  assert.deepEqual(levels[0].majors[0].rombels, [
    { id: 30, name: 'X Hotel 1', school_year: '2026/2027' },
    { id: 31, name: 'X Hotel 2', school_year: '2026/2027' },
  ]);
  assert.deepEqual(levels[0].majors[1].rombels, []);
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
    sql.includes('INSERT INTO teachers (user_id, name)') &&
    params[0] === null &&
    params[1] === 'Guru Profil Saja',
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
    sql.includes('INSERT INTO teachers (user_id, name)') &&
    params[0] === 10 &&
    params[1] === 'Guru Tertaut',
  ));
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
  const previousApiKey = process.env.OPENAI_API_KEY;
  delete process.env.OPENAI_API_KEY;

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
      process.env.OPENAI_API_KEY = previousApiKey;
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
  const previousApiKey = process.env.OPENAI_API_KEY;
  process.env.OPENAI_API_KEY = 'your-api-key';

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
      process.env.OPENAI_API_KEY = previousApiKey;
    } else {
      delete process.env.OPENAI_API_KEY;
    }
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
  assert.match(insert.sql, /birth_place, birth_date,\s+address, phone, email/);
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

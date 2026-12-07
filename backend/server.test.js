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

const executedQueries = [];
const pool = {
  async query(sql, params = []) {
    executedQueries.push({ sql, params });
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
    if (sql.includes('SELECT id FROM classes WHERE name')) {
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
          name: 'Siswa Uji',
          nis: 'TEST-001',
          class_name: 'X RPL 1',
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
        if (sql.includes('INSERT INTO students')) {
          return { rows: [{ id: 73 }], rowCount: 1 };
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
  assert.equal(students[0].class_name, 'X RPL 1');
  assert.equal(students[0].qr_code, 'QR-TEST-001');
  assert.match(executedQueries[0].sql, /LEFT JOIN classes c ON c\.id = s\.class_id/);
  assert.match(executedQueries[0].sql, /COALESCE\(s\.parent_name, ''\) AS parent_name/);
  assert.doesNotMatch(executedQueries[0].sql, /student_parents|orang_tua/);
  assert.match(executedQueries[0].sql, /s\.student_number AS qr_code/);
  assert.doesNotMatch(executedQueries[0].sql, /FROM qr_codes/);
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
      class_name: 'X RPL 1',
      qr_code: 'TEST-001',
      parent_name: 'Wali Uji',
      parent_phone: '628123456789',
    }),
  });
  const payload = await response.json();

  assert.equal(response.status, 201);
  assert.equal(payload.id, 73);
  assert.ok(executedQueries.some(({ sql }) =>
    sql.includes('(full_name, student_number, class_id, status, parent_name, parent_phone)'),
  ));
  assert.ok(executedQueries.some(({ params }) =>
    params.includes('Wali Uji') && params.includes('628123456789'),
  ));
  assert.ok(executedQueries.some(({ sql }) => sql === 'COMMIT'));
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
      class_name: 'X RPL 1',
      qr_code: 'TEST-002',
    }),
  });

  assert.equal(response.status, 201);
  assert.ok(executedQueries.some(({ params }) =>
    params.includes(null),
  ));
});
